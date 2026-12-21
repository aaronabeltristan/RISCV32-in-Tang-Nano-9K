`timescale 1ns/1ps

// =============================================================================
// Module : pr_ex_mem
// File   : core/rtl/datapath/pr_ex_mem.sv
// -----------------------------------------------------------------------------
// Pipeline register between EX and MEM. The data memory request (address,
// store data, strobes) leaves directly from EX and is captured by the data
// memory at the same edge, so it is not carried here.
//
// Ports (each ex_<x> input has a mem_<x> output)
//   clk              in   1   clock
//   rst              in   1   synchronous reset, active high
//   pipeline_flush   in   1   1 = load a bubble (tied 0 for now)
//   pipeline_stall   in   1   1 = hold (tied 0 for now)
//   instruction      32   rd = [11:7] for the write, funct3 = [14:12] for load_unit
//   alu_res          32   ALU result; [1:0] is the load byte offset
//   pc_plus4         32   JAL / JALR link value
//   reg_write         1   write rd
//   result_src        2   00 ALU, 01 load, 10 PC + 4, 11 MDU (the MDU keeps
//                         its own product register, captured at the same edge)
//
// Rising edge: rst or flush -> NOP, data 0, reg_write 0; else if not stall
// -> load.
// =============================================================================
module pr_ex_mem (
    input  logic        clk,
    input  logic        rst,
    input  logic        pipeline_flush,
    input  logic        pipeline_stall,

    // data
    input  logic [31:0] ex_instruction,
    input  logic [31:0] ex_alu_res,
    input  logic [31:0] ex_pc_plus4,
    output logic [31:0] mem_instruction,
    output logic [31:0] mem_alu_res,
    output logic [31:0] mem_pc_plus4,

    // controls
    input  logic        ex_reg_write,
    input  logic [1:0]  ex_result_src,
    output logic        mem_reg_write,
    output logic [1:0]  mem_result_src
);
    localparam logic [31:0] NOP = 32'h0000_0013; // addi x0, x0, 0

    // MEM uses rd and funct3 from the instruction, alu_res for the ALU result
    // and the load byte offset, pc_plus4 for JAL / JALR. The memory request
    // itself leaves from EX, so address and store data are not carried here.
    // A bubble clears the register write.
    always_ff @(posedge clk) begin
        if (rst || pipeline_flush) begin
            mem_instruction <= NOP;
            mem_alu_res     <= 32'd0;
            mem_pc_plus4    <= 32'd0;
            mem_reg_write   <= 1'b0;
            mem_result_src  <= 2'b00;
        end else if (!pipeline_stall) begin
            mem_instruction <= ex_instruction;
            mem_alu_res     <= ex_alu_res;
            mem_pc_plus4    <= ex_pc_plus4;
            mem_reg_write   <= ex_reg_write;
            mem_result_src  <= ex_result_src;
        end
    end
endmodule
