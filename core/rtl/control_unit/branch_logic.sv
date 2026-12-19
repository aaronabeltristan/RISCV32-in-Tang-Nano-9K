`timescale 1ns/1ps

// =============================================================================
// Module : branch_logic
// File   : core/rtl/control_unit/branch_logic.sv
// -----------------------------------------------------------------------------
// Decides where the next PC comes from (EX). The comparison itself is done
// by branch_comparator on rs1 / rs2.
//
// Ports
//   branch  in  1   conditional branch (from pr_id_ex)
//   jal     in  1   JAL (from pr_id_ex)
//   jalr    in  1   JALR (from pr_id_ex)
//   eq      in  1   rs1 == rs2 (branch_comparator)
//   lt      in  1   rs1 <  rs2, signed
//   ltu     in  1   rs1 <  rs2, unsigned
//   funct3  in  3   branch type, instr[14:12]
//   pc_src  out 2   00 PC + 4, 01 PC + imm, 10 (rs1 + imm) & ~1
//
// Taken: funct3[2:1] picks eq / lt / ltu, funct3[0] inverts it (BNE, BGE, BGEU).
// Priority: jalr, then jal, then a taken branch, else PC + 4.
// Only one of branch/jal/jalr can be 1, so the order is only explicit.
// =============================================================================
module branch_logic (
    input  logic       branch,      // from controller: this is a branch instruction
    input  logic       jal,         // from controller: JAL
    input  logic       jalr,        // from controller: JALR
    input  logic       eq,          // from branch_comparator: rs1 == rs2
    input  logic       lt,          // from branch_comparator: rs1 <  rs2, signed
    input  logic       ltu,         // from branch_comparator: rs1 <  rs2, unsigned
    input  logic [2:0] funct3,      // instr[14:12]
    output logic [1:0] pc_src
);

    // PC mux select (must match the PC mux in rv32i_core)
    localparam logic [1:0] PC_PLUS4  = 2'b00,   // next instruction
                           PC_TARGET = 2'b01,   // PC + imm: taken branch, JAL
                           PC_JALR   = 2'b10;   // (rs1 + imm) & ~1

    // Branch condition from branch_comparator:
    //   funct3  branch  taken when
    //   000     BEQ     eq
    //   001     BNE     !eq
    //   100     BLT     lt
    //   101     BGE     !lt
    //   110     BLTU    ltu
    //   111     BGEU    !ltu
    // funct3[2:1] picks the flag, funct3[0] inverts it.
    logic cond, taken;
    assign cond  = funct3[2] ? (funct3[1] ? ltu : lt) : eq;
    assign taken = cond ^ funct3[0];

    always_comb begin
        pc_src = PC_PLUS4;                              // default: next instruction
        if (jalr)                  pc_src = PC_JALR;
        else if (jal)              pc_src = PC_TARGET;
        else if (branch & taken)   pc_src = PC_TARGET;
    end

endmodule