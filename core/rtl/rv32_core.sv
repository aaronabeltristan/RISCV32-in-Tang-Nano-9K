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
//   instruction_addr  out 32   next fetch address: PC mux output, the current PC during a
//                              stall, RESET_ADDR during reset
//   dmem_addr         out 32   data byte address, rs1 + imm from the address adder (EX)
//   dmem_wdata        out 32   store data, already placed in its byte lanes (EX)
//   dmem_byte_en      out  4   byte-lane write enables, 0000 = no store (EX)
//   dmem_read         out  1   read strobe: 1 for a load in EX (0 during reset)
//   dmem_rdata        in  32   read word, one cycle after the request (used in MEM)
//
// Stages
//   IF   PC register, PC + 4, PC mux (PC + 4 / branch or JAL target / JALR target),
//        fetch-address mux for the stall; the instruction memory reads on the edge
//   ID   control_unit decodes every control once (alu_ctl, mem_*, result_src,
//        branch/jal/jalr; result_src 11 = MDU for the M extension); immediate;
//        register file read; forwarding from EX
//        and MEM; ALU operand select (A: 0 / rs1 / PC, B: rs2 / imm)
//   EX   ALU on operands straight from pr_id_ex; address adder rs1 + imm
//        (data address and JALR target); branch_comparator + branch_logic ->
//        pc_src; PC + imm, PC + 4; store_unit; the data request leaves here;
//        mdu: a multiply takes one cycle (product captured at the end of
//        EX); a divide stays here until the divider is done (3-19 cycles)
//   MEM  read data arrives; load_unit; mdu result; result mux (ALU / load /
//        PC + 4 / MDU) into pr_mem_wb
//   WB   register file write from pr_mem_wb; the same value reaches ID through
//        the bypass mux (register file write-through)
//
// Hazards (hazard_unit)
//   forwarding  ID takes the newer value: EX ALU result before MEM result before
//               the register file; x0 is never forwarded. In ID the late
//               sources are added last (ex_alu_res passes one 2:1 mux).
//   late result load, multiply or divide in EX, its rd read in ID: stall PC
//               and pr_if_id one cycle, bubble into pr_id_ex; the value then
//               comes from MEM
//   divide      while the divider runs (mdu busy): hold PC, pr_if_id and
//               pr_id_ex, bubbles into pr_ex_mem
//   redirect    pc_src != 00 in EX: flush pr_if_id and pr_id_ex (2-cycle penalty)
//
// Encodings (must match control_unit)
//   a_sel       00 = 0, 01 = rs1, 10 = PC        (used in ID)
//   alu_src     0 = rs2, 1 = imm                 (used in ID)
//   alu_ctl     see alu_ctrl.sv
//   result_src  00 = ALU, 01 = load data, 10 = PC + 4, 11 = MDU
//   pc_src      00 = PC + 4, 01 = PC + imm, 10 = (rs1 + imm) & ~1
//
// Notes
//   - Pipeline registers reset to a bubble, so nothing is written or stored
//     during reset; reg_write, mem_write and mem_read are also gated with ~rst.
//   - FENCE, ECALL, EBREAK and other SYSTEM instructions do nothing.
//   - EX forwards the ALU result only: a load in EX stalls instead, and when
//     JAL / JALR is in EX the instruction in ID is always flushed, so its link
//     value only ever reaches later instructions from MEM or the register file.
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

    // data memory interface
    output logic [31:0] dmem_addr,
    output logic [31:0] dmem_wdata,
    output logic [3:0]  dmem_byte_en,
    output logic        dmem_read,
    input  logic [31:0] dmem_rdata
);

    // Pipeline: IF | pr_if_id | ID | pr_id_ex | EX | pr_ex_mem | MEM | pr_mem_wb | WB
    //   IF   PC, PC + 4, PC mux, instruction memory (outside the core)
    //   ID   decode (all controls), register file read, forwarding from EX and MEM,
    //        ALU operand select (EX's ALU starts straight from pr_id_ex)
    //   EX   ALU, branch compare and decision, store unit; the data memory request leaves here
    //   MEM  data memory answer, load unit, result mux
    //   WB   register file write (pr_mem_wb), bypass to ID
    // ID decodes the instruction once; the controls travel with the data
    // through the pipeline registers. The 32-bit instruction also travels along
    // (EX and MEM use rd and funct3 from it).
    // A taken branch or jump is resolved in EX and flushes pr_if_id and
    // pr_id_ex (2-cycle penalty). A load, multiply or divide followed by an
    // instruction that reads its rd stalls one cycle (late result); a divide
    // also holds IF, ID and EX while it runs. Forwarding, stall and flush
    // decisions come from hazard_unit.

    // ---------- IF ----------
    logic [31:0] if_pc;
    logic [31:0] if_pc_plus4;
    logic [31:0] if_pc_mux_out;
    logic [31:0] if_fetch_addr;      // PC mux output, or the current PC during a stall

    // ---------- ID ----------
    logic [31:0] id_instruction;
    logic [31:0] id_pc;
    logic [2:0]  id_imm_src;
    logic        id_reg_write;
    logic        id_alu_src;
    logic [1:0]  id_a_sel;
    logic [9:0]  id_alu_ctl;
    logic        id_mem_write;
    logic        id_mem_read;
    logic [1:0]  id_result_src;
    logic        id_branch;
    logic        id_jal;
    logic        id_jalr;
    logic [31:0] id_imm32;
    logic [31:0] id_rf_raw1;         // register file outputs
    logic [31:0] id_rf_raw2;
    logic [31:0] id_rf_rdata1;       // after the WB bypass mux
    logic [31:0] id_rf_rdata2;
    logic [31:0] id_rdata1;          // after forwarding from EX / MEM (for EX: address, compare, store data)
    logic [31:0] id_rdata2;
    logic [31:0] id_fwd1_mid;        // register file or MEM result (the early part of the forwarding mux)
    logic [31:0] id_fwd2_mid;
    logic [31:0] id_alu_a_pre;       // ALU operand from the early sources (register file, PC, 0 / imm)
    logic [31:0] id_alu_b_pre;
    logic [31:0] id_alu_a_mid;       // ... or MEM result
    logic [31:0] id_alu_b_mid;
    logic [31:0] id_alu_a;           // ... or EX result: the final ALU operands
    logic [31:0] id_alu_b;
    logic        id_a_fwd_ex;        // combined selects (all early: register numbers and decode)
    logic        id_a_fwd_mem;
    logic        id_b_fwd_ex;
    logic        id_b_fwd_mem;
    logic [4:0]  id_rs1;
    logic [4:0]  id_rs2;

    // ---------- EX ----------
    logic [31:0] ex_instruction;
    logic [31:0] ex_pc;
    logic [31:0] ex_rdata1;
    logic [31:0] ex_rdata2;
    logic [31:0] ex_imm32;
    logic [4:0]  ex_rd;
    logic        ex_reg_write;
    logic [9:0]  ex_alu_ctl;
    logic        ex_mem_write;
    logic        ex_mem_read;
    logic [1:0]  ex_result_src;
    logic        ex_branch;
    logic        ex_jal;
    logic        ex_jalr;
    logic [1:0]  ex_pc_src;          // next-PC select, from branch_logic
    logic [31:0] ex_alu_a;           // ALU operands, straight from pr_id_ex
    logic [31:0] ex_alu_b;
    logic [31:0] ex_alu_res;
    logic        ex_br_eq;           // branch_comparator flags
    logic        ex_br_lt;
    logic        ex_br_ltu;
    logic [31:0] ex_jalr_out;
    logic [31:0] ex_pc_plus4;
    logic [31:0] ex_pc_plusimm;
    logic [31:0] ex_addr;            // rs1 + imm: load / store address and JALR target
    logic        ex_late;            // result ready only in MEM: load or MDU
    logic        ex_mdu;             // M-extension instruction in EX
    logic        ex_busy;            // divide in EX not finished: hold IF, ID, EX

    // ---------- MEM ----------
    logic [31:0] mem_instruction;
    logic [31:0] mem_alu_res;
    logic [31:0] mem_pc_plus4;
    logic        mem_reg_write;
    logic [1:0]  mem_result_src;
    logic [4:0]  mem_rd;
    logic [31:0] mem_load_data;
    logic [31:0] mem_mdu_res;        // MDU result (multiply / divide started in EX)
    logic [31:0] mem_result;
    logic        mem_rf_write;       // MEM instruction writes rd (to pr_mem_wb and forwarding)

    // ---------- WB ----------
    logic [31:0] wb_result;          // pr_mem_wb: value for rd
    logic [4:0]  wb_rd;
    logic        wb_reg_write;
    logic        wb_rf_write;        // register write enable (WB writes the register file)

    // ---------- hazard unit ----------
    logic [1:0]  id_fwd_a;           // 00 = register file, 01 = EX result, 10 = MEM result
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

    // PC mux: 00 = IF PC + 4, 01 = EX PC + imm, 10 = EX JALR target (matches branch_logic PC_*)
    mux3 u_pc_mux (
        .d0  (if_pc_plus4),
        .d1  (ex_pc_plusimm),
        .d2  (ex_jalr_out),
        .sel (ex_pc_src),
        .y   (if_pc_mux_out)
    );

    // fetch address: during a stall the PC holds, so the instruction
    // memory reads the current PC again and keeps presenting the same word
    mux2 u_fetch_addr_mux (
        .d0  (if_pc_mux_out),
        .d1  (if_pc),
        .sel (stall_pc),
        .y   (if_fetch_addr)
    );

    // instruction memory address: the next PC, RESET_ADDR during reset so that
    // the first instruction is ready when reset ends (the PC also holds RESET_ADDR)
    assign instruction_addr = rst ? RESET_ADDR : if_fetch_addr;

    program_counter #(.RESET_ADDR(RESET_ADDR)) u_pc (
        .clk     (clk),
        .rst     (rst),
        .stall   (stall_pc),
        .pc_next (if_pc_mux_out),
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
        .id_pc          (id_pc)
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
        .alu_ctl     (id_alu_ctl),
        .mem_write   (id_mem_write),
        .mem_read    (id_mem_read),
        .result_src  (id_result_src),
        .branch      (id_branch),
        .jal         (id_jal),
        .jalr        (id_jalr)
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
    // early and sits in front of the MEM and EX forwarding below (which are
    // newer and win). x0 is never bypassed.
    assign id_rf_rdata1 = (wb_rf_write && (wb_rd != 5'd0) && (wb_rd == id_rs1)) ? wb_result : id_rf_raw1;
    assign id_rf_rdata2 = (wb_rf_write && (wb_rd != 5'd0) && (wb_rd == id_rs2)) ? wb_result : id_rf_raw2;

    // Forwarding and ALU operand select, ordered by arrival time.
    // The selects and the register file (after the WB bypass), PC and imm are early in the cycle;
    // mem_result is late (after the load unit) and ex_alu_res is the latest
    // (after the whole ALU). So the early sources are combined first and the
    // late ones are added last: ex_alu_res passes through one 2:1 mux only.
    // hazard_unit: id_fwd_* 00 = register file, 01 = EX ALU result, 10 = MEM result.
    // EX forwards the ALU result only: a load in EX stalls (hazard_unit), and when JAL / JALR
    // is in EX the instruction in ID is always flushed, so its PC + 4 is never needed here.

    // rs1 / rs2 values for EX (address adder, branch comparator, store data)
    mux2 u_id_fwd1_mem (.d0(id_rf_rdata1), .d1(mem_result), .sel(id_fwd_a == 2'b10), .y(id_fwd1_mid));
    mux2 u_id_fwd1_ex  (.d0(id_fwd1_mid),  .d1(ex_alu_res), .sel(id_fwd_a == 2'b01), .y(id_rdata1));
    mux2 u_id_fwd2_mem (.d0(id_rf_rdata2), .d1(mem_result), .sel(id_fwd_b == 2'b10), .y(id_fwd2_mid));
    mux2 u_id_fwd2_ex  (.d0(id_fwd2_mid),  .d1(ex_alu_res), .sel(id_fwd_b == 2'b01), .y(id_rdata2));

    // ALU operand A: a_sel 00 = 0, 01 = rs1 (forwarded), 10 = PC (matches controller A_*)
    assign id_a_fwd_mem = (id_a_sel == 2'b01) && (id_fwd_a == 2'b10);
    assign id_a_fwd_ex  = (id_a_sel == 2'b01) && (id_fwd_a == 2'b01);

    mux3 u_id_alu_a_pre (
        .d0  (32'd0),
        .d1  (id_rf_rdata1),
        .d2  (id_pc),
        .sel (id_a_sel),
        .y   (id_alu_a_pre)
    );
    mux2 u_id_alu_a_mem (.d0(id_alu_a_pre), .d1(mem_result), .sel(id_a_fwd_mem), .y(id_alu_a_mid));
    mux2 u_id_alu_a_ex  (.d0(id_alu_a_mid), .d1(ex_alu_res), .sel(id_a_fwd_ex),  .y(id_alu_a));

    // ALU operand B: alu_src 0 = rs2 (forwarded), 1 = imm (matches controller B_*)
    assign id_b_fwd_mem = !id_alu_src && (id_fwd_b == 2'b10);
    assign id_b_fwd_ex  = !id_alu_src && (id_fwd_b == 2'b01);

    mux2 u_id_alu_b_pre (.d0(id_rf_rdata2), .d1(id_imm32),   .sel(id_alu_src),   .y(id_alu_b_pre));
    mux2 u_id_alu_b_mem (.d0(id_alu_b_pre), .d1(mem_result), .sel(id_b_fwd_mem), .y(id_alu_b_mid));
    mux2 u_id_alu_b_ex  (.d0(id_alu_b_mid), .d1(ex_alu_res), .sel(id_b_fwd_ex),  .y(id_alu_b));

    pr_id_ex u_pr_id_ex (
        .clk            (clk),
        .rst            (rst),
        .pipeline_flush (flush_id_ex),
        .pipeline_stall (stall_id_ex),
        .id_instruction (id_instruction),
        .id_pc          (id_pc),
        .id_rdata1      (id_rdata1),
        .id_rdata2      (id_rdata2),
        .id_imm32       (id_imm32),
        .id_alu_a       (id_alu_a),
        .id_alu_b       (id_alu_b),
        .ex_instruction (ex_instruction),
        .ex_pc          (ex_pc),
        .ex_rdata1      (ex_rdata1),
        .ex_rdata2      (ex_rdata2),
        .ex_imm32       (ex_imm32),
        .ex_alu_a       (ex_alu_a),
        .ex_alu_b       (ex_alu_b),
        .id_reg_write   (id_reg_write),
        .id_alu_ctl     (id_alu_ctl),
        .id_mem_write   (id_mem_write),
        .id_mem_read    (id_mem_read),
        .id_result_src  (id_result_src),
        .id_branch      (id_branch),
        .id_jal         (id_jal),
        .id_jalr        (id_jalr),
        .ex_reg_write   (ex_reg_write),
        .ex_alu_ctl     (ex_alu_ctl),
        .ex_mem_write   (ex_mem_write),
        .ex_mem_read    (ex_mem_read),
        .ex_result_src  (ex_result_src),
        .ex_branch      (ex_branch),
        .ex_jal         (ex_jal),
        .ex_jalr        (ex_jalr)
    );

    // =====================================================================
    // EX
    // =====================================================================
    assign ex_rd = ex_instruction[11:7];

    // ALU operands come straight from pr_id_ex (selected in ID)
    alu u_alu (
        .A      (ex_alu_a),
        .B      (ex_alu_b),
        .alu_ctl(ex_alu_ctl),
        .out    (ex_alu_res),
        .zero   ()                 // unused: branches use branch_comparator
    );

    // branch compare on rs1 / rs2 directly, in parallel with the ALU
    branch_comparator u_branch_comparator (
        .a   (ex_rdata1),
        .b   (ex_rdata2),
        .eq  (ex_br_eq),
        .lt  (ex_br_lt),
        .ltu (ex_br_ltu)
    );

    // branch decision: the controls come from pr_id_ex, the flags from branch_comparator
    branch_logic u_branch_logic (
        .branch (ex_branch),
        .jal    (ex_jal),
        .jalr   (ex_jalr),
        .eq     (ex_br_eq),
        .lt     (ex_br_lt),
        .ltu    (ex_br_ltu),
        .funct3 (ex_instruction[14:12]),
        .pc_src (ex_pc_src)
    );

    pc_adder u_ex_pc_plusimm (     // branch / JAL target
        .A   (ex_pc),
        .B   (ex_imm32),
        .out (ex_pc_plusimm)
    );

    pc_adder u_ex_pc_plus4 (       // JAL / JALR return address
        .A   (ex_pc),
        .B   (32'd4),
        .out (ex_pc_plus4)
    );

    // address adder: rs1 + imm, in parallel with the ALU. Loads, stores and JALR
    // only need this sum, so their paths skip the operand muxes and the ALU
    // result mux. (For these instructions the ALU computes the same sum, which
    // still goes to pr_ex_mem.)
    pc_adder u_ex_addr_adder (
        .A   (ex_rdata1),
        .B   (ex_imm32),
        .out (ex_addr)
    );

    // JALR target: (rs1 + imm) with bit 0 cleared (spec)
    jalr_mask u_jalr_mask (
        .addr   (ex_addr),
        .target (ex_jalr_out)
    );


    // data memory request: address, store data and strobes leave from EX; the
    // memory captures them at the rising edge (writes happen there, read data
    // comes back in MEM)
    assign dmem_addr = ex_addr;

    store_unit u_store_unit (
        .mem_write  (ex_mem_write & ~rst),   // no stores during reset
        .funct3     (ex_instruction[14:12]),
        .addr_lo    (ex_addr[1:0]),
        .store_data (ex_rdata2),
        .wdata      (dmem_wdata),
        .byte_en    (dmem_byte_en)
    );

    // read strobe: 1 during a load; no reads during reset
    assign dmem_read = ex_mem_read & ~rst;

    // multiply / divide unit next to the ALU: starts in EX from the forwarded
    // rs1 / rs2, result read in MEM. A multiply takes one EX cycle; a divide
    // holds EX (ex_busy) until the divider is done.
    assign ex_mdu = (ex_result_src == 2'b11);

    mdu u_mdu (
        .clk    (clk),
        .rst    (rst),
        .valid  (ex_mdu),
        .rs1    (ex_rdata1),
        .rs2    (ex_rdata2),
        .funct3 (ex_instruction[14:12]),
        .busy   (ex_busy),
        .result (mem_mdu_res)
    );

    // a load or an MDU instruction has its result only in MEM (hazard_unit)
    assign ex_late = ex_mem_read | ex_mdu;

    pr_ex_mem u_pr_ex_mem (
        .clk             (clk),
        .rst             (rst),
        .pipeline_flush  (flush_ex_mem),
        .pipeline_stall  (stall_ex_mem),
        .ex_instruction  (ex_instruction),
        .ex_alu_res      (ex_alu_res),
        .ex_pc_plus4     (ex_pc_plus4),
        .mem_instruction (mem_instruction),
        .mem_alu_res     (mem_alu_res),
        .mem_pc_plus4    (mem_pc_plus4),
        .ex_reg_write    (ex_reg_write),
        .ex_result_src   (ex_result_src),
        .mem_reg_write   (mem_reg_write),
        .mem_result_src  (mem_result_src)
    );

    // =====================================================================
    // MEM
    // =====================================================================
    assign mem_rd       = mem_instruction[11:7];
    assign mem_rf_write = mem_reg_write & ~rst;

    load_unit u_load_unit (
        .funct3    (mem_instruction[14:12]),
        .addr_lo   (mem_alu_res[1:0]),
        .rdata     (dmem_rdata),
        .load_data (mem_load_data)
    );

    // result mux: 00 = ALU, 01 = load data, 10 = PC + 4, 11 = MDU
    // (matches controller RES_*)
    mux4 u_result_mux (
        .d0  (mem_alu_res),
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
    // Hazards: forwarding into ID, late-result stall, divide hold, flushes
    // after a taken branch / jump
    // =====================================================================
    hazard_unit u_hazard_unit (
        .id_rs1        (id_rs1),
        .id_rs2        (id_rs2),
        .ex_rd         (ex_rd),
        .ex_reg_write  (ex_reg_write),
        .ex_late       (ex_late),
        .ex_busy       (ex_busy),
        .ex_pc_src     (ex_pc_src),
        .mem_rd        (mem_rd),
        .mem_reg_write (mem_rf_write),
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
