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
//   pipeline_flush   in   1   1 = load a bubble (divide holds EX, or redirect:
//                             the instruction in EX is wrong-path)
//   pipeline_stall   in   1   1 = hold (tied 0 for now)
//   instruction      32   rd = [11:7] for the write; the rest is kept for the
//                         simulation view (unread bits are removed by synthesis)
//   alu_res          32   ALU result
//   pc_plus4         32   JAL / JALR link value
//   mdu_res          32   multiply / divide result (forwarded to EX from here)
//   lsu_op            3   {unsigned, size[1:0]} of a load, for load_unit
//   addr_lo           2   byte offset of the load address (lsu adder)
//   target           32   redirect target (blu)
//   sh_a             32   shift: value to shift (F1 output)
//   sh_amt            5   shift: amount (F2 output, bits [4:0])
//   sh_op             2   shift: {sll, sra}
//   is_shift          1   shift instruction: MEM uses the shifter result
//   taken             1   redirect (blu): the PC mux takes target in MEM
//   reg_write         1   write rd
//   result_src        2   00 ALU, 01 load, 10 PC + 4, 11 MDU
//
// Rising edge: rst or flush -> NOP, data 0, reg_write 0, taken 0; else if
// not stall -> load.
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
    input  logic [31:0] ex_mdu_res,
    input  logic [2:0]  ex_lsu_op,
    input  logic [1:0]  ex_addr_lo,
    input  logic [31:0] ex_target,
    input  logic [31:0] ex_sh_a,
    input  logic [4:0]  ex_sh_amt,
    input  logic [1:0]  ex_sh_op,
    input  logic        ex_is_shift,
    output logic [31:0] mem_instruction,
    output logic [31:0] mem_alu_res,
    output logic [31:0] mem_pc_plus4,
    output logic [31:0] mem_mdu_res,
    output logic [2:0]  mem_lsu_op,
    output logic [1:0]  mem_addr_lo,
    output logic [31:0] mem_target,
    output logic [31:0] mem_sh_a,
    output logic [4:0]  mem_sh_amt,
    output logic [1:0]  mem_sh_op,
    output logic        mem_is_shift,

    // controls
    input  logic        ex_reg_write,
    input  logic [1:0]  ex_result_src,
    input  logic        ex_taken,
    output logic        mem_reg_write,
    output logic [1:0]  mem_result_src,
    output logic        mem_taken
);
    localparam logic [31:0] NOP = 32'h0000_0013; // addi x0, x0, 0

    // MEM uses rd from the instruction, alu_res for the ALU result, lsu_op and
    // addr_lo for load_unit, pc_plus4 for JAL / JALR, taken and target for
    // the PC mux. A bubble clears the register write and the redirect.
    always_ff @(posedge clk) begin
        if (rst || pipeline_flush) begin
            mem_instruction <= NOP;
            mem_alu_res     <= 32'd0;
            mem_pc_plus4    <= 32'd0;
            mem_mdu_res     <= 32'd0;
            mem_lsu_op      <= 3'd0;
            mem_addr_lo     <= 2'd0;
            mem_target      <= 32'd0;
            mem_sh_a        <= 32'd0;
            mem_sh_amt      <= 5'd0;
            mem_sh_op       <= 2'b00;
            mem_is_shift    <= 1'b0;
            mem_reg_write   <= 1'b0;
            mem_result_src  <= 2'b00;
            mem_taken       <= 1'b0;
        end else if (!pipeline_stall) begin
            mem_instruction <= ex_instruction;
            mem_alu_res     <= ex_alu_res;
            mem_pc_plus4    <= ex_pc_plus4;
            mem_mdu_res     <= ex_mdu_res;
            mem_lsu_op      <= ex_lsu_op;
            mem_addr_lo     <= ex_addr_lo;
            mem_target      <= ex_target;
            mem_sh_a        <= ex_sh_a;
            mem_sh_amt      <= ex_sh_amt;
            mem_sh_op       <= ex_sh_op;
            mem_is_shift    <= ex_is_shift;
            mem_reg_write   <= ex_reg_write;
            mem_result_src  <= ex_result_src;
            mem_taken       <= ex_taken;
        end
    end
endmodule
