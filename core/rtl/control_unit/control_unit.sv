`timescale 1ns/1ps

// =============================================================================
// Module : control_unit
// File   : core/rtl/control_unit/control_unit.sv
// -----------------------------------------------------------------------------
// Wrapper of the three decoders, so the core sees one control block.
//   controller    opcode -> datapath controls, alu_kind, branch/jal/jalr
//   alu_decoder   alu_kind + funct3 + funct7[5] + opcode[5] -> alu_op
//   branch_logic  branch/jal/jalr + zero + funct3 -> pc_src
// alu_kind, branch, jal and jalr stay inside this module.
//
// Ports
//   instruction  in  32   current instruction
//   zero         in   1   from alu: result == 0
//   reg_write    out  1   write rd
//   imm_src      out  3   immediate format (000 I, 001 S, 010 B, 011 J, 100 U)
//   alu_src      out  1   ALU B: 0 = rdata2, 1 = imm
//   a_sel        out  2   ALU A: 00 = 0, 01 = rdata1, 10 = PC
//   alu_op       out  4   ALU operation
//   mem_write    out  1   store
//   result_src   out  2   write-back: 00 ALU, 01 load, 10 PC + 4
//   pc_src       out  2   next PC: 00 PC + 4, 01 PC + imm, 10 JALR
//
// Not a combinational loop: alu_op depends only on the instruction;
// the path is instruction -> alu_op -> ALU -> zero -> pc_src.
// =============================================================================
module control_unit (
    input  logic [31:0] instruction,
    input  logic        zero,           // from alu

    output logic        reg_write,
    output logic [2:0]  imm_src,
    output logic        alu_src,
    output logic [1:0]  a_sel,
    output logic [3:0]  alu_op,
    output logic        mem_write,
    output logic        mem_read,
    output logic [1:0]  result_src,
    output logic [1:0]  pc_src
);

    // instruction fields used by the decoders
    logic [6:0] opcode;
    logic [2:0] funct3;
    logic       funct7_5;

    assign opcode   = instruction[6:0];
    assign funct3   = instruction[14:12];
    assign funct7_5 = instruction[30];

    // internal signals between the three blocks
    logic [1:0] alu_kind;
    logic       branch, jal, jalr;

    controller u_controller (
        .opcode     (opcode),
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

    branch_logic u_branch_logic (
        .branch (branch),
        .jal    (jal),
        .jalr   (jalr),
        .zero   (zero),
        .funct3 (funct3),
        .pc_src (pc_src)
    );

endmodule