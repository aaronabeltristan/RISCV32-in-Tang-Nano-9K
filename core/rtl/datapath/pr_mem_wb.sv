`timescale 1ns/1ps

// =============================================================================
// Module : pr_mem_wb
// File   : core/rtl/datapath/pr_mem_wb.sv
// -----------------------------------------------------------------------------
// Pipeline register between MEM and WB. Loaded data and all other results have
// registers of their own; the one that is not used is 0, so WB only ORs them.
// WB writes the register file from here, and the same value goes to
// operand_mux in ID.
//
// Ports
//   clk              in   1   clock
//   rst              in   1   synchronous reset, active high
//   pipeline_flush   in   1   1 = load a bubble (tied 0 for now)
//   pipeline_stall   in   1   1 = hold (the memory is not ready)
//   mem_fwd          in  32   result of everything but loads
//   mem_load_data    in  32   loaded value, extension bits still 0 (load_unit)
//   mem_load_sign    in   1   its extension bit
//   mem_is_load      in   1   the instruction is a load
//   mem_load_size    in   2   00 byte, 01 halfword, 10 word
//   wb_other         out 32   result, 0 for a load
//   wb_load          out 32   loaded value, 0 for any other instruction
//   wb_fill_1        out  1   extension of bits 15:8 (byte)
//   wb_fill_2        out  1   extension of bits 31:16 (byte, halfword)
//   mem_rd, mem_reg_write, mem_fwd_ok   in   destination register, its write, and
//                             "writes a register other than x0"; each has a wb_<x>
//
// Rising edge: rst or flush -> bubble: everything 0 (no register write, nothing
// forwarded); else if not stall -> load.
// =============================================================================
module pr_mem_wb (
    input  logic        clk,
    input  logic        rst,
    input  logic        pipeline_flush,
    input  logic        pipeline_stall,

    // data
    input  logic [31:0] mem_fwd,          // result of everything but loads (0 for a load)
    input  logic [31:0] mem_load_data,    // loaded value without its extension
    input  logic        mem_load_sign,    // extension bit
    input  logic        mem_is_load,
    input  logic [1:0]  mem_load_size,    // 00 byte, 01 half, 10 word
    input  logic [4:0]  mem_rd,
    output logic [31:0] wb_other,
    output logic [31:0] wb_load,
    output logic        wb_fill_1,        // extension of bits 15:8 (byte)
    output logic        wb_fill_2,        // extension of bits 31:16 (byte, half)
    output logic [4:0]  wb_rd,

    // controls
    input  logic        mem_reg_write,
    input  logic        mem_fwd_ok,       // writes a register other than x0
    output logic        wb_reg_write,
    output logic        wb_fwd_ok
);
    always_ff @(posedge clk) begin
        if (rst || pipeline_flush) begin
            wb_other     <= 32'd0;
            wb_load      <= 32'd0;
            wb_fill_1    <= 1'b0;
            wb_fill_2    <= 1'b0;
            wb_rd        <= 5'd0;
            wb_reg_write <= 1'b0;
            wb_fwd_ok    <= 1'b0;
        end else if (!pipeline_stall) begin
            wb_other     <= mem_fwd;
            wb_load      <= mem_load_data & {32{mem_is_load}};
            wb_fill_1    <= mem_load_sign & mem_is_load & (mem_load_size == 2'b00);
            wb_fill_2    <= mem_load_sign & mem_is_load & ~mem_load_size[1];
            wb_rd        <= mem_rd;
            wb_reg_write <= mem_reg_write;
            wb_fwd_ok    <= mem_fwd_ok;
        end
    end
endmodule
