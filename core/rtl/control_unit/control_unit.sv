`timescale 1ns/1ps

// =============================================================================
// Module : control_unit
// File   : core/rtl/control_unit/control_unit.sv
// -----------------------------------------------------------------------------
// Decodes one instruction (in ID) into every control the pipeline needs
// (RV32I and the multiply instructions of the M extension).
//   controller   opcode -> datapath controls, alu_kind, branch/jal/jalr
//   alu_decoder  alu_kind + funct3 + funct7[5] + opcode[5] -> alu_op
//   alu_ctrl     alu_op -> alu_ctl (decoded ALU control)
// The branch decision (branch_logic) needs the comparator flags, so it sits
// in EX, outside this module.
//
// Ports
//   instruction  in  32   instruction in ID
//   reg_write    out  1   write rd
//   imm_src      out  3   immediate format (000 I, 001 S, 010 B, 011 J, 100 U)
//   alu_src      out  1   ALU B: 0 = rs2, 1 = imm
//   a_sel        out  2   ALU A: 00 = 0, 01 = rs1, 10 = PC
//   alu_ctl      out 10   decoded ALU control (see alu_ctrl.sv)
//   mem_write    out  1   store
//   mem_read     out  1   load (read strobe)
//   result_src   out  2   write-back: 00 ALU, 01 load, 10 PC + 4, 11 MDU (multiply / divide)
//   branch       out  1   conditional branch (to branch_logic in EX)
//   jal          out  1   JAL (to branch_logic in EX)
//   jalr         out  1   JALR (to branch_logic in EX)
// =============================================================================
module control_unit (
    input  logic [31:0] instruction,

    output logic        reg_write,
    output logic [2:0]  imm_src,
    output logic        alu_src,
    output logic [1:0]  a_sel,
    output logic [9:0]  alu_ctl,        // decoded ALU control, see alu_ctrl.sv
    output logic        mem_write,
    output logic        mem_read,
    output logic [1:0]  result_src,
    output logic        branch,         // to branch_logic in EX
    output logic        jal,            // to branch_logic in EX
    output logic        jalr            // to branch_logic in EX
);
    // pure decode of one instruction; branch_logic (needs the ALU zero flag)
    // sits in EX, outside this module

    logic [6:0] opcode;
    logic [2:0] funct3;
    logic       funct7_5;

    assign opcode   = instruction[6:0];
    assign funct3   = instruction[14:12];
    assign funct7_5 = instruction[30];

    logic [1:0] alu_kind;
    logic [3:0] alu_op;

    controller u_controller (
        .opcode     (opcode),
        .funct7_0   (instruction[25]),
        .reg_write  (reg_write),
        .imm_src    (imm_src),
        .alu_src    (alu_src),
        .a_sel      (a_sel),
        .alu_kind   (alu_kind),
        .mem_write  (mem_write),
        .mem_read   (mem_read),
        .result_src (result_src),
        .branch     (branch),
        .jal        (jal),
        .jalr       (jalr)
    );

    alu_decoder u_alu_decoder (
        .alu_kind (alu_kind),
        .funct3   (funct3),
        .funct7_5 (funct7_5),
        .op_5     (opcode[5]),
        .alu_op   (alu_op)
    );

    alu_ctrl u_alu_ctrl (
        .alu_op  (alu_op),
        .alu_ctl (alu_ctl)
    );
endmodule
