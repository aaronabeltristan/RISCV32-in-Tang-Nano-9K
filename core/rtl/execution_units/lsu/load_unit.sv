`timescale 1ns/1ps

// =============================================================================
// Module : load_unit
// File   : core/rtl/execution_units/lsu/load_unit.sv
// -----------------------------------------------------------------------------
// Picks the byte or halfword a load asked for from the memory word. The bits
// above it are 0; the extension bit goes out separately and is added in WB,
// after pr_mem_wb.
//
// Ports
//   funct3     in   3   000 LB, 001 LH, 010 LW, 100 LBU, 101 LHU
//   addr_lo    in   2   addr[1:0], byte offset
//   rdata      in  32   word from memory
//   load_data  out 32   value for rd without its extension bits
//   sign       out  1   extension bit, 0 for LBU and LHU
//
// LB/LH sign-extend (0xFD -> 0xFFFFFFFD), LBU/LHU zero-extend
// (0xFD -> 0x000000FD). Halfwords use addr_lo[1] only (aligned).
// Used in MEM on the word that arrives one cycle after the request.
// Computed every cycle; it reaches rd only for a load.
// =============================================================================
module load_unit (
    input  logic [2:0]  funct3,
    input  logic [1:0]  addr_lo,
    input  logic [31:0] rdata,

    output logic [31:0] load_data,
    output logic        sign
);
    // funct3: [1:0] size (00 byte, 01 half, 10 word), [2] = 1 unsigned
    logic       word, half;
    logic [1:0] lo_sel;             // byte lane that goes to [7:0]
    logic [1:0] sign_sel;           // byte lane that holds the sign bit
    logic [7:0] lo, b1;             // bits [7:0] and [15:8]

    assign word     = funct3[1];
    assign half     = funct3[0];
    assign lo_sel   = word ? 2'b00 : half ? {addr_lo[1], 1'b0} : addr_lo;
    assign sign_sel = half ? {addr_lo[1], 1'b1} : addr_lo;

    assign sign = ~funct3[2] & (sign_sel[1] ? (sign_sel[0] ? rdata[31] : rdata[23])
                                            : (sign_sel[0] ? rdata[15] : rdata[7]));
    assign lo   = lo_sel[1] ? (lo_sel[0] ? rdata[31:24] : rdata[23:16])
                            : (lo_sel[0] ? rdata[15:8]  : rdata[7:0]);
    assign b1   = (half & addr_lo[1]) ? rdata[31:24] : rdata[15:8];

    always_comb begin
        load_data = {rdata[31:16] & {16{word}}, b1 & {8{word | half}}, lo};
        // synthesis translate_off
        if (funct3 == 3'b011 || funct3[2:1] == 2'b11) load_data = 'x;   // not a load: shows as X in simulation
        // synthesis translate_on
    end
endmodule
