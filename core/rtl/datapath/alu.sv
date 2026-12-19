`timescale 1ns/1ps

// =============================================================================
// Module : alu
// File   : core/rtl/datapath/alu.sv
// -----------------------------------------------------------------------------
// Arithmetic, logic, shift and compare operations of RV32I, plus LUI / AUIPC
// (0 + imm, PC + imm). Runs in EX on operands that come straight from
// pr_id_ex.
//
// Ports
//   A        in  32   operand A (0, rs1 or PC; selected in ID)
//   B        in  32   operand B (rs2 or immediate; selected in ID)
//   alu_ctl  in  10   decoded control from alu_ctrl (see alu_ctrl.sv)
//   out      out 32   result
//   zero     out  1   out == 0 (unused: branches use branch_comparator)
//
// All groups are computed in parallel and alu_ctl[4:0] (one-hot) picks one
// with an AND-OR:
//   arith  A + (B ^ {32{SUB}}) + SUB  one carry chain for add and sub
//   logic  AND / OR / XOR             one LUT per bit
//   cmp    slt / sltu                 33-bit subtraction (borrow + sign rule)
//   sll    A << B[4:0]
//   sr     one 33-bit arithmetic shifter; bit 32 = A[31] for SRA, 0 for SRL
// RISC-V has no carry/overflow/negative flags; compares give 0 or 1.
// =============================================================================
module alu (
    input logic [31:0] A,
    input logic [31:0] B,
    input logic [9:0] alu_ctl,      // from alu_ctrl (decoded in ID), see alu_ctrl.sv
    output logic [31:0] out,
    output logic zero
);

    logic [4:0] shamt;
    assign shamt = B[4:0];    // only the low 5 bits shift a 32-bit value

    // Every group is computed in parallel; the one-hot select picks one.
    logic [31:0] arith, logic_r, cmp, sll, sr;
    logic [32:0] sr33;

    // add / sub on one carry chain: A - B = A + ~B + 1 (and addresses, lui, auipc)
    assign arith = A + (B ^ {32{alu_ctl[5]}}) + {31'd0, alu_ctl[5]};

    always_comb begin                                          // and, or, xor: one LUT per bit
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

    assign sll = A << shamt;                                   // sll, slli
    // srl/srli and sra/srai with one shifter: bit 32 is the fill bit (0, or A[31] for sra)
    assign sr33 = $signed({alu_ctl[9] & A[31], A}) >>> shamt;
    assign sr   = sr33[31:0];

    // result select: one-hot AND-OR (unused alu_op: all selects 0, result 0)
    assign out = ({32{alu_ctl[0]}} & arith)
               | ({32{alu_ctl[1]}} & logic_r)
               | ({32{alu_ctl[2]}} & cmp)
               | ({32{alu_ctl[3]}} & sll)
               | ({32{alu_ctl[4]}} & sr);

    assign zero = (out == 32'd0);    // unused by the core (branches use branch_comparator)

endmodule
