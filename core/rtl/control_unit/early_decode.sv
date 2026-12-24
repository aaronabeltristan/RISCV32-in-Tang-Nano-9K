`timescale 1ns/1ps

// =============================================================================
// Module : early_decode
// File   : core/rtl/control_unit/early_decode.sv
// -----------------------------------------------------------------------------
// Early decode (IF): what the instruction needs at the start of ID. pr_if_id
// registers the results. The main decode is in control_unit (ID).
//
// Ports
//   instruction  in  32   fetched instruction (IF)
//   a_reg        out  1   operand a is rs1
//   b_reg        out  1   operand b is rs2 (0: immediate)
//   a_pc         out  1   operand a is the PC (AUIPC)
//   late         out  1   the result cannot be used by the next instruction
//                         without a stall: all but add, sub, logic, LUI, AUIPC
//   imm_src      out  3   immediate format: 000 I, 001 S, 010 B, 011 J, 100 U
//                         (must match controller and imm_generator)
//
// Operand a is a register for every opcode but AUIPC and LUI, operand b for R-type,
// store and branch. The outputs follow the opcode only (late: also funct3 and
// bit 25). a_reg is also 1 for JAL, FENCE and SYSTEM, which do not read rs1: such an
// instruction can wait for a register it does not use, but its result is not
// affected.
// Purely combinational: no clock, no reset, no state.
// =============================================================================
module early_decode (
    input  logic [31:0] instruction,
    output logic        a_reg,
    output logic        b_reg,
    output logic        a_pc,
    output logic        late,
    output logic [2:0]  imm_src
);
    // LUI 0110111 and AUIPC 0010111 are the only opcodes with bits [4:2] = 101;
    // rs2 is an operand of R 0110011, store 0100011 and branch 1100011:
    // bit 5 = 1, bit 2 = 0
    assign a_reg = (instruction[4:2] != 3'b101);
    assign b_reg = instruction[5] & ~instruction[2];
    assign a_pc  = ~a_reg & ~instruction[5];

    // an ALU instruction (R 01100 or I 00100 in [6:2]) is early unless it is
    // an M instruction, a shift (funct3 x01) or slt / sltu (funct3 01x)
    logic is_alu, early_f3, early;
    assign is_alu   = ~instruction[6] & instruction[4] & (instruction[3:2] == 2'b00);
    assign early_f3 = (instruction[13:12] != 2'b01) & (instruction[14:13] != 2'b01)
                    & ~(instruction[5] & instruction[25]);
    assign early    = a_reg ? (is_alu & early_f3) : 1'b1;      // LUI, AUIPC: early
    assign late     = ~early;

    always_comb begin
        case (instruction[6:2])
            5'b01000:           imm_src = 3'b001;     // S: store
            5'b11000:           imm_src = 3'b010;     // B: branch
            5'b11011:           imm_src = 3'b011;     // J: JAL
            5'b01101, 5'b00101: imm_src = 3'b100;     // U: LUI, AUIPC
            default:            imm_src = 3'b000;     // I
        endcase
    end
endmodule
