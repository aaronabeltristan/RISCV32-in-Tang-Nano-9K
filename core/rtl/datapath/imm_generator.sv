`timescale 1ns/1ps

// =============================================================================
// Module : imm_generator
// File   : core/rtl/datapath/imm_generator.sv
// -----------------------------------------------------------------------------
// Reassembles the immediate bits scattered in the instruction and
// sign-extends them to 32 bits. The sign bit is always instr[31].
//
// Ports
//   instr    in  32   instruction
//   imm_src  in   3   format, from early_decode through pr_if_id
//   imm_ext  out 32   32-bit immediate
//
// Formats
//   000 I  imm[11:0]              -2048 .. 2047      ALU imm, loads, JALR
//   001 S  imm[11:0]              -2048 .. 2047      stores
//   010 B  imm[12:1], bit 0 = 0   -4096 .. 4094      branches
//   011 J  imm[20:1], bit 0 = 0   +/- 1 MiB          JAL
//   100 U  imm[31:12], low 12 = 0 upper 20 bits      LUI, AUIPC
// =============================================================================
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