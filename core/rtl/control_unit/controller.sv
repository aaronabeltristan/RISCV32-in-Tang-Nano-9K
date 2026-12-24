`timescale 1ns/1ps

// =============================================================================
// Module : controller
// File   : core/rtl/control_unit/controller.sv
// -----------------------------------------------------------------------------
// Main decoder: opcode -> operand and write-back controls for the RV32I base
// set and the M extension. Which execution unit runs the instruction and the
// operation of each unit come from uop_decoder.
//
// Control table ("-" = default, not used)
//   opcode  reg_wr imm  alu_src a_src   result
//   R       1      -    rdata2  rdata1  ALU
//   R, M:   funct7 = 0000001 (funct7[0] = instruction[25] = 1)
//    M      1      -    rdata2  rdata1  MDU
//   I-ALU   1      I    imm     rdata1  ALU
//   LOAD    1      I    imm     rdata1  load
//   STORE   0      S    rdata2  rdata1  -
//   BRANCH  0      B    rdata2  rdata1  -
//   JAL     1      J    -       -       PC+4
//   JALR    1      I    imm     rdata1  PC+4
//   LUI     1      U    imm     zero    ALU
//   AUIPC   1      U    imm     PC      ALU
//   other   0      I    rdata2  zero    ALU
//
// Notes
//   - M extension (MUL, MULH, MULHSU, MULHU, DIV, DIVU, REM, REMU): result
//     from the mdu (pr_ex_mem mdu_res).
//   - All outputs get a default before the case: no latches, and any
//     unknown opcode (FENCE, ECALL, EBREAK, invalid) does nothing.
//   - BRANCH and JAL set imm_src for the blu's PC + imm adder.
//   - a_src / alu_src name the operand kinds. rv32_core takes them, and imm_src,
//     from early_decode, which decodes the same opcodes one stage earlier; both must
//     agree. A store has rs2 in b (store data); the lsu / blu adders take imm
//     from its own field.
//   - funct3/funct7 validity is not checked.
// =============================================================================
module controller (
    input  logic [6:0] opcode,
    input  logic       funct7_0,    // instruction[25]: 1 = M extension (R-type)
    output logic       reg_write,   // write rd
    output logic [2:0] imm_src,     // immediate format for imm_generator
    output logic       alu_src,     // B: 0 = rdata2, 1 = imm
    output logic [1:0] a_src,       // A: see A_* below
    output logic [1:0] result_src   // write-back source: see RES_* below
);

    // ---------- opcodes ----------
    localparam logic [6:0] OP_R      = 7'b0110011,   // ADD, SUB, ...
                           OP_I_ALU  = 7'b0010011,   // ADDI, ...
                           OP_LOAD   = 7'b0000011,   // LB, LH, LW, LBU, LHU
                           OP_STORE  = 7'b0100011,   // SB, SH, SW
                           OP_BRANCH = 7'b1100011,   // BEQ, BNE, BLT, BGE, BLTU, BGEU
                           OP_JAL    = 7'b1101111,
                           OP_JALR   = 7'b1100111,
                           OP_LUI    = 7'b0110111,
                           OP_AUIPC  = 7'b0010111;

    // ---------- encodings ----------
    localparam logic [1:0] A_ZERO = 2'b00, A_RDATA1 = 2'b01, A_PC = 2'b10;        // A mux
    localparam logic       B_RDATA2 = 1'b0, B_IMM = 1'b1;                          // B mux
    localparam logic [2:0] IMM_I = 3'b000, IMM_S = 3'b001, IMM_B = 3'b010,
                           IMM_J = 3'b011, IMM_U = 3'b100;                         // imm_generator
    localparam logic [1:0] RES_ALU = 2'b00, RES_LOAD = 2'b01, RES_PC4 = 2'b10,
                           RES_MDU = 2'b11;                                       // result mux

    always_comb begin
        // defaults: change nothing (no register write)
        reg_write  = 1'b0;
        imm_src    = IMM_I;
        alu_src    = B_RDATA2;
        a_src      = A_ZERO;
        result_src = RES_ALU;

        case (opcode)
            OP_R: begin                     // rd = rs1 op rs2
                reg_write = 1'b1;
                a_src     = A_RDATA1;
                alu_src   = B_RDATA2;
                if (funct7_0) result_src = RES_MDU;   // M extension: result from the mdu
            end
            OP_I_ALU: begin                 // rd = rs1 op imm
                reg_write = 1'b1;
                a_src     = A_RDATA1;
                alu_src   = B_IMM;
                imm_src   = IMM_I;
            end
            OP_LOAD: begin                  // rd = mem[rs1 + imm]
                reg_write  = 1'b1;
                a_src      = A_RDATA1;
                alu_src    = B_IMM;
                imm_src    = IMM_I;
                result_src = RES_LOAD;
            end
            OP_STORE: begin                 // mem[rs1 + imm] = rs2
                a_src     = A_RDATA1;
                alu_src   = B_RDATA2;      // b carries rs2 (store data); the lsu adder adds imm
                imm_src   = IMM_S;
            end
            OP_BRANCH: begin                // compare rs1, rs2; target = PC + imm
                a_src     = A_RDATA1;
                alu_src   = B_RDATA2;
                imm_src   = IMM_B;          // for the PC + imm adder
            end
            OP_JAL: begin                   // rd = PC + 4; PC = PC + imm
                reg_write  = 1'b1;
                imm_src    = IMM_J;         // for the PC + imm adder
                result_src = RES_PC4;
            end
            OP_JALR: begin                  // rd = PC + 4; PC = (rs1 + imm) & ~1
                reg_write  = 1'b1;
                a_src      = A_RDATA1;
                alu_src    = B_IMM;
                imm_src    = IMM_I;
                result_src = RES_PC4;
            end
            OP_LUI: begin                   // rd = imm (upper 20 bits)
                reg_write = 1'b1;
                a_src     = A_ZERO;         // 0 + imm
                alu_src   = B_IMM;
                imm_src   = IMM_U;
            end
            OP_AUIPC: begin                 // rd = PC + imm (upper 20 bits)
                reg_write = 1'b1;
                a_src     = A_PC;
                alu_src   = B_IMM;
                imm_src   = IMM_U;
            end
            default: ;                      // FENCE, ECALL, EBREAK, invalid: do nothing
        endcase
    end

endmodule
