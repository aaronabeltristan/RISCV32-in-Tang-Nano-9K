`timescale 1ns/1ps

// =============================================================================
// Module : pc_adder
// File   : core/rtl/datapath/pc_adder.sv
// -----------------------------------------------------------------------------
// Plain 32-bit adder (on the carry chain).
//
// Ports
//   A    in  32   first operand
//   B    in  32   second operand
//   out  out 32   A + B (carry out discarded)
//
// Instances in rv32i_core
//   u_if_pc_plus4     PC + 4        IF: next sequential PC
//   u_ex_pc_plusimm   ex_pc + imm   EX: branch and JAL target
//   u_ex_pc_plus4     ex_pc + 4     EX: JAL / JALR link value
//   u_ex_addr_adder   rs1 + imm     EX: load / store address and JALR target,
//                                   kept off the ALU result path
// =============================================================================
module pc_adder (
    input logic [31:0] A,
    input logic [31:0] B,
    output logic [31:0] out
);
    assign out = A + B;    // carry out discarded (wraps modulo 2^32)
endmodule