`timescale 1ns/1ps

// =============================================================================
// Module : uop_decoder
// File   : core/rtl/control_unit/uop_decoder.sv
// -----------------------------------------------------------------------------
// Micro-op decoder (ID): which execution unit runs the instruction and what
// that unit does. One micro-op per instruction (no cracking). The operand and
// write-back controls (reg_write, imm_src, a_sel, alu_src, result_src) come
// from controller.
//   alu_decoder  alu_kind + funct3 + funct7[5] + opcode[5] -> ALU operation code
//   alu_ctrl     ALU operation code -> alu_op (decoded ALU control)
//
// Ports
//   instruction  in  32   instruction in ID (opcode, funct3, [25], [30])
//   unit         out  5   one-hot execution unit, see U_* below; 00000 = none
//                         (FENCE, ECALL, EBREAK, invalid)
//   alu_op       out 10   decoded ALU control (see alu_ctrl.sv)
//   blu_op       out  8   one-hot branch / jump operation, see B_* below;
//                         all 0 unless unit = blu
//   lsu_op       out  4   {store, unsigned, size[1:0]}: size 00 byte, 01 half,
//                         10 word; [2:0] = funct3 of the load / store
//   mdu_op       out  3   funct3 of the M instruction (mdu operation)
//
// unit (one-hot)                    blu_op (one-hot)
//   bit 0  U_ALU  OP, OP-IMM,         bit 0 BEQ    bit 4 BLTU
//                 LUI, AUIPC          bit 1 BNE    bit 5 BGEU
//   bit 1  U_BLU  BRANCH, JAL, JALR   bit 2 BLT    bit 6 JAL
//   bit 2  U_LSU  LOAD, STORE         bit 3 BGE    bit 7 JALR
//   bit 3  U_MDU  OP with funct7[0] = 1 (M extension)
//   bit 4  reserved, always 0
//
// Notes
//   - blu_op is one-hot so the blu decides taken with no funct3 decode in EX.
//     A branch with a reserved funct3 (010, 011) sets no blu_op bit and is
//     never taken.
//   - alu_kind keeps the earlier controller encoding for every opcode. The ALU
//     result is only used for unit = alu; for the other units its value is
//     ignored (address, compare and link come from the lsu / blu).
//   - funct7 validity is not checked.
// =============================================================================
module uop_decoder (
    input  logic [31:0] instruction,
    output logic [4:0]  unit,
    output logic [9:0]  alu_op,
    output logic [7:0]  blu_op,
    output logic [3:0]  lsu_op,
    output logic [2:0]  mdu_op
);

    // ---------- opcodes ----------
    localparam logic [6:0] OP_R      = 7'b0110011,
                           OP_I_ALU  = 7'b0010011,
                           OP_LOAD   = 7'b0000011,
                           OP_STORE  = 7'b0100011,
                           OP_BRANCH = 7'b1100011,
                           OP_JAL    = 7'b1101111,
                           OP_JALR   = 7'b1100111,
                           OP_LUI    = 7'b0110111,
                           OP_AUIPC  = 7'b0010111;

    // ---------- unit bits (must match rv32_core) ----------
    localparam int U_ALU = 0, U_BLU = 1, U_LSU = 2, U_MDU = 3;   // bit 4 reserved

    // ---------- blu_op bits (must match branch_logic) ----------
    localparam int B_EQ = 0, B_NE = 1, B_LT = 2, B_GE = 3,
                   B_LTU = 4, B_GEU = 5, B_JAL = 6, B_JALR = 7;

    // ---------- alu_kind (must match alu_decoder) ----------
    localparam logic [1:0] K_ADD = 2'b00, K_BRANCH = 2'b01, K_FUNCT = 2'b10;

    logic [6:0] opcode;
    logic [2:0] funct3;
    logic [1:0] alu_kind;
    logic [3:0] alu_code;           // ALU operation code (alu_decoder -> alu_ctrl)

    assign opcode = instruction[6:0];
    assign funct3 = instruction[14:12];

    always_comb begin
        unit     = 5'b00000;
        blu_op   = 8'b0000_0000;
        alu_kind = K_ADD;

        case (opcode)
            OP_R: begin
                alu_kind = K_FUNCT;
                if (instruction[25]) unit[U_MDU] = 1'b1;   // M extension
                else                 unit[U_ALU] = 1'b1;
            end
            OP_I_ALU: begin
                unit[U_ALU] = 1'b1;
                alu_kind    = K_FUNCT;
            end
            OP_LUI, OP_AUIPC:  unit[U_ALU] = 1'b1;
            OP_LOAD, OP_STORE: unit[U_LSU] = 1'b1;
            OP_BRANCH: begin
                unit[U_BLU] = 1'b1;
                alu_kind    = K_BRANCH;
                case (funct3)
                    3'b000:  blu_op[B_EQ]  = 1'b1;
                    3'b001:  blu_op[B_NE]  = 1'b1;
                    3'b100:  blu_op[B_LT]  = 1'b1;
                    3'b101:  blu_op[B_GE]  = 1'b1;
                    3'b110:  blu_op[B_LTU] = 1'b1;
                    3'b111:  blu_op[B_GEU] = 1'b1;
                    default: ;                     // reserved: never taken
                endcase
            end
            OP_JAL: begin
                unit[U_BLU]   = 1'b1;
                blu_op[B_JAL] = 1'b1;
            end
            OP_JALR: begin
                unit[U_BLU]    = 1'b1;
                blu_op[B_JALR] = 1'b1;
            end
            default: ;                             // FENCE, ECALL, EBREAK, invalid
        endcase
    end

    // lsu: {store, unsigned, size}; only used when unit = lsu
    assign lsu_op = {(opcode == OP_STORE), funct3};

    // mdu: funct3 picks the operation; only used when unit = mdu
    assign mdu_op = funct3;

    alu_decoder u_alu_decoder (
        .alu_kind (alu_kind),
        .funct3   (funct3),
        .funct7_5 (instruction[30]),
        .op_5     (opcode[5]),
        .alu_op   (alu_code)
    );

    alu_ctrl u_alu_ctrl (
        .alu_op  (alu_code),
        .alu_ctl (alu_op)
    );

endmodule
