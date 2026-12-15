`timescale 1ns/1ps

// =============================================================================
// Module : instruction_memory
// File   : core/sim/memory/instruction_memory.sv
// -----------------------------------------------------------------------------
// 1024 x 32 program memory (4 KB), loaded from MEM_FILE at start-up.
//
// Parameters
//   MEM_FILE  hex file for $readmemh, one 32-bit word per line
//
// Ports
//   clk          in   1   clock
//   address      in  32   byte address (the PC); uses address[11:2]
//   instruction  out 32   word at address, registered on the falling edge
//
// Why the falling edge: block RAM reads only on a clock edge. The PC
// changes at the rising edge, the instruction appears at the falling
// edge, and the rest of the single-cycle datapath has the second half
// of the cycle. Cost: roughly half the maximum clock frequency.
// Addresses alias every 4 KB. No reset loop (keeps block RAM inference).
// =============================================================================
module instruction_memory #(parameter MEM_FILE="program/program1.hex") (
    input logic clk,
    input logic [31:0] address,
    output logic [31:0] instruction
);

    logic [31:0] memory [0:1023];    // 1K words = 4 KB
    logic [9:0] usable_address;

    assign usable_address = address[11:2];    // word index; [1:0] and [31:12] ignored

    always_ff @(negedge clk) begin    // falling edge: see header
        instruction <= memory[usable_address];
    end

    initial begin
        $readmemh(MEM_FILE, memory);    // also initialises block RAM in synthesis
    end
    
endmodule