`timescale 1ns/1ps

// =============================================================================
// Module : branch_comparator
// File   : core/rtl/execution_units/blu/branch_comparator.sv
// -----------------------------------------------------------------------------
// Compares rs1 and rs2 for BEQ and BNE, in parallel with the ALU (EX). The
// less-than flag of the other branches comes from the ALU, which subtracts the
// same operands.
//
// Ports
//   a      in  32   rs1 value (forwarded, F1)
//   b      in  32   rs2 value (forwarded, F2)
//   ne_lo  out  1   a[15:0]  != b[15:0]
//   ne_hi  out  1   a[31:16] != b[31:16]
//
// The two halves are compared separately and joined in branch_logic, so
// neither result waits for a compare across all 32 bits.
// =============================================================================
module branch_comparator (
    input  logic [31:0] a,          // rs1 value
    input  logic [31:0] b,          // rs2 value
    output logic        ne_lo,      // lower halves differ
    output logic        ne_hi       // upper halves differ
);
    assign ne_lo = (a[15:0]  != b[15:0]);
    assign ne_hi = (a[31:16] != b[31:16]);
endmodule
