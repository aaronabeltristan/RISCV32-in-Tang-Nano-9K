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
//   borrow, lt_same, lt_sign  in 1 each   less-than of rs1 and rs2 in three
//                  parts (ALU): lt = (borrow & lt_same) | lt_sign
//   taken  out 1   redirect: branch condition true, JAL or JALR
//
// op[2] picks the kind of compare, op[1] equality against jump / none, and
// op[0] inverts the condition.
// =============================================================================
module branch_logic (
    input  logic [2:0] op,
    input  logic       ne_lo,
    input  logic       ne_hi,
    input  logic       borrow,
    input  logic       lt_same,
    input  logic       lt_sign,
    output logic       taken
);
    // The borrow arrives last and passes only the final step.
    //   use_borrow   BLT / BGE and the borrow decides
    //   other        the decision for borrow = 0:
    //                BEQ, BNE from the equality flags, everything else fixed
    logic use_borrow /* synthesis syn_keep=1 */;
    logic other      /* synthesis syn_keep=1 */;
    logic is_eq, fixed;

    assign use_borrow = op[2] & lt_same;
    assign is_eq      = ~op[2] & op[1];                                // BEQ, BNE
    assign fixed      = op[0] ^ (op[2] & lt_sign);                     // BLT: sign, BGE: inverted; jump 1, none 0
    assign other      = is_eq ? ((ne_lo | ne_hi) ~^ fixed) : fixed;    // fixed = op[0] for BEQ, BNE

    assign taken = (borrow & use_borrow) ^ other;

endmodule
