`timescale 1ns/1ps

// =============================================================================
// Module : dpbram
// File   : memory/rtl/dpbram.sv
// -----------------------------------------------------------------------------
// Dual-port block RAM with one clock.
//
// Parameters
//   WIDTH      bits per word (8: one byte, so each byte has its own write enable)
//   DEPTH      number of words
//   INIT_FILE  hex file loaded at start, one word per line; "" = not loaded
//
// Ports
//   clk      in   1                clock
//   a_en     in   1                port A: 1 = read, 0 = a_rdata holds
//   a_addr   in   $clog2(DEPTH)    port A: address
//   a_rdata  out  WIDTH            port A: word, one cycle after the address
//   b_we     in   1                port B: 1 = write, 0 = read
//   b_addr   in   $clog2(DEPTH)    port B: address
//   b_wdata  in   WIDTH            port B: word to write
//   b_rdata  out  WIDTH            port B: word, one cycle after the address;
//                                  holds during a write
//
// Port B reads or writes in a cycle, never both. A word written by B is seen by a
// read in the next cycle or later; reading it on A in the same cycle is not
// defined. The array and the outputs have no reset: a block RAM cannot clear
// its contents.
// =============================================================================
module dpbram #(
    parameter int WIDTH     = 8,
    parameter int DEPTH     = 2048,
    parameter     INIT_FILE = ""
) (
    input  logic                     clk,

    // port A: read only
    input  logic                     a_en,
    input  logic [$clog2(DEPTH)-1:0] a_addr,
    output logic [WIDTH-1:0]         a_rdata,

    // port B: read or write
    input  logic                     b_we,
    input  logic [$clog2(DEPTH)-1:0] b_addr,
    input  logic [WIDTH-1:0]         b_wdata,
    output logic [WIDTH-1:0]         b_rdata
);
    logic [WIDTH-1:0] mem [0:DEPTH-1] /* synthesis syn_ramstyle = "block_ram" */;

    initial if (INIT_FILE != "") $readmemh(INIT_FILE, mem);

    always_ff @(posedge clk)
        if (a_en) a_rdata <= mem[a_addr];

    always_ff @(posedge clk)
        if (b_we) mem[b_addr] <= b_wdata;
        else      b_rdata     <= mem[b_addr];
endmodule
