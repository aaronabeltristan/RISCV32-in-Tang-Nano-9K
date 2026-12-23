`timescale 1ns/1ps

// =============================================================================
// Module : pr_mem_wb
// File   : core/rtl/datapath/pr_mem_wb.sv
// -----------------------------------------------------------------------------
// Pipeline register between MEM and WB. Holds the result chosen in MEM (ALU
// result, link, load data or MDU result) with its destination register; WB
// writes the register file from here, and the same value goes to
// operand_mux in ID.
//
// Ports (each mem_<x> input has a wb_<x> output)
//   clk              in   1   clock
//   rst              in   1   synchronous reset, active high
//   pipeline_flush   in   1   1 = load a bubble (tied 0 for now)
//   pipeline_stall   in   1   1 = hold (tied 0 for now)
//   result           32   value for rd (write-back mux output in MEM)
//   rd                5   destination register
//   reg_write         1   write rd in WB
//
// Rising edge: rst or flush -> bubble: result 0, rd 0, reg_write 0 (no
// register write, nothing forwarded); else if not stall -> load.
// =============================================================================
module pr_mem_wb (
    input  logic        clk,
    input  logic        rst,
    input  logic        pipeline_flush,
    input  logic        pipeline_stall,

    // data
    input  logic [31:0] mem_result,
    input  logic [4:0]  mem_rd,
    output logic [31:0] wb_result,
    output logic [4:0]  wb_rd,

    // controls
    input  logic        mem_reg_write,
    input  logic        mem_fwd_ok,       // writes a register other than x0
    output logic        wb_reg_write,
    output logic        wb_fwd_ok
);

    // A bubble clears the register write; rd and result are cleared too, so a
    // bubble never matches a forwarding compare (rd = x0 is never forwarded).
    always_ff @(posedge clk) begin
        if (rst || pipeline_flush) begin
            wb_result    <= 32'd0;
            wb_rd        <= 5'd0;
            wb_reg_write <= 1'b0;
            wb_fwd_ok    <= 1'b0;
        end else if (!pipeline_stall) begin
            wb_result    <= mem_result;
            wb_rd        <= mem_rd;
            wb_reg_write <= mem_reg_write;
            wb_fwd_ok    <= mem_fwd_ok;
        end
    end
endmodule
