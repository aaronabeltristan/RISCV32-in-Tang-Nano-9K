`timescale 1ns/1ps

// =============================================================================
// Module : pr_if_id
// File   : core/rtl/datapath/pr_if_id.sv
// -----------------------------------------------------------------------------
// Pipeline register between IF and ID.
//
// Ports
//   clk              in   1   clock
//   rst              in   1   synchronous reset, active high
//   pipeline_flush   in   1   1 = load a bubble (taken branch / jump in EX)
//   pipeline_stall   in   1   1 = hold (load-use stall)
//   if_instruction   in  32   fetched instruction
//   if_pc            in  32   its PC
//   id_instruction   out 32   instruction in ID
//   id_pc            out 32   its PC
//
// Rising edge: rst or flush -> NOP (addi x0, x0, 0) and PC 0; else if not
// stall -> load. Reset and flush win over stall.
// =============================================================================
module pr_if_id (
    input  logic        clk,
    input  logic        rst,
    input  logic        pipeline_flush,
    input  logic        pipeline_stall,

    input  logic [31:0] if_instruction,
    input  logic [31:0] if_pc,
    output logic [31:0] id_instruction,
    output logic [31:0] id_pc
);
    localparam logic [31:0] NOP = 32'h0000_0013; // addi x0, x0, 0

    always_ff @(posedge clk) begin
        if (rst || pipeline_flush) begin
            id_instruction <= NOP;
            id_pc          <= 32'd0;
        end else if (!pipeline_stall) begin
            id_instruction <= if_instruction;
            id_pc          <= if_pc;
        end
    end
endmodule