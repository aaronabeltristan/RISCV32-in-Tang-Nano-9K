`timescale 1ns/1ps

// =============================================================================
// Module : main_memory
// File   : memory/rtl/main_memory.sv
// -----------------------------------------------------------------------------
// One memory for instructions and data, 32 bits wide: four dpbram, one per byte.
// Port A is the instruction port of rv32_core, port B its data port.
//
// Parameters
//   WORDS          number of 32-bit words, a power of two (2048 = 8 KB)
//   INIT0 .. INIT3 hex files of byte 0 (bits 7:0) .. byte 3 (bits 31:24)
//
// Ports
//   clk            in   1   clock
//   instr_en       in   1   1 = fetch, 0 = instr_rdata holds
//   instr_addr     in  32   byte address
//   instr_rdata    out 32   instruction, one cycle after the address
//   data_byte_en   in   4   write enable of each byte, 0000 = read
//   data_addr      in  32   byte address
//   data_wdata     in  32   store data, already in its byte lanes
//   data_rdata     out 32   word, one cycle after the address
//
// Address bits [1:0] are not used: the core places and selects the bytes itself.
// Bits above the size are not used either, so the memory repeats. An address
// check belongs outside this module.
// =============================================================================
module main_memory #(
    parameter int WORDS = 2048,
    parameter     INIT0 = "",
    parameter     INIT1 = "",
    parameter     INIT2 = "",
    parameter     INIT3 = ""
) (
    input  logic        clk,

    // instruction port
    input  logic        instr_en,
    input  logic [31:0] instr_addr,
    output logic [31:0] instr_rdata,

    // data port
    input  logic [3:0]  data_byte_en,
    input  logic [31:0] data_addr,
    input  logic [31:0] data_wdata,
    output logic [31:0] data_rdata
);
    localparam int AW = $clog2(WORDS);

    logic [AW-1:0] a_word, b_word;
    assign a_word = instr_addr[AW+1:2];
    assign b_word = data_addr[AW+1:2];

    dpbram #(.WIDTH(8), .DEPTH(WORDS), .INIT_FILE(INIT0)) u_byte0 (
        .clk     (clk),
        .a_en    (instr_en),
        .a_addr  (a_word),
        .a_rdata (instr_rdata[7:0]),
        .b_we    (data_byte_en[0]),
        .b_addr  (b_word),
        .b_wdata (data_wdata[7:0]),
        .b_rdata (data_rdata[7:0])
    );

    dpbram #(.WIDTH(8), .DEPTH(WORDS), .INIT_FILE(INIT1)) u_byte1 (
        .clk     (clk),
        .a_en    (instr_en),
        .a_addr  (a_word),
        .a_rdata (instr_rdata[15:8]),
        .b_we    (data_byte_en[1]),
        .b_addr  (b_word),
        .b_wdata (data_wdata[15:8]),
        .b_rdata (data_rdata[15:8])
    );

    dpbram #(.WIDTH(8), .DEPTH(WORDS), .INIT_FILE(INIT2)) u_byte2 (
        .clk     (clk),
        .a_en    (instr_en),
        .a_addr  (a_word),
        .a_rdata (instr_rdata[23:16]),
        .b_we    (data_byte_en[2]),
        .b_addr  (b_word),
        .b_wdata (data_wdata[23:16]),
        .b_rdata (data_rdata[23:16])
    );

    dpbram #(.WIDTH(8), .DEPTH(WORDS), .INIT_FILE(INIT3)) u_byte3 (
        .clk     (clk),
        .a_en    (instr_en),
        .a_addr  (a_word),
        .a_rdata (instr_rdata[31:24]),
        .b_we    (data_byte_en[3]),
        .b_addr  (b_word),
        .b_wdata (data_wdata[31:24]),
        .b_rdata (data_rdata[31:24])
    );
endmodule
