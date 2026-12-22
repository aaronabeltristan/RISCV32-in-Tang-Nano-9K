`timescale 1ns/1ps

// =============================================================================
// Module : instruction_memory
// File   : core/sim/memory/instruction_memory.sv
// -----------------------------------------------------------------------------
// Program memory: WORDS x 32 bits (default 1024 words = 4 KB), loaded from
// MEM_FILE at start-up.
//
// Parameters
//   WORDS     number of 32-bit words, a power of 2, at least 2
//             (AW = $clog2(WORDS) address bits; default 1024 = 4 KB)
//   MEM_FILE  hex file for $readmemh, one 32-bit word per line
//
// Ports
//   clk          in   1   clock
//   en           in   1   read enable: 0 = keep the current word (fetch stall)
//   address      in  32   byte address (instruction_addr); uses address[AW+1:2]
//                         (address[11:2] for 1024 words)
//   instruction  out 32   word at address, registered on the rising edge
//
// Rising-edge fetch: block RAM reads only on a clock edge. The core drives
// address with the next PC (the PC mux output; RESET_ADDR during reset), so on
// each rising edge the PC register and this memory capture the same address
// and the instruction for the new PC is ready a clock-to-output delay after
// the edge. During a stall the core drops en: the PC holds and the output
// register keeps the word of the current PC (block RAM clock enable).
//
// Addresses alias every WORDS * 4 bytes (4 KB for 1024 words). No reset loop
// (keeps block RAM inference).
// =============================================================================
module instruction_memory #(
    parameter int WORDS    = 1024,
    parameter     MEM_FILE = "program/program1.hex"
) (
    input logic clk,
    input logic en,
    input logic [31:0] address,
    output logic [31:0] instruction
);

    localparam int AW = $clog2(WORDS);          // 10 address bits for 1024 words

    logic [31:0] memory [0:WORDS-1];
    logic [AW-1:0] usable_address;

    assign usable_address = address[AW+1:2];    // word index: address[11:2] for 1024 words

    always_ff @(posedge clk) begin    // rising edge: see header
        if (en) instruction <= memory[usable_address];
    end

    initial begin
        $readmemh(MEM_FILE, memory);    // also initialises block RAM in synthesis
    end

    // simulation only: a WORDS that is not a power of 2 leaves addresses with
    // no word behind them
    // synthesis translate_off
    initial begin
        if (WORDS < 2 || WORDS != (1 << AW))
            $error("instruction_memory: WORDS = %0d is not a power of 2 (at least 2)", WORDS);
    end
    // synthesis translate_on

endmodule
