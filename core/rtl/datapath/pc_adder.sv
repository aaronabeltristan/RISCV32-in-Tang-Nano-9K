`timescale 1ns/1ps

// =============================================================================
// Module : pc_adder
// File   : core/rtl/datapath/pc_adder.sv
// -----------------------------------------------------------------------------
// Plain 32-bit adder.
//
// Ports
//   A    in  32   first operand
//   B    in  32   second operand
//   out  out 32   A + B (carry out discarded)
//
// Instances
//   rv32_core  u_if_pc_plus4   PC + 4      IF: next sequential PC
//   blu        u_pc_plusimm    pc + imm    EX: branch and JAL target
//   blu        u_pc_plus4      pc + 4      EX: JAL / JALR link value
//   blu        u_jalr_adder    rs1 + imm   EX: JALR target (before the mask)
//   lsu        u_addr_adder    rs1 + imm   EX: load / store address
// The two rs1 + imm adders keep the address and JALR paths off the ALU
// result path.
// =============================================================================
module pc_adder (
    input logic [31:0] A,
    input logic [31:0] B,
    output logic [31:0] out
);
    assign out = A + B;    // carry out discarded (wraps modulo 2^32)
endmodule