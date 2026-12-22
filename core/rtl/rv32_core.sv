`timescale 1ns/1ps

// =============================================================================
// Module : rv32_core
// File   : core/rtl/rv32_core.sv
// -----------------------------------------------------------------------------
// 5-stage pipelined RV32 processor (RV32I + M): IF | pr_if_id | ID | pr_id_ex | EX |
// pr_ex_mem | MEM | pr_mem_wb | WB. Contains the control unit, the datapath and the hazard
// unit but no memories: instruction and data memory connect through the two
// interfaces below.
//
// Parameters
//   RESET_ADDR  reset vector: address of the first instruction (default 0); must
//               be a multiple of 4, and the program must be linked there (-Ttext)
//
// Ports
//   clk               in   1   clock
//   rst               in   1   synchronous reset, active high
//                              (PC -> 0, pipeline registers -> bubble)
//   if_instruction    in  32   instruction at pc_current (from instruction memory)
//   pc_current        out 32   PC of the instruction in IF (debug)
//   instruction_addr  out 32   next fetch address: the redirect target (from pr_ex_mem)
//                              on a redirect, else PC + 4; RESET_ADDR during reset
//   instruction_en    out  1   instruction memory read enable: 0 during a stall, so
//                              the memory keeps the word of the held PC
//   dmem_addr         out 32   data byte address, rs1 + imm from the lsu adder (EX)
//   dmem_wdata        out 32   store data, already placed in its byte lanes (EX)
//   dmem_byte_en      out  4   byte-lane write enables, 0000 = no store (EX)
//   dmem_read         out  1   read strobe: 1 for a load in EX (0 during reset)
//   dmem_rdata        in  32   read word, one cycle after the request (used in MEM)
//
// Stages
//   IF   PC register, PC + 4, PC mux (PC + 4 / redirect target from MEM),
//        then the reset select (RESET_ADDR during reset, whatever the PC mux
//        shows), whose output is the fetch address; the instruction memory
//        reads on the edge (read enable off during a stall: PC and fetched
//        word hold)
//   ID   control_unit decodes every control once: controller (reg_write,
//        imm_src, a_sel, alu_src, result_src) and uop_decoder (micro-op: unit
//        one-hot + alu_op / blu_op / lsu_op / mdu_op); immediate;
//        register file read with the WB bypass; operand choice a (0 / rs1 /
//        PC) and b (rs2 / imm); forwarding selects for EX
//   EX   forwarding F1 / F2 (a, b from pr_id_ex, pr_ex_mem alu_res / mdu_res,
//        pr_mem_wb result), then the four execution units
//        (core/rtl/datapath/execution_units):
//          alu  ALU result
//          blu  taken, target (PC + imm or JALR target, own rs1 + imm
//               adder), PC + 4
//          lsu  data address (own rs1 + imm adder), store_unit (data b); the
//               data request leaves here
//          mdu  a multiply takes two cycles, a divide stays here until the
//               divider is done (4, or 12 / 20 / 28 / 36 cycles); its result
//               goes into pr_ex_mem
//   MEM  read data arrives; lsu load_unit; shifter (shift instructions);
//        result mux (ALU or shift / load / PC + 4 / MDU) into pr_mem_wb; a redirect (taken, target from pr_ex_mem)
//        drives the PC mux
//   WB   register file write from pr_mem_wb; the same value reaches ID through
//        the bypass mux (register file write-through)
//
// Hazards (hazard_unit)
//   forwarding  in EX from registers only: pr_ex_mem (1 ahead: alu_res or
//               mdu_res), pr_mem_wb (2 ahead); 3 ahead through the WB bypass in
//               ID. The nearer producer wins; x0 is never forwarded. Selects
//               are computed in ID and registered in pr_id_ex.
//   late result load or shift in EX, its rd read in ID: stall PC and
//               pr_if_id one cycle, bubble into pr_id_ex; the result then
//               comes from pr_mem_wb.
//               Multiply and divide results are forwarded without a stall
//   divide      while the divider runs (mdu busy): hold PC, pr_if_id and
//               pr_id_ex, bubbles into pr_ex_mem
//   redirect    taken decided in EX, registered in pr_ex_mem, acts in MEM:
//               flush pr_if_id, pr_id_ex and pr_ex_mem (3-cycle penalty);
//               it wins over a stall. The wrong-path instruction in EX gets
//               no memory request and no divide start (gated with ~mem_taken)
//
// Encodings (must match control_unit)
//   a_sel       00 = 0, 01 = rs1, 10 = PC        (operand a, chosen in ID)
//   alu_src     0 = rs2, 1 = imm                 (operand b, chosen in ID)
//   fwd_a/b     00 = field, 01 = pr_ex_mem alu_res, 10 = pr_ex_mem mdu_res,
//               11 = pr_mem_wb result            (F1 / F2 in EX)
//   unit        one-hot: bit 0 alu, 1 blu, 2 lsu, 3 mdu, 4 reserved; 0 = none
//   alu_op      see alu_ctrl.sv
//   blu_op      0000 none, 0001 JAL, 0010 BEQ, 0011 BNE, 0100 BLT / BLTU,
//               0101 BGE / BGEU, 1001 JALR
//   lsu_op      {store, unsigned, size[1:0]}
//   mdu_op      funct3 of the M instruction
//   result_src  00 = ALU, 01 = load data, 10 = PC + 4, 11 = MDU
//   taken       0 = PC + 4, 1 = blu target (JALR: (rs1 + imm) & ~1, else PC + imm)
//
// Notes
//   - Pipeline registers reset to a bubble, so nothing is written or stored
//     during reset; reg_write and the lsu strobes are also gated with ~rst.
//   - FENCE, ECALL, EBREAK and other SYSTEM instructions do nothing.
//   - The link value of JAL / JALR is never forwarded: when JAL / JALR is
//     in MEM the instructions in IF, ID and EX are always flushed, so the
//     first one that reads rd is at least 4 behind (register file).
//   - While a unit holds EX (divide), the forwarding sources move on, so the
//     forwarded operands can change during the hold: a held unit must read
//     its operands in its first EX cycle (the mdu does, in its setup cycle).
//   - Rising-edge fetch: the instruction memory reads instruction_addr on the
//     same edge that loads the PC, so the instruction is ready after the edge.
// =============================================================================
module rv32_core #(parameter logic [31:0] RESET_ADDR = 32'h0000_0000) (
    input  logic        clk,
    input  logic        rst,

    // instruction memory interface
    input  logic [31:0] if_instruction,
    output logic [31:0] pc_current,
    output logic [31:0] instruction_addr,
    output logic        instruction_en,

    // data memory interface
    output logic [31:0] dmem_addr,
    output logic [31:0] dmem_wdata,
    output logic [3:0]  dmem_byte_en,
    output logic        dmem_read,
    input  logic [31:0] dmem_rdata
);

    // Pipeline: IF | pr_if_id | ID | pr_id_ex | EX | pr_ex_mem | MEM | pr_mem_wb | WB
    //   IF   PC, PC + 4, PC mux, instruction memory (outside the core)
    //   ID   decode (controls + micro-op), register file read + WB bypass, operand choice,
    //        forwarding selects
    //   EX   forwarding F1 / F2, execution units alu / blu / lsu / mdu;
    //        the data memory request leaves here
    //   MEM  data memory answer, load unit, shifter, result mux
    //   WB   register file write (pr_mem_wb), bypass to ID
    // ID decodes the instruction once into a micro-op (unit + operation of each
    // unit) and the write-back controls; they travel with the data through the
    // pipeline registers. The 32-bit instruction also travels along (EX and MEM
    // use rd from it; the rest is for the simulation view).
    // A taken branch or jump is decided in EX and acts from MEM (registered
    // in pr_ex_mem): it flushes pr_if_id, pr_id_ex and pr_ex_mem (3-cycle
    // penalty). A load or shift followed by an instruction that reads
    // its rd stalls one cycle (late result); a divide holds IF, ID and EX while
    // it runs. Forwarding, stall and flush
    // decisions come from hazard_unit.

    // micro-op unit bits (must match uop_decoder)
    localparam int U_ALU = 0, U_BLU = 1, U_LSU = 2, U_MDU = 3;   // bit 4 reserved

    // ---------- IF ----------
    logic [31:0] if_pc;
    logic [31:0] if_pc_plus4;
    logic [31:0] if_pc_mux_out;      // redirect target (MEM), or PC + 4
    logic [31:0] if_fetch_addr;      // RESET_ADDR during reset, else if_pc_mux_out

    // ---------- ID ----------
    logic [31:0] id_instruction;
    logic [31:0] id_pc;
    logic [2:0]  id_imm_src;
    logic        id_reg_write;
    logic        id_alu_src;
    logic [1:0]  id_a_sel;
    logic [1:0]  id_result_src;
    logic [4:0]  id_unit;            // micro-op: one-hot execution unit (U_*)
    logic [9:0]  id_alu_op;          // micro-op: operation of each unit
    logic [3:0]  id_blu_op;
    logic [3:0]  id_lsu_op;
    logic [2:0]  id_mdu_op;
    logic [31:0] id_imm32;
    logic [31:0] id_rf_raw1;         // register file outputs
    logic [31:0] id_rf_raw2;
    logic [31:0] id_rf_rdata1;       // after the WB bypass mux
    logic [31:0] id_rf_rdata2;
    logic [31:0] id_a;               // operand a: rs1 / PC / 0
    logic [31:0] id_b;               // operand b: rs2 / imm
    logic [1:0]  id_fwd_a_sel;       // F1 / F2 selects for EX (registered in pr_id_ex)
    logic [1:0]  id_fwd_b_sel;
    logic [4:0]  id_rs1;
    logic [4:0]  id_rs2;
    logic [4:0]  id_rs1_cmp;         // copies of rs1 / rs2 for the register number compares
    logic [4:0]  id_rs2_cmp;

    // ---------- EX ----------
    logic [31:0] ex_instruction;
    logic [31:0] ex_pc;
    logic [31:0] ex_imm32;
    logic [31:0] ex_a;               // operands from pr_id_ex
    logic [31:0] ex_b;
    logic [1:0]  ex_fwd_a;           // F1 / F2 selects from pr_id_ex
    logic [1:0]  ex_fwd_b;
    logic [31:0] ex_a_fwd;           // after forwarding: to every EX block
    logic [31:0] ex_b_fwd;
    logic [4:0]  ex_rd;
    logic        ex_reg_write;
    logic [1:0]  ex_result_src;
    logic [4:0]  ex_unit;            // micro-op from pr_id_ex
    logic [9:0]  ex_alu_op;
    logic [3:0]  ex_blu_op;
    logic [3:0]  ex_lsu_op;
    logic [2:0]  ex_mdu_op;
    logic [1:0]  ex_addr_lo;         // lsu: load byte offset (to pr_ex_mem)
    logic        ex_taken;  // blu: redirect (branch taken, JAL, JALR)
    logic [31:0] ex_alu_res;
    logic        ex_lt;              // alu: a < b, signed or unsigned (slt, sltu and the blu)
    logic [31:0] ex_pc_plus4;        // blu: link value
    logic [31:0] ex_target;          // blu: redirect target
    logic        ex_late;            // load or shift in EX: its result cannot be forwarded next cycle
    logic        ex_is_shift;        // shift in EX: computed in MEM by the shifter
    logic        ex_busy;            // multiply / divide in EX not finished: hold IF, ID, EX
    logic [31:0] ex_mdu_res;         // mdu result (to pr_ex_mem)

    // ---------- MEM ----------
    logic [31:0] mem_instruction;
    logic [31:0] mem_alu_res;
    logic [31:0] mem_pc_plus4;
    logic        mem_reg_write;
    logic [1:0]  mem_result_src;
    logic [4:0]  mem_rd;
    logic [31:0] mem_load_data;
    logic [31:0] mem_mdu_res;        // pr_ex_mem: MDU result
    logic [31:0] mem_sh_a;           // pr_ex_mem: shift value (F1 output)
    logic [4:0]  mem_sh_amt;         // pr_ex_mem: shift amount (F2 output [4:0])
    logic [1:0]  mem_sh_op;          // pr_ex_mem: {sll, sra}
    logic        mem_is_shift;       // pr_ex_mem: shift instruction
    logic [31:0] mem_sh_res;         // shifter result
    logic [31:0] mem_alu_sh;         // ALU result, or the shifter result for a shift
    logic [2:0]  mem_lsu_op;         // pr_ex_mem: {unsigned, size} of a load
    logic [1:0]  mem_addr_lo;        // pr_ex_mem: load byte offset (lsu adder)
    logic        mem_taken;          // pr_ex_mem: redirect (drives the PC mux)
    logic [31:0] mem_target;         // pr_ex_mem: redirect target
    logic [31:0] mem_result;
    logic        mem_rf_write;       // MEM instruction writes rd (to pr_mem_wb and forwarding)

    // ---------- WB ----------
    logic [31:0] wb_result;          // pr_mem_wb: value for rd
    logic [4:0]  wb_rd;
    logic        wb_reg_write;
    logic        wb_rf_write;        // register write enable (WB writes the register file)

    // ---------- hazard unit ----------
    logic [1:0]  id_fwd_a;           // producer of rs1: 01 = 1 ahead (in EX), 10 = 2 ahead (in MEM), 00 = none
    logic [1:0]  id_fwd_b;
    logic        stall_pc;
    logic        stall_if_id;
    logic        stall_id_ex;
    logic        stall_ex_mem;
    logic        flush_if_id;
    logic        flush_id_ex;
    logic        flush_ex_mem;

    // =====================================================================
    // IF
    // =====================================================================
    assign if_pc = pc_current;

    pc_adder u_if_pc_plus4 (
        .A   (if_pc),
        .B   (32'd4),
        .out (if_pc_plus4)
    );

    // PC mux: picks the next fetch address, PC + 4 (mem_taken = 0) or the
    // redirect target (mem_taken = 1). Select and target both come from
    // pr_ex_mem (registered at the end of EX).
    mux2 u_pc_mux (
        .d0  (if_pc_plus4),
        .d1  (mem_target),
        .sel (mem_taken),
        .y   (if_pc_mux_out)
    );

    // Reset is the last select: on the first reset edge pr_ex_mem still holds
    // the value from before reset (mem_taken can be 1), so reset must win over
    // the redirect for the memory to read RESET_ADDR together with the PC
    // (a 1-cycle reset is enough).
    assign if_fetch_addr = rst ? RESET_ADDR : if_pc_mux_out;

    // Stall: the PC holds (its enable) and the instruction memory does not
    // read (its enable), so its output keeps the word of the held PC while
    // the address shows PC + 4. hazard_unit never stalls during a redirect.
    assign instruction_addr = if_fetch_addr;
    assign instruction_en   = rst | ~stall_pc;

    program_counter #(.RESET_ADDR(RESET_ADDR)) u_pc (
        .clk     (clk),
        .rst     (rst),
        .stall   (stall_pc),
        .pc_next (if_fetch_addr),
        .pc_curr (pc_current)
    );

    pr_if_id u_pr_if_id (
        .clk            (clk),
        .rst            (rst),
        .pipeline_flush (flush_if_id),
        .pipeline_stall (stall_if_id),
        .if_instruction (if_instruction),
        .if_pc          (if_pc),
        .id_instruction (id_instruction),
        .id_pc          (id_pc),
        .id_rs1_cmp     (id_rs1_cmp),
        .id_rs2_cmp     (id_rs2_cmp)
    );

    // =====================================================================
    // ID
    // =====================================================================
    control_unit u_control (
        .instruction (id_instruction),
        .reg_write   (id_reg_write),
        .imm_src     (id_imm_src),
        .alu_src     (id_alu_src),
        .a_sel       (id_a_sel),
        .result_src  (id_result_src),
        .unit        (id_unit),
        .alu_op      (id_alu_op),
        .blu_op      (id_blu_op),
        .lsu_op      (id_lsu_op),
        .mdu_op      (id_mdu_op)
    );

    imm_generator u_imm_gen (
        .instr   (id_instruction),
        .imm_ext (id_imm32),
        .imm_src (id_imm_src)
    );

    assign id_rs1 = id_instruction[19:15];
    assign id_rs2 = id_instruction[24:20];

    // read in ID, written by WB at the end of its cycle
    regfile u_regfile (
        .clk       (clk),
        .reg_write (wb_rf_write),
        .rs1       (id_rs1),
        .rs2       (id_rs2),
        .rd        (wb_rd),
        .wdata     (wb_result),
        .rdata1    (id_rf_raw1),
        .rdata2    (id_rf_raw2)
    );

    // WB bypass (register file write-through): the instruction in WB writes rd
    // only at the end of this cycle, so a read of the same register in ID takes
    // the WB value instead. wb_result comes from a register, so this mux is
    // early; forwarding in EX from pr_ex_mem / pr_mem_wb (newer) wins over it.
    // x0 is never bypassed.
    assign id_rf_rdata1 = (wb_rf_write && (wb_rd != 5'd0) && (wb_rd == id_rs1_cmp)) ? wb_result : id_rf_raw1;
    assign id_rf_rdata2 = (wb_rf_write && (wb_rd != 5'd0) && (wb_rd == id_rs2_cmp)) ? wb_result : id_rf_raw2;

    // Operand choice (all early: register file after the WB bypass, PC, imm,
    // decode). Forwarding happens in EX (F1 / F2), so ID only picks what
    // pr_id_ex carries:
    //   a: a_sel 00 = 0 (LUI), 01 = rs1, 10 = PC (AUIPC)   (matches controller A_*)
    //   b: alu_src 0 = rs2, 1 = imm                        (matches controller B_*)
    mux3 u_id_a_mux (
        .d0  (32'd0),
        .d1  (id_rf_rdata1),
        .d2  (id_pc),
        .sel (id_a_sel),
        .y   (id_a)
    );
    mux2 u_id_b_mux (.d0(id_rf_rdata2), .d1(id_imm32), .sel(id_alu_src), .y(id_b));

    // Forwarding selects for F1 / F2 in EX, computed here and registered in
    // pr_id_ex. hazard_unit says which instruction ahead writes rs1 / rs2:
    // 01 = the one now in EX (it will be in MEM: pr_ex_mem alu_res, or mdu_res
    // for an M instruction), 10 = the one now in MEM (it will be in WB:
    // pr_mem_wb). A field that holds PC, 0 or imm is never forwarded.
    // A load 1 ahead never uses its select: the late-result stall puts a bubble
    // into pr_id_ex and the select is computed again next cycle.
    localparam logic [1:0] FWD_FIELD = 2'b00, FWD_ALU = 2'b01, FWD_MDU = 2'b10, FWD_WB = 2'b11;

    always_comb begin
        id_fwd_a_sel = FWD_FIELD;
        if (id_a_sel == 2'b01) begin
            if (id_fwd_a == 2'b01)      id_fwd_a_sel = ex_unit[U_MDU] ? FWD_MDU : FWD_ALU;
            else if (id_fwd_a == 2'b10) id_fwd_a_sel = FWD_WB;
        end
        id_fwd_b_sel = FWD_FIELD;
        if (!id_alu_src) begin
            if (id_fwd_b == 2'b01)      id_fwd_b_sel = ex_unit[U_MDU] ? FWD_MDU : FWD_ALU;
            else if (id_fwd_b == 2'b10) id_fwd_b_sel = FWD_WB;
        end
    end

    pr_id_ex u_pr_id_ex (
        .clk            (clk),
        .rst            (rst),
        .pipeline_flush (flush_id_ex),
        .pipeline_stall (stall_id_ex),
        .id_instruction (id_instruction),
        .id_pc          (id_pc),
        .id_imm32       (id_imm32),
        .id_a           (id_a),
        .id_b           (id_b),
        .id_fwd_a       (id_fwd_a_sel),
        .id_fwd_b       (id_fwd_b_sel),
        .ex_instruction (ex_instruction),
        .ex_pc          (ex_pc),
        .ex_imm32       (ex_imm32),
        .ex_a           (ex_a),
        .ex_b           (ex_b),
        .ex_fwd_a       (ex_fwd_a),
        .ex_fwd_b       (ex_fwd_b),
        .id_alu_op      (id_alu_op),
        .id_lsu_op      (id_lsu_op),
        .id_mdu_op      (id_mdu_op),
        .ex_alu_op      (ex_alu_op),
        .ex_lsu_op      (ex_lsu_op),
        .ex_mdu_op      (ex_mdu_op),
        .id_unit        (id_unit),
        .id_blu_op      (id_blu_op),
        .id_reg_write   (id_reg_write),
        .id_result_src  (id_result_src),
        .ex_unit        (ex_unit),
        .ex_blu_op      (ex_blu_op),
        .ex_reg_write   (ex_reg_write),
        .ex_result_src  (ex_result_src)
    );

    // =====================================================================
    // EX
    // =====================================================================
    assign ex_rd = ex_instruction[11:7];

    // Forwarding (F1 for a, F2 for b): every source is a register.
    //   00 the field from pr_id_ex (register file, PC, 0 or imm)
    //   01 pr_ex_mem alu_res  (ALU instruction 1 ahead)
    //   10 pr_ex_mem mdu_res  (multiply / divide 1 ahead)
    //   11 pr_mem_wb result   (any instruction 2 ahead, including a load)
    // The outputs feed every EX unit: ALU, blu, lsu and mdu.
    mux4 u_ex_fwd_a (
        .d0  (ex_a),
        .d1  (mem_alu_res),
        .d2  (mem_mdu_res),
        .d3  (wb_result),
        .sel (ex_fwd_a),
        .y   (ex_a_fwd)
    );
    mux4 u_ex_fwd_b (
        .d0  (ex_b),
        .d1  (mem_alu_res),
        .d2  (mem_mdu_res),
        .d3  (wb_result),
        .sel (ex_fwd_b),
        .y   (ex_b_fwd)
    );

    // ALU unit
    alu u_alu (
        .A      (ex_a_fwd),
        .B      (ex_b_fwd),
        .alu_ctl(ex_alu_op),
        .out    (ex_alu_res),
        .zero   (),                // unused: branches use the blu
        .lt     (ex_lt)
    );

    // branch unit: branch decision, targets (own rs1 + imm adder for JALR)
    // and the link value PC + 4
    blu u_blu (
        .op           (ex_blu_op),
        .rs1          (ex_a_fwd),
        .rs2          (ex_b_fwd),
        .lt           (ex_lt),
        .pc           (ex_pc),
        .imm          (ex_imm32),
        .taken        (ex_taken),
        .target       (ex_target),
        .link         (ex_pc_plus4)
    );

    // load / store unit. EX half: own rs1 + imm adder, store_unit and the
    // data request (the memory captures it at the rising edge). MEM half:
    // load_unit on the word that comes back one cycle later, with the load's
    // size / sign and byte offset carried in pr_ex_mem (lsu_op, addr_lo).
    lsu u_lsu (
        .rst          (rst),
        .valid        (ex_unit[U_LSU] & ~mem_taken),   // no request on the wrong path
        .op           (ex_lsu_op),
        .rs1          (ex_a_fwd),
        .rs2          (ex_b_fwd),
        .imm          (ex_imm32),
        .dmem_addr    (dmem_addr),
        .dmem_wdata   (dmem_wdata),
        .dmem_byte_en (dmem_byte_en),
        .dmem_read    (dmem_read),
        .addr_lo      (ex_addr_lo),
        .mem_op       (mem_lsu_op),
        .mem_addr_lo  (mem_addr_lo),
        .dmem_rdata   (dmem_rdata),
        .load_data    (mem_load_data)
    );

    // multiply / divide unit next to the ALU: starts in EX from the forwarded
    // operands, result into pr_ex_mem (mdu_res). A multiply holds EX (ex_busy)
    // for its setup cycle; a divide holds EX until the divider is done.

    mdu u_mdu (
        .clk    (clk),
        .rst    (rst),
        .valid  (ex_unit[U_MDU] & ~mem_taken),   // no divide start on the wrong path
        .rs1    (ex_a_fwd),
        .rs2    (ex_b_fwd),
        .funct3 (ex_mdu_op),
        .busy   (ex_busy),
        .result (ex_mdu_res)
    );

    // a shift is computed in MEM (shifter, from the operands below), so its
    // result is not in pr_ex_mem alu_res
    assign ex_is_shift = ex_unit[U_ALU] & (ex_alu_op[3] | ex_alu_op[4]);   // sll / srl / sra

    // a load or shift has its result only in MEM and in pr_mem_wb a cycle
    // later: an instruction right behind that reads it stalls one cycle
    // (hazard_unit). Other ALU and MDU results are forwarded from pr_ex_mem
    // without a stall.
    assign ex_late = (ex_unit[U_LSU] & ~ex_lsu_op[3])   // load (lsu_op[3] = store)
                   | ex_is_shift;

    pr_ex_mem u_pr_ex_mem (
        .clk             (clk),
        .rst             (rst),
        .pipeline_flush  (flush_ex_mem),
        .pipeline_stall  (stall_ex_mem),
        .ex_instruction  (ex_instruction),
        .ex_alu_res      (ex_alu_res),
        .ex_pc_plus4     (ex_pc_plus4),
        .ex_mdu_res      (ex_mdu_res),
        .ex_lsu_op       (ex_lsu_op[2:0]),
        .ex_addr_lo      (ex_addr_lo),
        .ex_target       (ex_target),
        .ex_sh_a         (ex_a_fwd),
        .ex_sh_amt       (ex_b_fwd[4:0]),
        .ex_sh_op        ({ex_alu_op[3], ex_alu_op[9]}),
        .ex_is_shift     (ex_is_shift),
        .mem_instruction (mem_instruction),
        .mem_alu_res     (mem_alu_res),
        .mem_pc_plus4    (mem_pc_plus4),
        .mem_mdu_res     (mem_mdu_res),
        .mem_lsu_op      (mem_lsu_op),
        .mem_addr_lo     (mem_addr_lo),
        .mem_target      (mem_target),
        .mem_sh_a        (mem_sh_a),
        .mem_sh_amt      (mem_sh_amt),
        .mem_sh_op       (mem_sh_op),
        .mem_is_shift    (mem_is_shift),
        .ex_reg_write    (ex_reg_write),
        .ex_result_src   (ex_result_src),
        .ex_taken        (ex_taken),
        .mem_reg_write   (mem_reg_write),
        .mem_result_src  (mem_result_src),
        .mem_taken       (mem_taken)
    );

    // =====================================================================
    // MEM
    // =====================================================================
    assign mem_rd       = mem_instruction[11:7];
    assign mem_rf_write = mem_reg_write & ~rst;

    // load data: lsu MEM half (instance in EX above)

    // shifter: shift instructions (operands captured in pr_ex_mem)
    shifter u_shifter (
        .a      (mem_sh_a),
        .shamt  (mem_sh_amt),
        .op_sll (mem_sh_op[1]),
        .op_sra (mem_sh_op[0]),
        .y      (mem_sh_res)
    );

    assign mem_alu_sh = mem_is_shift ? mem_sh_res : mem_alu_res;

    // result mux: 00 = ALU (or shift), 01 = load data, 10 = PC + 4, 11 = MDU
    // (matches controller RES_*)
    mux4 u_result_mux (
        .d0  (mem_alu_sh),
        .d1  (mem_load_data),
        .d2  (mem_pc_plus4),
        .d3  (mem_mdu_res),
        .sel (mem_result_src),
        .y   (mem_result)
    );

    pr_mem_wb u_pr_mem_wb (
        .clk            (clk),
        .rst            (rst),
        .pipeline_flush (1'b0),
        .pipeline_stall (1'b0),
        .mem_result     (mem_result),
        .mem_rd         (mem_rd),
        .wb_result      (wb_result),
        .wb_rd          (wb_rd),
        .mem_reg_write  (mem_rf_write),
        .wb_reg_write   (wb_reg_write)
    );

    // =====================================================================
    // WB
    // =====================================================================
    assign wb_rf_write = wb_reg_write & ~rst;

    // =====================================================================
    // Hazards: forwarding selects, late-result stall, divide hold, flushes
    // after a taken branch / jump
    // =====================================================================
    hazard_unit u_hazard_unit (
        .id_rs1        (id_rs1_cmp),
        .id_rs2        (id_rs2_cmp),
        .ex_rd         (ex_rd),
        .ex_reg_write  (ex_reg_write),
        .ex_late       (ex_late),
        .ex_busy       (ex_busy),
        .mem_rd        (mem_rd),
        .mem_reg_write (mem_rf_write),
        .mem_taken     (mem_taken),
        .id_fwd_a      (id_fwd_a),
        .id_fwd_b      (id_fwd_b),
        .stall_pc      (stall_pc),
        .stall_if_id   (stall_if_id),
        .stall_id_ex   (stall_id_ex),
        .stall_ex_mem  (stall_ex_mem),
        .flush_if_id   (flush_if_id),
        .flush_id_ex   (flush_id_ex),
        .flush_ex_mem  (flush_ex_mem)
    );

endmodule
