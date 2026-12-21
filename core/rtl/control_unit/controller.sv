`timescale 1ns/1ps

// =============================================================================
// Module : controller
// File   : core/rtl/control_unit/controller.sv
// -----------------------------------------------------------------------------
// Main decoder: opcode -> control signals for the RV32I base set and the
// M extension. The exact ALU operation comes from
// alu_decoder (via alu_kind), the next-PC choice from branch_logic (via
// branch / jal / jalr).
//
// Control table ("-" = default, not used)
//   opcode  reg_wr imm  alu_src a_sel   alu_kind mem_wr result  br jal jalr
//   R       1      -    rdata2  rdata1  funct    0      ALU     0  0   0
//   R, M:   funct7 = 0000001 (funct7[0] = instruction[25] = 1)
//    M      1      -    rdata2  rdata1  funct    0      MDU     0  0   0
//   I-ALU   1      I    imm     rdata1  funct    0      ALU     0  0   0
//   LOAD    1      I    imm     rdata1  ADD      0      load    0  0   0
//   STORE   0      S    imm     rdata1  ADD      1      -       0  0   0
//   BRANCH  0      B    rdata2  rdata1  branch   0      -       1  0   0
//   JAL     1      J    -       -       -        0      PC+4    0  1   0
//   JALR    1      I    imm     rdata1  ADD      0      PC+4    0  0   1
//   LUI     1      U    imm     zero    ADD      0      ALU     0  0   0
//   AUIPC   1      U    imm     PC      ADD      0      ALU     0  0   0
//   other   0      I    rdata2  zero    ADD      0      ALU     0  0   0
//
// Notes
//   - M extension (MUL, MULH, MULHSU, MULHU, DIV, DIVU, REM, REMU): result
//     from the mdu, in MEM; the mdu picks the operation from funct3.
//   - All outputs get a default before the case: no latches, and any
//     unknown opcode (FENCE, ECALL, EBREAK, invalid) does nothing.
//   - BRANCH and JAL set imm_src for the separate PC + imm adder.
//   - funct3/funct7 validity is not checked.
// =============================================================================
module controller (
    input  logic [6:0] opcode,
    input  logic       funct7_0,    // instruction[25]: 1 = M extension (R-type)
    output logic       reg_write,   // write rd
    output logic [2:0] imm_src,     // immediate format for imm_generator
    output logic       alu_src,     // B: 0 = rdata2, 1 = imm
    output logic [1:0] a_sel,       // A: see A_* below
    output logic [1:0] alu_kind,    // to alu_decoder
    output logic       mem_write,   // store
    output logic       mem_read,    // load (read strobe)
    output logic [1:0] result_src,  // write-back source: see RES_* below
    output logic       branch,      // to branch_logic
    output logic       jal,         // to branch_logic
    output logic       jalr         // to branch_logic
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
    localparam logic [1:0] K_ADD = 2'b00, K_BRANCH = 2'b01, K_FUNCT = 2'b10;      // alu_decoder
    localparam logic [2:0] IMM_I = 3'b000, IMM_S = 3'b001, IMM_B = 3'b010,
                           IMM_J = 3'b011, IMM_U = 3'b100;                         // imm_generator
    localparam logic [1:0] RES_ALU = 2'b00, RES_LOAD = 2'b01, RES_PC4 = 2'b10,
                           RES_MDU = 2'b11;                                       // result mux

    always_comb begin
        // defaults: change nothing (no register write, no memory write, PC + 4)
        reg_write  = 1'b0;
        imm_src    = IMM_I;
        alu_src    = B_RDATA2;
        a_sel      = A_ZERO;
        alu_kind   = K_ADD;
        mem_write  = 1'b0;
        mem_read   = 1'b0;
        result_src = RES_ALU;
        branch     = 1'b0;
        jal        = 1'b0;
        jalr       = 1'b0;

        case (opcode)
            OP_R: begin                     // rd = rs1 op rs2
                reg_write = 1'b1;
                a_sel     = A_RDATA1;
                alu_src   = B_RDATA2;
                alu_kind  = K_FUNCT;
                if (funct7_0) result_src = RES_MDU;   // M extension: result from the mdu
            end
            OP_I_ALU: begin                 // rd = rs1 op imm
                reg_write = 1'b1;
                a_sel     = A_RDATA1;
                alu_src   = B_IMM;
                imm_src   = IMM_I;
                alu_kind  = K_FUNCT;
            end
            OP_LOAD: begin                  // rd = mem[rs1 + imm]
                reg_write  = 1'b1;
                mem_read   = 1'b1;
                a_sel      = A_RDATA1;
                alu_src    = B_IMM;
                imm_src    = IMM_I;
                alu_kind   = K_ADD;
                result_src = RES_LOAD;
            end
            OP_STORE: begin                 // mem[rs1 + imm] = rs2
                mem_write = 1'b1;
                a_sel     = A_RDATA1;
                alu_src   = B_IMM;
                imm_src   = IMM_S;
                alu_kind  = K_ADD;
            end
            OP_BRANCH: begin                // compare rs1, rs2; target = PC + imm
                branch    = 1'b1;
                a_sel     = A_RDATA1;
                alu_src   = B_RDATA2;
                imm_src   = IMM_B;          // for the PC + imm adder
                alu_kind  = K_BRANCH;
            end
            OP_JAL: begin                   // rd = PC + 4; PC = PC + imm
                reg_write  = 1'b1;
                jal        = 1'b1;
                imm_src    = IMM_J;         // for the PC + imm adder
                result_src = RES_PC4;
            end
            OP_JALR: begin                  // rd = PC + 4; PC = (rs1 + imm) & ~1
                reg_write  = 1'b1;
                jalr       = 1'b1;
                a_sel      = A_RDATA1;
                alu_src    = B_IMM;
                imm_src    = IMM_I;
                alu_kind   = K_ADD;
                result_src = RES_PC4;
            end
            OP_LUI: begin                   // rd = imm (upper 20 bits)
                reg_write = 1'b1;
                a_sel     = A_ZERO;         // 0 + imm
                alu_src   = B_IMM;
                imm_src   = IMM_U;
                alu_kind  = K_ADD;
            end
            OP_AUIPC: begin                 // rd = PC + imm (upper 20 bits)
                reg_write = 1'b1;
                a_sel     = A_PC;
                alu_src   = B_IMM;
                imm_src   = IMM_U;
                alu_kind  = K_ADD;
            end
            default: ;                      // FENCE, ECALL, EBREAK, invalid: do nothing
        endcase
    end

endmodule