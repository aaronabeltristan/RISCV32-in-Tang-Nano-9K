`timescale 1ns/1ps

// =============================================================================
// Module : alu
// File   : core/rtl/datapath/alu.sv
// -----------------------------------------------------------------------------
// Arithmetic, logic, shift and compare operations of RV32I, plus the
// address for loads, stores and JALR.
//
// Ports
//   A       in  32   operand A (0, rdata1 or PC)
//   B       in  32   operand B (rdata2 or immediate)
//   alu_op  in   4   operation, from alu_decoder
//   out     out 32   result
//   zero    out  1   out == 0, used by branch_logic
//
// alu_op: 0000 ADD, 0001 SUB, 0010 AND, 0011 OR, 0100 XOR, 0101 SLT,
//         0110 SLTU, 0111 SLL, 1000 SRL, 1001 SRA
// RISC-V has no carry/overflow/negative flags; compares give 0 or 1.
// =============================================================================
module alu (
    input logic [31:0] A,
    input logic [31:0] B,
    input logic [3:0] alu_op,
    output logic [31:0] out,
    output logic zero
);

    logic [4:0] shamt;
    assign shamt = B[4:0];    // only the low 5 bits shift a 32-bit value

    always_comb begin
        case (alu_op)
            4'b0000: out = A + B;                                       // add, addi, loads, stores, jalr, lui, auipc
            4'b0001: out = A - B;                                       // sub, beq, bne
            4'b0010: out = A & B;                                       // and, andi
            4'b0011: out = A | B;                                       // or, ori
            4'b0100: out = A ^ B;                                       // xor, xori    
            4'b0101: out = ($signed(A) < $signed(B)) ? 32'd1 : 32'd0;   // slt, slti, blt, bge
            4'b0110: out = A < B;                                       // sltu, sltiu, bltu, bgeu
            4'b0111: out = A << shamt;                                  // sll, slli
            4'b1000: out = A >> shamt;                                  // srl, srli
            4'b1001: out = $signed(A) >>> shamt;                        // sra, srai
            default: out = 'x;                                          // unreachable
        endcase
    end

    assign zero = (out == 32'd0);    // used by branch_logic
    
endmodule