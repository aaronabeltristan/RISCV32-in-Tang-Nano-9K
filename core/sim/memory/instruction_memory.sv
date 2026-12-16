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
//   address      in  32   byte address (the NEXT PC, instruction_addr); uses address[11:2]
//   instruction  out 32   word at address, registered on the rising edge
//
// Rising-edge fetch: block RAM reads only on a clock edge. The core drives
// address with the next PC (the PC mux output, 0 during reset), so on each
// rising edge the PC register and this memory capture the same address. The
// instruction for the new PC is ready a clock-to-output delay after the edge,
// and the datapath has the full cycle.
//
// History: the first version read on the falling edge with address = PC.
// The instruction appeared half a cycle after the PC changed, leaving the
// datapath only the second half of the cycle. After place & route that
// limited Fmax to 8.74 MHz, below the 12 MHz target, so the fetch moved to
// the rising edge with the next PC as the address.
//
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

    always_ff @(posedge clk) begin    // rising edge: see header
        instruction <= memory[usable_address];
    end

    initial begin
        $readmemh(MEM_FILE, memory);    // also initialises block RAM in synthesis
    end
    
endmodule