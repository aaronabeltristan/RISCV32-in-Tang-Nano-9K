`timescale 1ns/1ps

// =============================================================================
// Module : branch_comparator
// File   : core/rtl/datapath/branch_comparator.sv
// -----------------------------------------------------------------------------
// Compares rs1 and rs2 for the branches, in parallel with the ALU (EX).
//
// Ports
//   a    in  32   rs1 value (ex_rdata1)
//   b    in  32   rs2 value (ex_rdata2)
//   eq   out  1   a == b             BEQ, BNE
//   lt   out  1   a <  b, signed     BLT, BGE
//   ltu  out  1   a <  b, unsigned   BLTU, BGEU
//
// One 33-bit subtraction gives both less-than flags: bit 32 is the borrow
// (a < b unsigned). Signed: if the signs differ the negative operand is
// smaller, else the unsigned order holds.
// =============================================================================
module branch_comparator (
    input  logic [31:0] a,          // rs1 value (ex_rdata1)
    input  logic [31:0] b,          // rs2 value (ex_rdata2)
    output logic        eq,         // a == b
    output logic        lt,         // a <  b, signed
    output logic        ltu         // a <  b, unsigned
);
    // One subtractor serves both less-than flags. a - b as 33-bit unsigned
    // numbers: bit 32 of the difference is the borrow, set when a < b
    // (unsigned). For signed: if the signs differ, the negative one is
    // smaller (a < b exactly when a is negative); if the signs are equal, the
    // unsigned order is also the signed order.
    logic [32:0] diff;
    assign diff = {1'b0, a} - {1'b0, b};

    assign eq  = (a == b);
    assign ltu = diff[32];
    assign lt  = (a[31] != b[31]) ? a[31] : diff[32];
endmodule
