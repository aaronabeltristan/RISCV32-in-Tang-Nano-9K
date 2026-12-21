`timescale 1ns/1ps

// =============================================================================
// Module : branch_logic
// File   : core/rtl/execution_units/blu/branch_logic.sv
// -----------------------------------------------------------------------------
// Decides whether the instruction in EX redirects the PC. The comparison
// itself is done by branch_comparator on rs1 / rs2; the operation arrives
// already decoded (one-hot blu_op from uop_decoder), so no funct3 decode is
// left in EX.
//
// Ports
//   op     in  8   one-hot blu_op: 0 BEQ, 1 BNE, 2 BLT, 3 BGE, 4 BLTU,
//                  5 BGEU, 6 JAL, 7 JALR; all 0 = no branch or jump (also a
//                  bubble)
//   eq     in  1   rs1 == rs2 (branch_comparator)
//   lt     in  1   rs1 <  rs2, signed
//   ltu    in  1   rs1 <  rs2, unsigned
//   taken  out 1   redirect: branch condition true, JAL or JALR
//
// Each op bit is ANDed with its condition and the terms are ORed (an AND-OR
// of 8 terms), so taken is a short function of the three flags.
// =============================================================================
module branch_logic (
    input  logic [7:0] op,
    input  logic       eq,
    input  logic       lt,
    input  logic       ltu,
    output logic       taken
);

    // op bits (must match uop_decoder)
    localparam int B_EQ = 0, B_NE = 1, B_LT = 2, B_GE = 3,
                   B_LTU = 4, B_GEU = 5, B_JAL = 6, B_JALR = 7;

    assign taken = (op[B_EQ]  &  eq)  | (op[B_NE]  & ~eq)  |
                   (op[B_LT]  &  lt)  | (op[B_GE]  & ~lt)  |
                   (op[B_LTU] &  ltu) | (op[B_GEU] & ~ltu) |
                    op[B_JAL] | op[B_JALR];

endmodule