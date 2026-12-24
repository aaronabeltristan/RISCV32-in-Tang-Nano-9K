`timescale 1ns/1ps

// =============================================================================
// Module : alu_decoder
// File   : core/rtl/control_unit/alu_decoder.sv
// -----------------------------------------------------------------------------
// Turns the controller's alu_kind plus the instruction's funct3,
// funct7[5] (instr[30]) and opcode[5] into the 4-bit ALU operation.
//
// Ports
//   alu_kind  in  2   00 ADD, 01 branch compare, 10 decode funct3
//   funct3    in  3   instr[14:12]
//   funct7_5  in  1   instr[30]
//   op_5      in  1   instr[5]: 1 = R-type, 0 = I-type
//   alu_op    out 4   to alu_ctrl
//
// Branch compare (alu_kind = 01), by funct3[2:1]
//   00 BEQ/BNE   -> SUB  (zero = equal)
//   10 BLT/BGE   -> SLT
//   11 BLTU/BGEU -> SLTU
// The ALU result of a branch is not used, but its less-than flag is: BLT / BGE
// must select the signed compare and BLTU / BGEU the unsigned one.
//
// SUB vs ADD needs op_5: ADDI has no funct7, bit 30 belongs to its
// immediate (addi x1, x0, -1 has bit 30 = 1). SRA vs SRL uses bit 30
// alone, because shift-immediates do carry funct7 in bits [31:25].
// =============================================================================
module alu_decoder (
    input  logic [1:0] alu_kind,
    input  logic [2:0] funct3,      // instr[14:12]
    input  logic       funct7_5,    // instr[30]
    input  logic       op_5,        // instr[5]: 1 = R-type, 0 = I-type
    output logic [3:0] alu_op
);

    // alu_kind (must match controller)
    localparam logic [1:0] K_ADD    = 2'b00,    // address calculation
                           K_BRANCH = 2'b01,    // branch compare
                           K_FUNCT  = 2'b10;    // R/I-type ALU

    // ALU operations (must match alu_ctrl)
    localparam logic [3:0] ALU_ADD  = 4'b0000, ALU_SUB  = 4'b0001,
                           ALU_AND  = 4'b0010, ALU_OR   = 4'b0011,
                           ALU_XOR  = 4'b0100, ALU_SLT  = 4'b0101,
                           ALU_SLTU = 4'b0110, ALU_SLL  = 4'b0111,
                           ALU_SRL  = 4'b1000, ALU_SRA  = 4'b1001;

    always_comb begin
        alu_op = ALU_ADD;                                   // default

        case (alu_kind)
            K_ADD: alu_op = ALU_ADD;                        // loads, stores, JALR, LUI, AUIPC

            K_BRANCH: begin                                 // branches
                case (funct3[2:1])
                    2'b00:   alu_op = ALU_SUB;              // BEQ, BNE   -> zero means equal
                    2'b10:   alu_op = ALU_SLT;              // BLT, BGE   -> signed compare
                    2'b11:   alu_op = ALU_SLTU;             // BLTU, BGEU -> unsigned compare
                    default: alu_op = ALU_SUB;              // 01x: not a branch
                endcase
            end

            K_FUNCT: begin                                  // R-type and I-type ALU
                case (funct3)
                    3'b000:  alu_op = (op_5 & funct7_5) ? ALU_SUB : ALU_ADD;  // SUB only for R-type
                    3'b001:  alu_op = ALU_SLL;              // SLL, SLLI
                    3'b010:  alu_op = ALU_SLT;              // SLT, SLTI
                    3'b011:  alu_op = ALU_SLTU;             // SLTU, SLTIU
                    3'b100:  alu_op = ALU_XOR;              // XOR, XORI
                    3'b101:  alu_op = funct7_5 ? ALU_SRA : ALU_SRL;            // SRA(I) vs SRL(I)
                    3'b110:  alu_op = ALU_OR;               // OR, ORI
                    3'b111:  alu_op = ALU_AND;              // AND, ANDI
                endcase
            end

            default: alu_op = ALU_ADD;                      // 2'b11: unused
        endcase
    end

endmodule