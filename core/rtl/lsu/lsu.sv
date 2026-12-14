`timescale 1ns/1ps

// Load/store unit: the single boundary between the core and data memory.
// Core side:   mem_write, funct3, addr (ALU result), store_data (rs2) -> load_data (to rd)
// Memory side: mem_addr, mem_wdata, mem_byte_en -> mem_rdata
// Aligned accesses only (see store_unit and load_unit).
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

    // The memory uses the word index (addr[11:2] for 1K words); the byte offset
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