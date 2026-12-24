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
//                              (PC -> RESET_ADDR, pipeline registers -> bubble)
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
//   dmem_ready        in   1   1 = the load or store requested before is finished and
//                              dmem_rdata is valid, 0 = wait. Looked at only
//                              from the cycle after the request; tie it to 1
//                              for a memory that answers in one cycle
//   dmem_rdata        in  32   read word, valid when dmem_ready = 1: at the earliest
//                              one cycle after the request (used in MEM)
//   dmem_rdata_fast   in  32   the same word straight from the memory that never
//                              waits. Only used for an access that did not
//                              wait. With one memory: connect both to it
//
// Every cycle with dmem_read = 1 or dmem_byte_en != 0 is one new request. The next
// request comes at the earliest in the cycle in which the one before is finished.
//
// Stages
//   IF   PC register, PC + 4, PC mux (PC + 4 / redirect target from MEM),
//        then the reset select (RESET_ADDR during reset, whatever the PC mux
//        shows), whose output is the fetch address; the instruction memory
//        reads on the edge (read enable off during a stall: PC and fetched
//        word hold)
//        early_decode: operand kinds, immediate format, late flag for ID;
//        operand_comparator: register number matches for ID
//   ID   control_unit decodes the other controls: controller (reg_write,
//        result_src) and uop_decoder (micro-op: unit one-hot + alu_op / blu_op /
//        lsu_op / mdu_op); immediate; register file read; operand_mux picks the
//        final operands a (rs1 / PC / 0) and b (rs2 / imm), forwarding included
//   EX   the four execution units (core/rtl/execution_units), from the operands
//        in pr_id_ex:
//          alu  ALU result; first half of a shift
//          blu  taken, target (PC + imm or JALR target, own rs1 + imm
//               adder), PC + 4
//          lsu  data address (own rs1 + imm adder), store_unit (data b); the
//               data request leaves here
//          mdu  a multiply takes two cycles, a divide stays here until the
//               divider is done (5, or 13 / 21 / 29 / 37 cycles); its result
//               goes into pr_ex_mem
//   MEM  read data arrives; lsu load_unit; second half of a shift; loaded data
//        and the other results (OR of all sources, each 0 when not used) go into
//        pr_mem_wb separately and, but for byte / halfword loads, to operand_mux;
//        a redirect (taken, target from pr_ex_mem) drives the PC mux
//   WB   the two are joined and the extension bits added; register file write;
//        the same value goes to operand_mux
//
// Hazards (hazard_unit)
//   forwarding  at the end of ID (operand_mux), so pr_id_ex holds the final
//               operands and every EX unit starts from registers. Sources: EX
//               (add / subtract, logic), MEM (all but byte / halfword loads),
//               WB, register file. The nearest producer wins; x0 is never
//               forwarded. Register numbers are compared in IF (operand_comparator).
//   late result the instruction in ID waits when its producer is not ready:
//               1 cycle behind a shift, slt, multiply, divide or LW, 2 behind a
//               byte / halfword load
//   wait        a load or store in MEM that is not finished (dmem_ready = 0): all
//               stages hold; the instruction in EX makes no request and starts
//               no multiply or divide until then
//   hold        while a multiply or divide runs (mdu busy): hold PC, pr_if_id
//               and pr_id_ex, bubbles into pr_ex_mem
//   redirect    taken decided in EX, registered in pr_ex_mem, acts in MEM:
//               flush pr_if_id, pr_id_ex and pr_ex_mem (3-cycle penalty);
//               it wins over a stall. The wrong-path instruction in EX gets
//               no memory request and no divide start (gated with ~mem_taken)
//
// Encodings (must match control_unit)
//   a_src, alu_src   outputs of controller, not used here: early_decode decodes
//               the operand kinds from the opcode one stage earlier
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
    input  logic        dmem_ready,
    input  logic [31:0] dmem_rdata,
    input  logic [31:0] dmem_rdata_fast
);

    // Pipeline: IF | pr_if_id | ID | pr_id_ex | EX | pr_ex_mem | MEM | pr_mem_wb | WB
    //   IF   PC, PC + 4, PC mux, instruction memory (outside the core)
    //   ID   decode (controls + micro-op), register file read, forwarding and
    //        operand choice
    //   EX   execution units alu / blu / lsu / mdu, first half of a shift;
    //        the data memory request leaves here
    //   MEM  data memory answer, load unit, second half of a shift, result
    //   WB   register file write (pr_mem_wb), bypass to ID
    // ID decodes the instruction once into a micro-op (unit + operation of each
    // unit) and the write-back controls; they travel with the data through the
    // pipeline registers. The 32-bit instruction also travels along (EX and MEM
    // use rd from it; the rest is for the simulation view).
    // A taken branch or jump is decided in EX and acts from MEM (registered
    // in pr_ex_mem): it flushes pr_if_id, pr_id_ex and pr_ex_mem (3-cycle
    // penalty). A late result followed by an instruction that reads
    // its rd stalls (late result, see hazard_unit); a multiply or divide holds
    // IF, ID and EX while it runs. Forwarding, stall and flush
    // decisions come from hazard_unit.

    // micro-op unit bits (must match uop_decoder)
    localparam int U_ALU = 0, U_BLU = 1, U_LSU = 2, U_MDU = 3;   // bit 4 reserved

    // ---------- IF ----------
    logic [31:0] if_pc;
    logic [31:0] if_pc_plus4;
    logic [31:0] if_pc_mux_out;      // redirect target (MEM), or PC + 4
    logic [31:0] if_fetch_addr;      // RESET_ADDR during reset, else if_pc_mux_out
    logic        if_a_reg;           // early decode: operand a is rs1
    logic        if_b_reg;           //   operand b is rs2
    logic        if_a_pc;            //   operand a is the PC
    logic        if_late;            //   result not usable by the next instruction
    logic [2:0]  if_imm_src;         //   immediate format

    // ---------- ID ----------
    logic [31:0] id_instruction;
    logic [31:0] id_pc;
    logic [2:0]  id_imm_src;
    logic        id_reg_write;
    logic        id_a_pc;            // operand a is the PC
    logic        id_b_reg;           // operand b is rs2, else the immediate
    logic [1:0]  id_result_src;
    logic [4:0]  id_unit;            // micro-op: one-hot execution unit (U_*)
    logic [9:0]  id_alu_op;          // micro-op: operation of each unit
    logic [3:0]  id_blu_op;
    logic [3:0]  id_lsu_op;
    logic [2:0]  id_mdu_op;
    logic [31:0] id_imm32;
    logic [31:0] id_rf_raw1;         // register file outputs
    logic [31:0] id_rf_raw2;
    logic [31:0] id_a;               // operand a: rs1 / PC / 0
    logic [31:0] id_b;               // operand b: rs2 / imm
    logic [4:0]  id_rs1;             // register file addresses (from pr_if_id)
    logic [4:0]  id_rs2;

    // ---------- EX ----------
    logic [31:0] ex_instruction;
    logic [31:0] ex_pc;
    logic [31:0] ex_imm32;
    logic [31:0] ex_a;               // operands from pr_id_ex
    logic [31:0] ex_b;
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
    logic        ex_borrow;          // alu: less-than in three parts (slt, sltu and the blu)
    logic        ex_lt_same;
    logic        ex_lt_sign;
    logic [31:0] ex_pc_plus4;        // blu: link value
    logic [31:0] ex_target;          // blu: redirect target
    logic        id_late;            // result not usable by the next instruction (see hazard_unit)
    logic        id_fwd_ok;          // writes a register other than x0 (ID, then with the instruction)
    logic        ex_fwd_ok;
    logic        mem_fwd_ok;
    logic        wb_fwd_ok;
    logic        ex_late_ok;         // ex_fwd_ok and late
    logic [31:0] ex_sum;             // alu: add / subtract result (forwarding)
    logic [31:0] ex_logic;           // alu: and / or / xor result (forwarding)
    logic        ex_sh_left;         // shift left (copy of ex_alu_op[3])
    logic [31:0] ex_sh_part;         // shifter, first half
    logic        ex_sh_fill;
    logic        ex_is_shift;        // shift in EX: computed in MEM by the shifter
    logic        ex_busy;            // multiply / divide in EX not finished: hold IF, ID, EX
    logic        ex_mdu_last;        // mdu: finished in the next cycle
    logic [31:0] ex_mdu_res;         // mdu result (to pr_ex_mem)

    // ---------- MEM ----------
    logic [31:0] mem_instruction;
    logic [31:0] mem_alu_res;
    logic        mem_reg_write;
    logic [4:0]  mem_rd;
    logic [31:0] mem_load_data;      // loaded value, upper bits 0 for a byte / halfword
    logic        mem_load_sign;      // its extension bit
    logic [31:0] wb_other;           // result of everything but loads
    logic [31:0] wb_load;            // loaded value, 0 for other instructions
    logic        wb_fill_1;          // extension of bits 15:8
    logic        wb_fill_2;          // extension of bits 31:16
    logic [31:0] mem_mdu_res;        // pr_ex_mem: MDU result
    logic [31:0] mem_link;           // pr_ex_mem: PC + 4 of JAL / JALR; bit 0: slt / sltu
    logic [31:0] mem_sh_part;        // pr_ex_mem: shift value after the first half
    logic        mem_sh_fill;
    logic        mem_sh_amt0;
    logic        mem_sh_left;
    logic [31:0] mem_sh_res;         // shifter result (0 when no shift is in MEM)
    logic        mem_load_w;         // LW
    logic        mem_load_sub;       // byte or halfword load
    logic [31:0] mem_fwd;            // result of the instruction in MEM, except loads
    logic [2:0]  mem_lsu_op;         // pr_ex_mem: {unsigned, size} of a load
    logic [1:0]  mem_addr_lo;        // pr_ex_mem: load byte offset (lsu adder)
    logic        mem_access;         // pr_ex_mem: a load or store is in MEM
    logic        mem_wait;           // it is not finished: every stage holds
    logic        mem_waited;         // it has waited: its word is not in dmem_rdata_fast
    logic        ex_go;              // the instruction in EX may start (memory request, mdu)
    logic        mem_taken;          // pr_ex_mem: redirect (drives the PC mux)
    logic [31:0] mem_target;         // pr_ex_mem: redirect target
    logic        mem_rf_write;       // MEM instruction writes rd (to pr_mem_wb and forwarding)

    // ---------- WB ----------
    logic [31:0] wb_result;          // pr_mem_wb: value for rd
    logic [4:0]  wb_rd;
    logic        wb_reg_write;
    logic        wb_rf_write;        // register write enable (WB writes the register file)

    // ---------- hazard unit ----------
    logic        match_rs1_ex, match_rs1_mem, match_rs1_wb, reads_rs1;  // register number matches (operand_comparator)
    logic        match_rs2_ex, match_rs2_mem, match_rs2_wb, reads_rs2;
    logic        sel_a_ex, sel_a_mem, sel_a_wb, sel_a_rf;                // operand sources
    logic        sel_b_ex, sel_b_mem, sel_b_wb, sel_b_rf;
    logic        stall_pc;
    logic        stall_if_id;
    logic        stall_id_ex;
    logic        stall_ex_mem;
    logic        stall_mem_wb;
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

    // what ID needs at its start, decoded one stage early
    early_decode u_early_decode (
        .instruction (if_instruction),
        .a_reg       (if_a_reg),
        .b_reg       (if_b_reg),
        .a_pc        (if_a_pc),
        .late        (if_late),
        .imm_src     (if_imm_src)
    );

    pr_if_id u_pr_if_id (
        .clk            (clk),
        .rst            (rst),
        .pipeline_flush (flush_if_id),
        .pipeline_stall (stall_if_id),
        .if_instruction (if_instruction),
        .if_pc          (if_pc),
        .if_a_pc        (if_a_pc),
        .if_b_reg       (if_b_reg),
        .if_late        (if_late),
        .if_imm_src     (if_imm_src),
        .id_instruction (id_instruction),
        .id_pc          (id_pc),
        .id_a_pc        (id_a_pc),
        .id_b_reg       (id_b_reg),
        .id_late        (id_late),
        .id_imm_src     (id_imm_src),
        .id_rs1         (id_rs1),
        .id_rs2         (id_rs2)
    );

    // register number matches: compared in IF, registered for ID
    operand_comparator u_operand_comparator (
        .clk           (clk),
        .rst           (rst),
        .stall         (stall_if_id),
        .ex_busy       (ex_busy),
        .mem_wait      (mem_wait),
        .if_rs1        (if_instruction[19:15]),
        .if_rs2        (if_instruction[24:20]),
        .if_a_reg      (if_a_reg),
        .if_b_reg      (if_b_reg),
        .id_rd         (id_instruction[11:7]),
        .ex_rd         (ex_rd),
        .mem_rd        (mem_rd),
        .id_ok         (id_fwd_ok),
        .ex_ok         (ex_fwd_ok),
        .mem_ok        (mem_fwd_ok),
        .match_rs1_ex  (match_rs1_ex),
        .match_rs1_mem (match_rs1_mem),
        .match_rs1_wb  (match_rs1_wb),
        .reads_rs1     (reads_rs1),
        .match_rs2_ex  (match_rs2_ex),
        .match_rs2_mem (match_rs2_mem),
        .match_rs2_wb  (match_rs2_wb),
        .reads_rs2     (reads_rs2)
    );

    // =====================================================================
    // ID
    // =====================================================================
    control_unit u_control (
        .instruction (id_instruction),
        .reg_write   (id_reg_write),
        .imm_src     (),             // from early_decode, through pr_if_id
        .alu_src     (),             // operand kinds come from early_decode
        .a_src       (),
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

    // read in ID, written by WB at the end of its cycle
    regfile u_regfile (
        .clk       (clk),
        .reg_write (wb_rf_write),
        .rs1       (id_rs1),
        .rs2       (id_rs2),
        .rd        (wb_rd),
        .wdata     (wb_result),
        .rdata1    (),
        .rdata2    (),
        .raw1      (id_rf_raw1),
        .raw2      (id_rf_raw2)
    );

    // Final operands (forwarding included, see hazard_unit and operand_mux):
    //   a: rs1, PC (id_a_pc, AUIPC) or 0 (LUI)
    //   b: rs2 (id_b_reg) or the immediate
    // The kinds are decoded in IF (early_decode).
    // ex_alu_op[0] = 1: the instruction in EX is an add or subtract. A late
    // producer in EX sets a select too, but then ID stalls and EX gets a bubble.
    operand_mux u_id_a_mux (
        .ex_arith  (ex_sum),
        .ex_logic  (ex_logic),
        .mem_fwd   (mem_fwd),
        .load_w    (dmem_rdata_fast),
        .wb_result (wb_result),
        .rf        (id_rf_raw1),
        .other     (id_pc),
        .s_arith   (sel_a_ex & ex_alu_op[0]),
        .s_logic   (sel_a_ex),
        .s_mem     (sel_a_mem),
        .s_load    (sel_a_mem & mem_load_w),
        .s_wb      (sel_a_wb),
        .s_rf      (sel_a_rf),
        .s_other   (id_a_pc),
        .y         (id_a)
    );

    operand_mux u_id_b_mux (
        .ex_arith  (ex_sum),
        .ex_logic  (ex_logic),
        .mem_fwd   (mem_fwd),
        .load_w    (dmem_rdata_fast),
        .wb_result (wb_result),
        .rf        (id_rf_raw2),
        .other     (id_imm32),
        .s_arith   (sel_b_ex & ex_alu_op[0]),
        .s_logic   (sel_b_ex),
        .s_mem     (sel_b_mem),
        .s_load    (sel_b_mem & mem_load_w),
        .s_wb      (sel_b_wb),
        .s_rf      (sel_b_rf),
        .s_other   (~id_b_reg),
        .y         (id_b)
    );

    // Hazard flag, decoded here and carried along (id_late comes from early_decode).
    logic [9:0] id_alu_op_g;
    assign id_fwd_ok   = id_reg_write & (id_instruction[11:7] != 5'd0);
    // the result groups are off for instructions of other units, so their ALU
    // result is 0; [8] (unsigned) and [5] (subtract) stay for the branch compares
    assign id_alu_op_g = id_alu_op & {2'b11, {2{id_unit[U_ALU]}}, 1'b1, {5{id_unit[U_ALU]}}};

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
        .ex_instruction (ex_instruction),
        .ex_pc          (ex_pc),
        .ex_imm32       (ex_imm32),
        .ex_a           (ex_a),
        .ex_b           (ex_b),
        .id_alu_op      (id_alu_op_g),
        .id_lsu_op      (id_lsu_op),
        .id_mdu_op      (id_mdu_op),
        .ex_alu_op      (ex_alu_op),
        .ex_sh_left     (ex_sh_left),
        .ex_lsu_op      (ex_lsu_op),
        .ex_mdu_op      (ex_mdu_op),
        .id_unit        (id_unit),
        .id_blu_op      (id_blu_op),
        .id_reg_write   (id_reg_write),
        .id_result_src  (id_result_src),
        .ex_unit        (ex_unit),
        .ex_blu_op      (ex_blu_op),
        .ex_reg_write   (ex_reg_write),
        .ex_result_src  (ex_result_src),
        .id_fwd_ok      (id_fwd_ok),
        .id_late_ok     (id_fwd_ok & id_late),
        .ex_fwd_ok      (ex_fwd_ok),
        .ex_late_ok     (ex_late_ok)
    );

    // =====================================================================
    // EX
    // =====================================================================
    assign ex_rd = ex_instruction[11:7];

    // ALU unit
    alu u_alu (
        .A      (ex_a),
        .B      (ex_b),
        .alu_ctl({ex_alu_op[9:3], 1'b0, ex_alu_op[1:0]}),   // slt / sltu: result bit in mem_link
        .out    (ex_alu_res),
        .zero   (),                // unused: branches use the blu
        .lt     (),
        .borrow  (ex_borrow),
        .lt_same (ex_lt_same),
        .lt_sign (ex_lt_sign),
        .sum    (ex_sum),
        .logic_out (ex_logic)
    );

    // branch unit: branch decision, targets (own rs1 + imm adder for JALR)
    // and the link value PC + 4
    blu u_blu (
        .op           (ex_blu_op),
        .rs1          (ex_a),
        .rs2          (ex_b),
        .borrow       (ex_borrow),
        .lt_same      (ex_lt_same),
        .lt_sign      (ex_lt_sign),
        .pc           (ex_pc),
        .imm          (ex_imm32),
        .taken        (ex_taken),
        .target       (ex_target),
        .link         (ex_pc_plus4)
    );

    // nothing starts on the wrong path or while the access in MEM waits
    assign ex_go = ~mem_taken & ~mem_wait;

    // load / store unit. EX half: own rs1 + imm adder, store_unit and the
    // data request (the memory captures it at the rising edge). MEM half:
    // load_unit on the word that comes back one cycle later, with the load's
    // size / sign and byte offset carried in pr_ex_mem (lsu_op, addr_lo).
    lsu u_lsu (
        .rst          (rst),
        .valid        (ex_unit[U_LSU] & ex_go),
        .op           (ex_lsu_op),
        .rs1          (ex_a),
        .rs2          (ex_b),
        .imm          (ex_imm32),
        .dmem_addr    (dmem_addr),
        .dmem_wdata   (dmem_wdata),
        .dmem_byte_en (dmem_byte_en),
        .dmem_read    (dmem_read),
        .addr_lo      (ex_addr_lo),
        .mem_op       (mem_lsu_op),
        .mem_addr_lo  (mem_addr_lo),
        .dmem_rdata   (dmem_rdata),
        .load_data    (mem_load_data),
        .load_sign    (mem_load_sign)
    );

    // multiply / divide unit next to the ALU: starts in EX from the
    // operands in pr_id_ex, result into pr_ex_mem (mdu_res). A multiply holds EX (ex_busy)
    // for its setup cycle; a divide holds EX until the divider is done.

    // ex_busy is the busy output of the mdu, from a register: set when a multiply
    // or divide enters EX, cleared after its last busy cycle. A redirect flushes
    // the instruction and with it ex_busy.
    always_ff @(posedge clk) begin
        if (rst || flush_id_ex) ex_busy <= 1'b0;
        else if (mem_wait)      ex_busy <= ex_busy;
        else if (!stall_id_ex)  ex_busy <= id_unit[U_MDU];
        else                    ex_busy <= ~ex_mdu_last;
    end

    mdu u_mdu (
        .clk    (clk),
        .rst    (rst),
        .valid  (ex_unit[U_MDU]),
        .go     (ex_go),
        .rs1    (ex_a),
        .rs2    (ex_b),
        .funct3 (ex_mdu_op),
        .busy   (),
        .last   (ex_mdu_last),
        .result (ex_mdu_res)
    );

    // first half of a shift; the second half is in MEM
    assign ex_is_shift = ex_alu_op[3] | ex_alu_op[4];   // sll / srl / sra

    shifter_ex u_shifter_ex (
        .a      (ex_a),
        .shamt  (ex_b[4:0]),
        .op_sll (ex_sh_left),
        .op_sra (ex_alu_op[9]),
        .part   (ex_sh_part),
        .fill   (ex_sh_fill)
    );

    logic ex_is_load;
    assign ex_is_load = ex_unit[U_LSU] & ~ex_lsu_op[3];          // lsu_op[3] = store

    pr_ex_mem u_pr_ex_mem (
        .clk             (clk),
        .rst             (rst),
        .pipeline_flush  (flush_ex_mem),
        .pipeline_stall  (stall_ex_mem),
        .ex_is_link      (ex_result_src == 2'b10),
        .ex_is_mdu       (ex_unit[U_MDU]),
        .ex_is_shift     (ex_is_shift),
        .ex_is_load_w    (ex_is_load & (ex_lsu_op[1:0] == 2'b10)),
        .ex_is_load_sub  (ex_is_load & (ex_lsu_op[1:0] != 2'b10)),
        .ex_access       (ex_unit[U_LSU]),
        .ex_instruction  (ex_instruction),
        .ex_alu_res      (ex_alu_res),
        .ex_pc_plus4     (ex_pc_plus4),
        .ex_borrow       (ex_borrow),
        .ex_slt_same     (ex_alu_op[2] & ex_lt_same),
        .ex_slt_sign     (ex_alu_op[2] & ex_lt_sign),
        .ex_mdu_res      (ex_mdu_res),
        .ex_sh_part      (ex_sh_part),
        .ex_sh_fill      (ex_sh_fill),
        .ex_sh_amt0      (ex_b[0]),
        .ex_sh_left      (ex_sh_left),
        .ex_lsu_op       (ex_lsu_op[2:0]),
        .ex_addr_lo      (ex_addr_lo),
        .ex_target       (ex_target),
        .mem_instruction (mem_instruction),
        .mem_alu_res     (mem_alu_res),
        .mem_link        (mem_link),
        .mem_mdu_res     (mem_mdu_res),
        .mem_sh_part     (mem_sh_part),
        .mem_sh_fill     (mem_sh_fill),
        .mem_sh_amt0     (mem_sh_amt0),
        .mem_sh_left     (mem_sh_left),
        .mem_load_w      (mem_load_w),
        .mem_load_sub    (mem_load_sub),
        .mem_access      (mem_access),
        .mem_lsu_op      (mem_lsu_op),
        .mem_addr_lo     (mem_addr_lo),
        .mem_target      (mem_target),
        .ex_reg_write    (ex_reg_write),
        .ex_fwd_ok       (ex_fwd_ok),
        .ex_taken        (ex_taken),
        .mem_reg_write   (mem_reg_write),
        .mem_fwd_ok      (mem_fwd_ok),
        .mem_taken       (mem_taken)
    );

    // =====================================================================
    // MEM
    // =====================================================================
    assign mem_rd       = mem_instruction[11:7];
    assign mem_rf_write = mem_reg_write & ~rst;
    assign mem_wait     = mem_access & ~dmem_ready;

    // a word that waited is forwarded from WB only, so that nothing stands between
    // the memory and the operand muxes
    always_ff @(posedge clk) begin
        if (rst) mem_waited <= 1'b0;
        else     mem_waited <= mem_wait;
    end

    // load data: lsu MEM half (instance in EX above)

    shifter_mem u_shifter_mem (
        .part   (mem_sh_part),
        .fill   (mem_sh_fill),
        .shamt0 (mem_sh_amt0),
        .op_sll (mem_sh_left),
        .y      (mem_sh_res)
    );

    // result: every source is 0 unless its instruction is in MEM. mem_fwd and a
    // loaded word also go to the operand muxes in ID, the word by its own input;
    // byte and halfword loads take the extra step of load_unit and are forwarded
    // from WB.
    assign mem_fwd    = (mem_alu_res | mem_link | mem_mdu_res) | mem_sh_res;

    pr_mem_wb u_pr_mem_wb (
        .clk            (clk),
        .rst            (rst),
        .pipeline_flush (1'b0),
        .pipeline_stall (stall_mem_wb),
        .mem_fwd        (mem_fwd),
        .mem_load_data  (mem_load_data),
        .mem_load_sign  (mem_load_sign),
        .mem_is_load    (mem_load_w | mem_load_sub),
        .mem_load_size  (mem_lsu_op[1:0]),
        .mem_rd         (mem_rd),
        .wb_other       (wb_other),
        .wb_load        (wb_load),
        .wb_fill_1      (wb_fill_1),
        .wb_fill_2      (wb_fill_2),
        .wb_rd          (wb_rd),
        .mem_reg_write  (mem_rf_write),
        .wb_reg_write   (wb_reg_write),
        .mem_fwd_ok     (mem_fwd_ok),
        .wb_fwd_ok      (wb_fwd_ok)
    );

    // =====================================================================
    // WB
    // =====================================================================
    // loaded value or other result (one of them is 0), and the extension bits
    assign wb_result   = wb_other | wb_load | {{16{wb_fill_2}}, {8{wb_fill_1}}, 8'd0};
    assign wb_rf_write = wb_reg_write & ~rst;

    // =====================================================================
    // Hazards: forwarding selects, late-result stall, divide hold, flushes
    // after a taken branch / jump
    // =====================================================================
    hazard_unit u_hazard_unit (
        .match_rs1_ex  (match_rs1_ex),
        .match_rs1_mem (match_rs1_mem),
        .match_rs1_wb  (match_rs1_wb),
        .reads_rs1     (reads_rs1),
        .match_rs2_ex  (match_rs2_ex),
        .match_rs2_mem (match_rs2_mem),
        .match_rs2_wb  (match_rs2_wb),
        .reads_rs2     (reads_rs2),
        .ex_late       (ex_late_ok),
        .mem_late      (mem_load_sub | (mem_load_w & mem_waited)),
        .ex_busy       (ex_busy),
        .mem_wait      (mem_wait),
        .mem_taken     (mem_taken),
        .sel_a_ex      (sel_a_ex),
        .sel_a_mem     (sel_a_mem),
        .sel_a_wb      (sel_a_wb),
        .sel_a_rf      (sel_a_rf),
        .sel_b_ex      (sel_b_ex),
        .sel_b_mem     (sel_b_mem),
        .sel_b_wb      (sel_b_wb),
        .sel_b_rf      (sel_b_rf),
        .stall_pc      (stall_pc),
        .stall_if_id   (stall_if_id),
        .stall_id_ex   (stall_id_ex),
        .stall_ex_mem  (stall_ex_mem),
        .stall_mem_wb  (stall_mem_wb),
        .flush_if_id   (flush_if_id),
        .flush_id_ex   (flush_id_ex),
        .flush_ex_mem  (flush_ex_mem)
    );

endmodule
