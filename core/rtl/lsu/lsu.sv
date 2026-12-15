`timescale 1ns/1ps

// =============================================================================
// Module : lsu
// File   : core/rtl/lsu/lsu.sv
// -----------------------------------------------------------------------------
// Load/store unit: the single boundary between the core and data memory.
//
// Ports (core side)
//   mem_write   in   1   store instruction (gated with ~rst in the core)
//   funct3      in   3   size/sign: 000 B, 001 H, 010 W, 100 BU, 101 HU
//   addr        in  32   byte address (ALU result)
//   store_data  in  32   rs2
//   load_data   out 32   value for rd, already extended
// Ports (memory side)
//   mem_rdata   in  32   word read from memory
//   mem_addr    out 32   byte address (passed through)
//   mem_wdata   out 32   store data placed in its byte lanes
//   mem_byte_en out  4   byte-lane write enables
//
// Aligned accesses only: halfwords use addr[1], words ignore addr[1:0].
// A misaligned access silently uses the aligned location (not compliant
// with the spec, which requires support or an exception).
// =============================================================================
module lsu (
    // core side
    input  logic        mem_write,
    input  logic [2:0]  funct3,
    input  logic [31:0] addr,
    input  logic [31:0] store_data,
    output logic [31:0] load_data,

    // memory side
    input  logic [31:0] mem_rdata,
    output logic [31:0] mem_addr,
    output logic [31:0] mem_wdata,
    output logic [3:0]  mem_byte_en
);

    // The memory uses the word index (addr[9:2] for 256 words); the byte offset
    // addr[1:0] is used only here, by the two units.
    assign mem_addr = addr;

    store_unit u_store (
        .mem_write  (mem_write),
        .funct3     (funct3),
        .addr_lo    (addr[1:0]),
        .store_data (store_data),
        .wdata      (mem_wdata),
        .byte_en    (mem_byte_en)
    );

    load_unit u_load (
        .funct3    (funct3),
        .addr_lo   (addr[1:0]),
        .rdata     (mem_rdata),
        .load_data (load_data)
    );

endmodule