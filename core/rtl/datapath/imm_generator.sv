`timescale 1ns/1ps

module imm_generator (
    input logic [31:0] instr,
    input logic [2:0] imm_src,
    output logic [31:0] imm_ext
);

    always_comb begin
        case (imm_src)
            3'b000: imm_ext = {{20{instr[31]}}, instr[31:20]};                                // I: loads, ALU imm, JALR
            3'b001: imm_ext = {{20{instr[31]}}, instr[31:25], instr[11:7]};                   // S: stores
            3'b010: imm_ext = {{20{instr[31]}}, instr[7], instr[30:25], instr[11:8], 1'b0};   // B: branches
            3'b011: imm_ext = {{12{instr[31]}}, instr[19:12], instr[20], instr[30:21], 1'b0}; // J: JAL
            3'b100: imm_ext = {instr[31:12],12'd0};                                           // U: AUIPC, LUI           
            default: imm_ext = 'x;                                                            // Don't Care
        endcase
    end
    
endmodule