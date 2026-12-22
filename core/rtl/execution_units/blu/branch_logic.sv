`timescale 1ns/1ps

// =============================================================================
// Module : branch_logic
// File   : core/rtl/execution_units/blu/branch_logic.sv
// -----------------------------------------------------------------------------
// Decides whether the instruction in EX redirects the PC. The compares are done
// by branch_comparator (equality) and the ALU (less-than); the operation
// arrives already encoded (blu_op from uop_decoder), so no funct3 decode is
// left in EX.
//
// Ports
//   op     in  3   blu_op[2:0]: 000 none (also a bubble), 001 jump (JAL, JALR),
//                  010 BEQ, 011 BNE, 100 BLT / BLTU, 101 BGE / BGEU
//   ne_lo  in  1   lower halves of rs1 and rs2 differ (branch_comparator)
//   ne_hi  in  1   upper halves of rs1 and rs2 differ
//   lt     in  1   rs1 < rs2, signed or unsigned as the branch needs (ALU)
//   taken  out 1   redirect: branch condition true, JAL or JALR
//
// op[2] picks the kind of compare, op[1] equality against jump / none, and
// op[0] inverts the condition.
// =============================================================================
module branch_logic (
    input  logic [2:0] op,
    input  logic       ne_lo,
    input  logic       ne_hi,
    input  logic       lt,
    output logic       taken
);

    logic taken_lt, taken_eq;

    assign taken_lt = lt ^ op[0];                                      // BLT(U), BGE(U)
    assign taken_eq = op[1] ? ((ne_lo | ne_hi) ~^ op[0]) : op[0];      // BEQ, BNE, jump, none

    assign taken = op[2] ? taken_lt : taken_eq;

endmodule
