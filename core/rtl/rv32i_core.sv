`timescale 1ns/1ps

// =============================================================================
// Module : rv32i_core
// File   : core/rtl/rv32i_core.sv
// -----------------------------------------------------------------------------
// Single-cycle RV32I processor. Every instruction completes in one clock.
// Contains the control unit and the datapath but no memories: instruction
// and data memory connect through the two interfaces below.
//
// Ports
//   clk               in   1   clock
//   rst               in   1   synchronous reset, active high (PC -> 0)
//   instruction       in  32   instruction at pc_current (from instruction memory)
//   pc_current        out 32   current PC (debug)
//   instruction_addr  out 32   next PC, instruction memory address (0 during reset)
//   dmem_addr         out 32   data memory byte address (ALU result)
//   dmem_wdata        out 32   store data, already placed in its byte lanes
//   dmem_byte_en      out  4   byte-lane write enables (0000 = no store)
//   dmem_read         out  1   read strobe: 1 during a load (0 during reset)
//   dmem_rdata        in  32   data memory read word (asynchronous)
//
// Datapath per instruction class
//   class     A       B        ALU            result     next PC
//   R-type    rdata1  rdata2   funct3/funct7  ALU        PC + 4
//   I-ALU     rdata1  imm (I)  funct3/funct7  ALU        PC + 4
//   load      rdata1  imm (I)  ADD            load data  PC + 4
//   store     rdata1  imm (S)  ADD            -          PC + 4
//   branch    rdata1  rdata2   SUB/SLT/SLTU   -          taken ? PC + imm : PC + 4
//   JAL       -       -        -              PC + 4     PC + imm (J)
//   JALR      rdata1  imm (I)  ADD            PC + 4     (rs1 + imm) & ~1
//   LUI       0       imm (U)  ADD            ALU        PC + 4
//   AUIPC     PC      imm (U)  ADD            ALU        PC + 4
//
// Mux encodings (must match control_unit)
//   a_sel       00 = 0, 01 = rdata1, 10 = PC, 11 = unused
//   alu_src     0 = rdata2, 1 = imm
//   result_src  00 = ALU, 01 = load data, 10 = PC + 4
//   pc_src      00 = PC + 4, 01 = PC + imm, 10 = (rs1 + imm) & ~1
//
// Notes
//   - During reset the instruction at address 0 is still decoded, so
//     reg_write, mem_write and mem_read are gated with ~rst.
//   - FENCE, ECALL, EBREAK and other SYSTEM instructions do nothing (PC + 4).
//   - Rising-edge fetch: instruction memory reads instruction_addr (the next
//     PC) on the same edge that loads the PC, so the instruction for the new
//     PC is ready right after the edge and the datapath has the full cycle.
//     instruction_addr is 0 during reset so word 0 is ready when reset ends.
// =============================================================================
module rv32i_core (
    input  logic        clk,
    input  logic        rst,

    // instruction memory interface
    input  logic [31:0] instruction,
    output logic [31:0] pc_current,
    output logic [31:0] instruction_addr,

    // data memory interface
    output logic [31:0] dmem_addr,
    output logic [31:0] dmem_wdata,
    output logic [3:0]  dmem_byte_en,
    output logic        dmem_read,
    input  logic [31:0] dmem_rdata
);

    // ---------- control signals ----------
    logic       reg_write;
    logic [2:0] imm_src;
    logic       alu_src;
    logic [1:0] a_sel;
    logic [3:0] alu_op;
    logic       mem_write;
    logic       mem_read;
    logic [1:0] result_src;
    logic [1:0] pc_src;         // next-PC select, from branch_logic

    // ---------- datapath signals ----------
    logic [31:0] pc_mux_out;
    logic [31:0] jalr_out;
    logic [31:0] pc_plus4;
    logic [31:0] pc_plusimm;
    logic [31:0] rdata1, rdata2;
    logic [31:0] imm32;
    logic [31:0] src_a_mux_out, src_b_mux_out;
    logic [31:0] alu_res;
    logic        zero;
    logic [31:0] load_data;
    logic [31:0] result;

    control_unit u_control_unit (
        .instruction (instruction),
        .zero        (zero),
        .reg_write   (reg_write),
        .imm_src     (imm_src),
        .alu_src     (alu_src),
        .a_sel       (a_sel),
        .alu_op      (alu_op),
        .mem_write   (mem_write),
        .mem_read    (mem_read),
        .result_src  (result_src),
        .pc_src      (pc_src)
    );

    pc_adder u_pc_plusimm (    // branch / JAL target
        .A(pc_current),
        .B(imm32),
        .out(pc_plusimm)
    );

    pc_adder u_pc_plus4 (    // next sequential PC, return address
        .A(pc_current),
        .B(32'd4),
        .out(pc_plus4)
    );

    // JALR target: (rs1 + imm) with bit 0 cleared (spec)
    jalr_mask u_jalr_mask (
        .addr   (alu_res),
        .target (jalr_out)
    );

    // PC mux: 00 = PC + 4, 01 = PC + imm, 10 = JALR target (matches branch_logic PC_*)
    mux3 u_pc_mux (
        .d0  (pc_plus4),
        .d1  (pc_plusimm),
        .d2  (jalr_out),
        .sel (pc_src),
        .y   (pc_mux_out)
    );

    // instruction memory address: the next PC, 0 during reset so that word 0
    // is ready when reset ends (the PC register also holds 0 during reset)
    assign instruction_addr = rst ? 32'd0 : pc_mux_out;

    program_counter u_pc (
        .clk     (clk),
        .rst     (rst),
        .pc_next (pc_mux_out),            // from the PC mux
        .pc_curr (pc_current)
    );

    imm_generator u_imm_gen (
        .instr   (instruction),
        .imm_src (imm_src),
        .imm_ext (imm32)
    );

    regfile u_regfile (
        .clk       (clk),
        .reg_write (reg_write & ~rst),
        .rs1       (instruction[19:15]),    // rs1
        .rs2       (instruction[24:20]),    // rs2
        .rd        (instruction[11:7]),     // rd
        .wdata     (result),
        .rdata1    (rdata1),
        .rdata2    (rdata2)
    );

    // A mux: 00 = 0, 01 = rdata1, 10 = PC (matches controller A_*)
    mux3 u_src_a_mux (
        .d0  (32'd0),
        .d1  (rdata1),
        .d2  (pc_current),
        .sel (a_sel),
        .y   (src_a_mux_out)
    );

    // B mux: 0 = rdata2, 1 = imm (matches controller B_*)
    mux2 u_src_b_mux (
        .d0  (rdata2),
        .d1  (imm32),
        .sel (alu_src),
        .y   (src_b_mux_out)
    );

    alu u_alu (
        .A      (src_a_mux_out),
        .B      (src_b_mux_out),
        .alu_op (alu_op),
        .out    (alu_res),
        .zero   (zero)
    );

    lsu u_lsu (
        .mem_write   (mem_write & ~rst),    // no stores during reset
        .funct3      (instruction[14:12]),
        .addr        (alu_res),
        .store_data  (rdata2),
        .load_data   (load_data),
        .mem_rdata   (dmem_rdata),
        .mem_addr    (dmem_addr),
        .mem_wdata   (dmem_wdata),
        .mem_byte_en (dmem_byte_en)
    );

    // read strobe: 1 during a load; no reads during reset
    assign dmem_read = mem_read & ~rst;

    // result mux: 00 = ALU, 01 = load data, 10 = PC + 4 (matches controller RES_*)
    mux3 u_result_mux (
        .d0  (alu_res),
        .d1  (load_data),
        .d2  (pc_plus4),
        .sel (result_src),
        .y   (result)
    );

endmodule