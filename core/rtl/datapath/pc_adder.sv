`timescale 1ns/1ps

// =============================================================================
// Module : pc_adder
// File   : core/rtl/datapath/pc_adder.sv
// -----------------------------------------------------------------------------
// Plain 32-bit adder for next-PC values.
//
// Ports
//   A    in  32   first operand
//   B    in  32   second operand
//   out  out 32   A + B
//
// Instances in rv32i_core
//   u_pc_plus4    pc_current + 4    next sequential PC, JAL/JALR return address
//   u_pc_plusimm  pc_current + imm  branch and JAL target (the ALU is busy
//                                   comparing during a branch)
// =============================================================================
module pc_adder (
    input logic [31:0] A,
    input logic [31:0] B,
    output logic [31:0] out
);
    assign out = A + B;    // carry out discarded (wraps modulo 2^32)
endmodule