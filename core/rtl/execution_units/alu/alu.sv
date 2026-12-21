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
//   zero     out  1   out == 0 (unused: branches use branch_comparator)
//
// All groups are computed in parallel and alu_ctl[2:0] (one-hot) picks one
// with a case on the set bit (none set, e.g. a shift: result 0). alu_ctl[3],
// [4] and [9] (sll, sr, sra) are read by rv32_core for the MEM shifter:
//   arith  A + (B ^ {32{SUB}}) + SUB  one adder for add and sub
//   logic  AND / OR / XOR
//   cmp    slt / sltu                 33-bit subtraction (borrow + sign rule)
// RISC-V has no carry/overflow/negative flags; compares give 0 or 1.
// =============================================================================
module alu (
    input logic [31:0] A,
    input logic [31:0] B,
    input logic [9:0] alu_ctl,      // from alu_ctrl (decoded in ID), see alu_ctrl.sv
    output logic [31:0] out,
    output logic zero
);

    // Every group is computed in parallel; the one-hot select picks one.
    logic [31:0] arith, logic_r, cmp;

    // add / sub on one adder: A - B = A + ~B + 1 (also lui, auipc)
    assign arith = A + (B ^ {32{alu_ctl[5]}}) + {31'd0, alu_ctl[5]};

    always_comb begin                                          // and, or, xor
        case (alu_ctl[7:6])
            2'b00:   logic_r = A & B;
            2'b01:   logic_r = A | B;
            default: logic_r = A ^ B;
        endcase
    end

    // slt / sltu from one 33-bit subtraction: bit 32 is the borrow (A < B
    // unsigned); for signed, if the signs differ the negative one is smaller
    logic [32:0] diff;
    logic        ltu, lt;
    assign diff = {1'b0, A} - {1'b0, B};
    assign ltu  = diff[32];
    assign lt   = (A[31] != B[31]) ? A[31] : diff[32];
    assign cmp  = {31'd0, alu_ctl[8] ? ltu : lt};

    always_comb begin
        case (1'b1)
            alu_ctl[0]: out = arith;
            alu_ctl[1]: out = logic_r;
            alu_ctl[2]: out = cmp;
            default:    out = 32'd0;
        endcase
    end

    assign zero = (out == 32'd0);

endmodule
