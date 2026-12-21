`timescale 1ns/1ps

// =============================================================================
// Module : pr_id_ex
// File   : core/rtl/datapath/pr_id_ex.sv
// -----------------------------------------------------------------------------
// Pipeline register between ID and EX: the data for EX and every control
// decoded in ID.
//
// Ports (each id_<x> input has an ex_<x> output)
//   clk              in   1   clock
//   rst              in   1   synchronous reset, active high
//   pipeline_flush   in   1   1 = load a bubble (redirect or load-use)
//   pipeline_stall   in   1   1 = hold (tied 0 for now)
//   instruction      32   rd = [11:7] and funct3 = [14:12] are used in EX / MEM
//   pc               32   for PC + imm and PC + 4
//   rdata1, rdata2   32   forwarded rs1 / rs2 values: address adder, branch
//                         comparator, store data
//   imm32            32   immediate: address adder, PC + imm
//   alu_a, alu_b     32   final ALU operands, selected in ID
//   reg_write         1   write rd (in MEM)
//   alu_ctl          10   decoded ALU control, see alu_ctrl.sv
//   mem_write         1   store
//   mem_read          1   load
//   result_src        2   00 ALU, 01 load, 10 PC + 4, 11 MDU
//   branch, jal, jalr 1   for branch_logic
//
// Rising edge: rst or flush -> bubble: instruction NOP, data 0 and every
// control 0 (no register write, no memory access, no branch); else if not
// stall -> load.
// =============================================================================
module pr_id_ex (
    input  logic        clk,
    input  logic        rst,
    input  logic        pipeline_flush,
    input  logic        pipeline_stall,

    // data
    input  logic [31:0] id_instruction,
    input  logic [31:0] id_pc,
    input  logic [31:0] id_rdata1,
    input  logic [31:0] id_rdata2,
    input  logic [31:0] id_imm32,
    input  logic [31:0] id_alu_a,       // final ALU operands, selected in ID
    input  logic [31:0] id_alu_b,
    output logic [31:0] ex_instruction,
    output logic [31:0] ex_pc,
    output logic [31:0] ex_rdata1,
    output logic [31:0] ex_rdata2,
    output logic [31:0] ex_imm32,
    output logic [31:0] ex_alu_a,
    output logic [31:0] ex_alu_b,

    // controls (decoded in ID)
    input  logic        id_reg_write,
    input  logic [9:0]  id_alu_ctl,
    input  logic        id_mem_write,
    input  logic        id_mem_read,
    input  logic [1:0]  id_result_src,
    input  logic        id_branch,
    input  logic        id_jal,
    input  logic        id_jalr,
    output logic        ex_reg_write,
    output logic [9:0]  ex_alu_ctl,
    output logic        ex_mem_write,
    output logic        ex_mem_read,
    output logic [1:0]  ex_result_src,
    output logic        ex_branch,
    output logic        ex_jal,
    output logic        ex_jalr
);
    localparam logic [31:0] NOP = 32'h0000_0013; // addi x0, x0, 0

    // a bubble clears every control: no register write, no memory access,
    // no branch or jump. The instruction becomes a NOP (EX still reads rd and
    // funct3 from it, and the testbenches watch it).
    always_ff @(posedge clk) begin
        if (rst || pipeline_flush) begin
            ex_instruction <= NOP;
            ex_pc          <= 32'd0;
            ex_rdata1      <= 32'd0;
            ex_rdata2      <= 32'd0;
            ex_imm32       <= 32'd0;
            ex_alu_a       <= 32'd0;
            ex_alu_b       <= 32'd0;
            ex_reg_write   <= 1'b0;
            ex_alu_ctl     <= 10'd0;
            ex_mem_write   <= 1'b0;
            ex_mem_read    <= 1'b0;
            ex_result_src  <= 2'b00;
            ex_branch      <= 1'b0;
            ex_jal         <= 1'b0;
            ex_jalr        <= 1'b0;
        end else if (!pipeline_stall) begin
            ex_instruction <= id_instruction;
            ex_pc          <= id_pc;
            ex_rdata1      <= id_rdata1;
            ex_rdata2      <= id_rdata2;
            ex_imm32       <= id_imm32;
            ex_alu_a       <= id_alu_a;
            ex_alu_b       <= id_alu_b;
            ex_reg_write   <= id_reg_write;
            ex_alu_ctl     <= id_alu_ctl;
            ex_mem_write   <= id_mem_write;
            ex_mem_read    <= id_mem_read;
            ex_result_src  <= id_result_src;
            ex_branch      <= id_branch;
            ex_jal         <= id_jal;
            ex_jalr        <= id_jalr;
        end
    end
endmodule
