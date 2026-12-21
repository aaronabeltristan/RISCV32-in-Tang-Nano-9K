`timescale 1ns/1ps

// =============================================================================
// Module : program_counter
// File   : core/rtl/datapath/program_counter.sv
// -----------------------------------------------------------------------------
// Holds the PC of the instruction in IF (32 flip-flops).
//
// Parameters
//   RESET_ADDR  reset vector, from rv32_core (default 0)
//
// Ports
//   clk      in   1   clock
//   rst      in   1   synchronous reset, active high
//   stall    in   1   1 = hold the PC (load-use stall or divide hold)
//   pc_next  in  32   next PC, from the PC mux in rv32_core
//   pc_curr  out 32   current PC
//
// Rising edge: rst = 1 -> PC = RESET_ADDR (reset vector), else if not stall ->
// PC = pc_next. Synchronous reset, the same style as every register in the
// design. No alignment check (no misaligned-fetch exception).
// =============================================================================
module program_counter #(parameter logic [31:0] RESET_ADDR = 32'h0000_0000) (
    input logic clk,
    input logic rst,
    input logic stall,                // 1 = hold the current PC (load-use stall or divide hold)
    input logic [31:0] pc_next,
    output logic [31:0] pc_curr
);
    always_ff @(posedge clk) begin
        if (rst) pc_curr <= RESET_ADDR;    // reset vector
        else if (!stall) pc_curr <= pc_next;
    end
    
endmodule