`timescale 1ns/1ps

// =============================================================================
// Module : program_counter
// File   : core/rtl/datapath/program_counter.sv
// -----------------------------------------------------------------------------
// Holds the address of the current instruction (32 flip-flops).
//
// Ports
//   clk      in   1   clock
//   rst      in   1   synchronous reset, active high
//   pc_next  in  32   next PC, from the PC mux in rv32i_core
//   pc_curr  out 32   current PC
//
// Rising edge: rst = 1 -> PC = 0 (reset vector), else PC = pc_next.
// Synchronous reset, the same style as every register in the design.
// No alignment check (no misaligned-fetch exception).
// =============================================================================
module program_counter (
    input logic clk,
    input logic rst,
    input logic [31:0] pc_next,
    output logic [31:0] pc_curr
);
    always_ff @(posedge clk) begin
        if (rst) pc_curr <= 32'd0;    // reset vector
        else pc_curr <= pc_next;
    end
    
endmodule