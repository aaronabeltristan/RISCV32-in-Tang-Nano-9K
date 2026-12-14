`timescale 1ns/1ps

module alu (
    input logic [31:0] A,
    input logic [31:0] B,
    input logic [3:0] alu_op,
    output logic [31:0] out,
    output logic zero
);

    logic [4:0] shamt;
    assign shamt = B[4:0];

    always_comb begin
        case (alu_op)
            4'b0000: out = A + B;                                       // add, addi, lw, sw, auipc
            4'b0001: out = A - B;                                       // sub, beq, bne
            4'b0010: out = A & B;                                       // and, andi
            4'b0011: out = A | B;                                       // or, ori
            4'b0100: out = A ^ B;                                       // xor, xori    
            4'b0101: out = ($signed(A) < $signed(B)) ? 32'd1 : 32'd0;   // slt, slti, blt, bgt
            4'b0110: out = A < B;                                       // sltu, sltiu, bltu, bgtu
            4'b0111: out = A << shamt;                                  // sll, slli
            4'b1000: out = A >> shamt;                                  // srl, srli
            4'b1001: out = $signed(A) >>> shamt;                        // sra, srai
            default: out = 'x;                                          // unreachable
        endcase
    end

    assign zero = (out == 32'd0);
    
endmodule