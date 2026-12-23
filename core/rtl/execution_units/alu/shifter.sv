`timescale 1ns/1ps

// =============================================================================
// Module : shifter_ex, shifter_mem
// File   : core/rtl/execution_units/alu/shifter.sv
// -----------------------------------------------------------------------------
// SLL / SRL / SRA (and SLLI / SRLI / SRAI) in two halves, with one right
// shifter for all of them. A left shift is a right shift of the bit-reversed
// value, reversed back at the end.
//   shifter_ex   reverse for sll, shift by shamt[4:3] * 8, then by
//                shamt[2:1] * 2; fill = sign bit for sra, else 0
//   shifter_mem  shift by shamt[0], reverse back for sll
// The values between the halves are registered in pr_ex_mem, where they are 0
// for every other instruction, so shifter_mem gives 0 when there is no shift.
//
// Ports
//   a       in  32   value to shift (rs1)
//   shamt   in   5   shift amount (rs2 or immediate, bits [4:0])
//   op_sll  in   1   1 = shift left
//   op_sra  in   1   1 = arithmetic right shift; used when op_sll = 0
//   part    out 32   value after the first half
//   fill    out  1   bit shifted in from the left
//   y       out 32   result
// =============================================================================
module shifter_ex (
    input  logic [31:0] a,
    input  logic [4:0]  shamt,
    input  logic        op_sll,
    input  logic        op_sra,
    output logic [31:0] part,
    output logic        fill
);
    logic [31:0] x, s1;
    logic [31:0] a_rev;

    genvar i;
    generate
        for (i = 0; i < 32; i = i + 1) begin : g_rev
            assign a_rev[i] = a[31 - i];
        end
    endgenerate

    assign x    = op_sll ? a_rev : a;
    assign fill = op_sra & a[31] & ~op_sll;

    assign s1   = shamt[4] ? (shamt[3] ? {{24{fill}}, x[31:24]} : {{16{fill}}, x[31:16]})
                           : (shamt[3] ? {{8{fill}},  x[31:8]}  : x);
    assign part = shamt[2] ? (shamt[1] ? {{6{fill}}, s1[31:6]} : {{4{fill}}, s1[31:4]})
                           : (shamt[1] ? {{2{fill}}, s1[31:2]} : s1);
endmodule

module shifter_mem (
    input  logic [31:0] part,
    input  logic        fill,
    input  logic        shamt0,
    input  logic        op_sll,
    output logic [31:0] y
);
    logic [31:0] s2, s2_rev;

    assign s2 = shamt0 ? {fill, part[31:1]} : part;

    genvar i;
    generate
        for (i = 0; i < 32; i = i + 1) begin : g_rev
            assign s2_rev[i] = s2[31 - i];
        end
    endgenerate

    assign y = op_sll ? s2_rev : s2;
endmodule

// both halves together, without the registers (unit test)
module shifter (
    input  logic [31:0] a,
    input  logic [4:0]  shamt,
    input  logic        op_sll,
    input  logic        op_sra,
    output logic [31:0] y
);
    logic [31:0] part;
    logic        fill;
    shifter_ex  u_ex  (.a(a), .shamt(shamt), .op_sll(op_sll), .op_sra(op_sra), .part(part), .fill(fill));
    shifter_mem u_mem (.part(part), .fill(fill), .shamt0(shamt[0]), .op_sll(op_sll), .y(y));
endmodule
