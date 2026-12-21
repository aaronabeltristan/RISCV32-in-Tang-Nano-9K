`timescale 1ns/1ps

// =============================================================================
// Module : control_unit
// File   : core/rtl/control_unit/control_unit.sv
// -----------------------------------------------------------------------------
// Decodes one instruction (in ID) into every control the pipeline needs
// (RV32I and the M extension).
//   controller   opcode -> operand and write-back controls
//   uop_decoder  instruction -> micro-op: execution unit (one-hot) and the
//                operation of each unit (alu_op, blu_op, lsu_op, mdu_op)
// The branch decision (branch_logic) needs the comparator flags, so it sits
// in EX (blu), outside this module.
//
// Ports
//   instruction  in  32   instruction in ID
//   reg_write    out  1   write rd
//   imm_src      out  3   immediate format (000 I, 001 S, 010 B, 011 J, 100 U)
//   alu_src      out  1   operand b: 0 = rs2, 1 = imm
//   a_sel        out  2   operand a: 00 = 0, 01 = rs1, 10 = PC
//   result_src   out  2   write-back: 00 ALU, 01 load, 10 PC + 4, 11 MDU
//   unit         out  5   one-hot execution unit: bit 0 alu, 1 blu, 2 lsu,
//                         3 mdu, 4 reserved (see uop_decoder.sv)
//   alu_op       out 10   decoded ALU control (see alu_ctrl.sv)
//   blu_op       out  8   one-hot branch / jump operation
//   lsu_op       out  4   {store, unsigned, size[1:0]}
//   mdu_op       out  3   mdu operation (funct3)
// =============================================================================
module control_unit (
    input  logic [31:0] instruction,

    output logic        reg_write,
    output logic [2:0]  imm_src,
    output logic        alu_src,
    output logic [1:0]  a_sel,
    output logic [1:0]  result_src,
    output logic [4:0]  unit,
    output logic [9:0]  alu_op,
    output logic [7:0]  blu_op,
    output logic [3:0]  lsu_op,
    output logic [2:0]  mdu_op
);

    controller u_controller (
        .opcode     (instruction[6:0]),
        .funct7_0   (instruction[25]),
        .reg_write  (reg_write),
        .imm_src    (imm_src),
        .alu_src    (alu_src),
        .a_sel      (a_sel),
        .result_src (result_src)
    );

    uop_decoder u_uop_decoder (
        .instruction (instruction),
        .unit        (unit),
        .alu_op      (alu_op),
        .blu_op      (blu_op),
        .lsu_op      (lsu_op),
        .mdu_op      (mdu_op)
    );

endmodule
