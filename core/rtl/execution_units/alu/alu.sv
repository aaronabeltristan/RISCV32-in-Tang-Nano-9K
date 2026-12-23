`timescale 1ns/1ps

// =============================================================================
// Module : alu
// File   : core/rtl/execution_units/alu/alu.sv
// -----------------------------------------------------------------------------
// Arithmetic, logic and compare operations of RV32I, plus LUI / AUIPC
// (0 + imm, PC + imm). Runs in EX on the operands in pr_id_ex.
// Shifts are not done here (see shifter.sv); for a shift the result is 0.
//
// Ports
//   A        in  32   operand A (0, rs1 or PC; selected in ID)
//   B        in  32   operand B (rs2 or immediate; selected in ID)
//   alu_ctl  in  10   decoded control from alu_ctrl (see alu_ctrl.sv)
//   out      out 32   result
//   zero     out  1   out == 0 (unused: branches use the blu)
//   borrow, lt_same, lt_sign  out 1 each   the parts of lt
//   sum, logic_out  out 32   add / subtract and and / or / xor groups (forwarding)
//   lt       out  1   A < B, unsigned when alu_ctl[8] = 1, else signed; valid for
//                     slt / sltu and for the branches (used by the blu)
//
// All groups are computed in parallel; each one is 0 unless it is selected, so
// the result is their OR (none selected, e.g. a shift: result 0). alu_ctl[3],
// [4] and [9] (sll, sr, sra) are read by rv32_core for the shifter:
//   arith  A + B or A - B             one adder / subtractor
//   logic  AND / OR / XOR
//   cmp    slt / sltu                 borrow of the same subtraction
// RISC-V has no carry/overflow/negative flags; compares give 0 or 1.
// =============================================================================
module alu (
    input logic [31:0] A,
    input logic [31:0] B,
    input logic [9:0] alu_ctl,      // from alu_ctrl (decoded in ID), see alu_ctrl.sv
    output logic [31:0] out,
    output logic zero,
    output logic lt,
    output logic borrow,            // less-than in three parts, see below
    output logic lt_same,
    output logic lt_sign,
    output logic [31:0] sum,        // A + B or A - B, not gated
    output logic [31:0] logic_out   // and / or / xor, 0 when not selected
);

    logic [31:0] arith, logic_r;
    logic [32:0] sum33;             // [32] = borrow of a subtraction

    assign sum33 = alu_ctl[5] ? {1'b0, A} - {1'b0, B}          // sub, and the compares
                              : {1'b0, A} + {1'b0, B};         // add (also lui, auipc)
    assign arith = sum33[31:0];

    always_comb begin                                          // and, or, xor
        case (alu_ctl[7:6])
            2'b00:   logic_r = 32'd0;                          // not a logic operation
            2'b01:   logic_r = A & B;
            2'b10:   logic_r = A | B;
            default: logic_r = A ^ B;
        endcase
    end

    // Less-than from the subtraction (alu_ctl[5] = 1 for every compare).
    // Unsigned: the borrow. Signed: if the signs differ, the negative operand
    // is the smaller one, otherwise the borrow is right too.
    // lt = (borrow & lt_same) | lt_sign, never both terms. The borrow is the last
    // bit to arrive; rv32_core and the blu take the three parts and finish the
    // slt bit and the branch decision with the borrow in a single step.
    assign borrow  = sum33[32];
    assign lt_same = alu_ctl[8] | (A[31] == B[31]);            // the borrow decides
    assign lt_sign = ~alu_ctl[8] & A[31] & ~B[31];             // the signs decide, a is negative
    assign lt      = (borrow & lt_same) | lt_sign;

    assign out = (arith & {32{alu_ctl[0]}}) | logic_r | {31'd0, lt & alu_ctl[2]};

    assign zero = (out == 32'd0);

    // for forwarding: the two groups a following instruction can use at once
    assign sum       = arith;
    assign logic_out = logic_r;

endmodule
