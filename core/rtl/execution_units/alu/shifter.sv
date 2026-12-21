`timescale 1ns/1ps

// =============================================================================
// Module : shifter
// File   : core/rtl/execution_units/alu/shifter.sv
// -----------------------------------------------------------------------------
// SLL / SRL / SRA (and SLLI / SRLI / SRAI) of the ALU unit. Runs in MEM on the
// operands captured in pr_ex_mem (mem_sh_a, mem_sh_amt, mem_sh_op), so the
// shifter is not in the EX loop (forwarding -> ALU -> pr_ex_mem). Its result
// replaces the ALU result at the MEM result mux (input d0) when mem_is_shift
// is 1. A shift result is therefore late like load data: the instruction
// right behind a shift that reads its rd stalls one cycle (hazard_unit,
// ex_late), then gets the result from pr_mem_wb.
//
// Ports
//   a       in  32   value to shift (forwarded rs1)
//   shamt   in   5   shift amount (forwarded rs2 or immediate, bits [4:0])
//   op_sll  in   1   1 = shift left (sll, slli)
//   op_sra  in   1   1 = arithmetic right shift (sra, srai); used when op_sll = 0
//   y       out 32   result
// =============================================================================
module shifter (
    input  logic [31:0] a,
    input  logic [4:0]  shamt,
    input  logic        op_sll,
    input  logic        op_sra,
    output logic [31:0] y
);

    logic [31:0] sll, sr;
    logic [32:0] sr33;

    assign sll  = a << shamt;                                  // sll, slli
    // srl / srli and sra / srai with one shifter: bit 32 is the fill bit
    // (0, or a[31] for sra)
    assign sr33 = $signed({op_sra & a[31], a}) >>> shamt;
    assign sr   = sr33[31:0];

    assign y = op_sll ? sll : sr;

endmodule
