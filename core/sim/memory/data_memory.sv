`timescale 1ns/1ps

// =============================================================================
// Module : data_memory
// File   : core/sim/memory/data_memory.sv
// -----------------------------------------------------------------------------
// Data memory: WORDS x 32 bits (default 256 words = 1 KB), four byte lanes.
//
// Parameters
//   WORDS  number of 32-bit words (AW = $clog2(WORDS) address bits)
//
// Ports
//   clk      in   1   clock
//   addr     in  32   byte address; uses addr[AW+1:2] (addr[9:2])
//   wdata    in  32   write data, already lane-placed by store_unit
//   byte_en  in   4   lane write enables
//   rdata    out 32   word at addr, registered on the rising edge
//
// Write: rising edge, only the lanes whose byte_en bit is set.
// Read:  synchronous (block RAM). The address comes from EX; the word is
//        ready after the edge, in MEM.
// Four 8-bit arrays give each lane its own write enable.
// No reset loop: contents are not cleared (v1 lesson). Aliases every 1 KB.
// =============================================================================
module data_memory #(parameter int WORDS = 256) (
    input  logic        clk,
    input  logic [31:0] addr,       // byte address
    input  logic [31:0] wdata,
    input  logic [3:0]  byte_en,
    output logic [31:0] rdata
);

    localparam int AW = $clog2(WORDS);          // 8 address bits for 256 words

    logic [7:0] lane0 [0:WORDS-1];              // bits  7:0
    logic [7:0] lane1 [0:WORDS-1];              // bits 15:8
    logic [7:0] lane2 [0:WORDS-1];              // bits 23:16
    logic [7:0] lane3 [0:WORDS-1];              // bits 31:24

    logic [AW-1:0] index;
    assign index = addr[AW+1:2];                // word index: addr[9:2]

    always_ff @(posedge clk) begin
        if (byte_en[0]) lane0[index] <= wdata[7:0];
        if (byte_en[1]) lane1[index] <= wdata[15:8];
        if (byte_en[2]) lane2[index] <= wdata[23:16];
        if (byte_en[3]) lane3[index] <= wdata[31:24];
    end

    // synchronous read (block RAM): the address arrives from EX, the word is
    // ready after the rising edge, in MEM
    always_ff @(posedge clk) begin
        rdata <= {lane3[index], lane2[index], lane1[index], lane0[index]};
    end

endmodule