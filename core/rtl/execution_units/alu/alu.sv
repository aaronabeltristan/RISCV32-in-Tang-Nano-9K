`timescale 1ns/1ps

// =============================================================================
// Module : alu
// File   : core/rtl/execution_units/alu/alu.sv
// -----------------------------------------------------------------------------
// Arithmetic, logic and compare operations of RV32I, plus LUI / AUIPC
// (0 + imm, PC + imm). Runs in EX on the forwarded operands (F1 / F2
// outputs). Shifts are not done here: the shifter (shifter.sv) runs in MEM on
// operands captured in pr_ex_mem; for a shift the ALU result is 0 and unused.
//
// Ports
//   A        in  32   operand A (0, rs1 or PC; selected in ID)
//   B        in  32   operand B (rs2 or immediate; selected in ID)
//   alu_ctl  in  10   decoded control from alu_ctrl (see alu_ctrl.sv)
//   out      out 32   result
//   zero     out  1   out == 0 (unused: branches use the blu)
//   lt       out  1   A < B, unsigned when alu_ctl[8] = 1, else signed; valid for
//                     slt / sltu and for the branches (used by the blu)
//
// All groups are computed in parallel; each one is 0 unless it is selected, so
// the result is their OR (none selected, e.g. a shift: result 0). alu_ctl[3],
// [4] and [9] (sll, sr, sra) are read by rv32_core for the MEM shifter:
//   arith  A + B or A - B             one adder / subtractor
//   logic  AND / OR / XOR
//   cmp    slt / sltu                 borrow of one 32-bit subtraction
// RISC-V has no carry/overflow/negative flags; compares give 0 or 1.
// =============================================================================
module alu (
    input logic [31:0] A,
    input logic [31:0] B,
    input logic [9:0] alu_ctl,      // from alu_ctrl (decoded in ID), see alu_ctrl.sv
    output logic [31:0] out,
    output logic zero,
    output logic lt
);

    logic [31:0] arith, logic_r;

    assign arith = alu_ctl[5] ? A - B : A + B;                 // add / sub (also lui, auipc)

    always_comb begin                                          // and, or, xor
        case (alu_ctl[7:6])
            2'b00:   logic_r = 32'd0;                          // not a logic operation
            2'b01:   logic_r = A & B;
            2'b10:   logic_r = A | B;
            default: logic_r = A ^ B;
        endcase
    end

    // Less-than from the borrow of one subtraction. The borrow is A < B
    // unsigned. For a signed compare the two sign bits are exchanged: if the
    // signs differ, the negative operand then is the smaller one; if they are
    // equal, nothing changes.
    logic [31:0] cmp_a, cmp_b;
    logic [32:0] diff;
    assign cmp_a = {alu_ctl[8] ? A[31] : B[31], A[30:0]};
    assign cmp_b = {alu_ctl[8] ? B[31] : A[31], B[30:0]};
    assign diff  = {1'b0, cmp_a} - {1'b0, cmp_b};
    assign lt    = diff[32];

    assign out = (arith & {32{alu_ctl[0]}}) | logic_r | {31'd0, lt & alu_ctl[2]};

    assign zero = (out == 32'd0);

endmodule
