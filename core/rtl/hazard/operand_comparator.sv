`timescale 1ns/1ps

// =============================================================================
// Module : operand_comparator
// File   : core/rtl/hazard/operand_comparator.sv
// -----------------------------------------------------------------------------
// Finds which older instructions write the registers that the instruction in ID
// reads. The compares are done one stage early, in IF; the flags are registered
// here, next to pr_if_id, and are ready at the start of ID for hazard_unit.
//
// Ports
//   clk              in   1   clock
//   rst              in   1   synchronous reset, active high (all flags 0)
//   stall            in   1   1 = the instruction in ID stays (as pr_if_id)
//   ex_busy          in   1   the instruction in EX stays too (multiply, divide)
//   mem_wait         in   1   every stage stays: the flags hold
//   if_rs1, if_rs2   in   5   register numbers of the instruction in IF
//   if_a_reg, if_b_reg   in  1   its operand a / b is a register (early_decode)
//   id_rd, ex_rd, mem_rd in  5   destination registers now in ID, EX, MEM
//   id_ok, ex_ok, mem_ok in  1   that instruction writes a register other than x0
//   rs1_ex, rs2_ex   out  1   operand a / b of ID is a register that the
//                             instruction in EX writes
//   rs1_mem, rs2_mem out  1   ... in MEM
//   rs1_wb, rs2_wb   out  1   ... in WB
//   rs1_use, rs2_use out  1   operand a / b of ID is a register other than x0
//
// Every compare looks one position younger: when the fetched instruction reaches
// ID, the instruction now in ID is in EX, and so on (rs1_ex <= if_rs1 == id_rd).
// During a stall the instruction in ID stays and the older ones move on, so the
// flags move along instead:
//   late result  EX -> MEM -> WB, a bubble enters EX
//   ex_busy      EX stays, a bubble enters MEM, MEM -> WB
//
// There is no flush: the flags of a bubble keep loading. A bubble uses no operand,
// so they never give a wrong result; a match with a late producer costs one
// extra stall cycle (rare).
// =============================================================================
module operand_comparator (
    input  logic       clk,
    input  logic       rst,
    input  logic       stall,
    input  logic       ex_busy,
    input  logic       mem_wait,

    // instruction in IF
    input  logic [4:0] if_rs1,
    input  logic [4:0] if_rs2,
    input  logic       if_a_reg,
    input  logic       if_b_reg,

    // older instructions
    input  logic [4:0] id_rd,
    input  logic [4:0] ex_rd,
    input  logic [4:0] mem_rd,
    input  logic       id_ok,
    input  logic       ex_ok,
    input  logic       mem_ok,

    // flags of the instruction in ID
    output logic       rs1_ex, rs1_mem, rs1_wb, rs1_use,
    output logic       rs2_ex, rs2_mem, rs2_wb, rs2_use
);
    always_ff @(posedge clk) begin
        if (rst) begin
            {rs1_ex, rs1_mem, rs1_wb, rs1_use} <= 4'b0000;
            {rs2_ex, rs2_mem, rs2_wb, rs2_use} <= 4'b0000;
        end else if (mem_wait) begin
            // hold
        end else if (stall) begin
            rs1_ex  <= rs1_ex &  ex_busy;
            rs1_mem <= rs1_ex & ~ex_busy;
            rs1_wb  <= rs1_mem;
            rs2_ex  <= rs2_ex &  ex_busy;
            rs2_mem <= rs2_ex & ~ex_busy;
            rs2_wb  <= rs2_mem;
        end else begin
            rs1_ex  <= (if_rs1 == id_rd)  & id_ok  & if_a_reg;
            rs1_mem <= (if_rs1 == ex_rd)  & ex_ok  & if_a_reg;
            rs1_wb  <= (if_rs1 == mem_rd) & mem_ok & if_a_reg;
            rs1_use <= (if_rs1 != 5'd0) & if_a_reg;
            rs2_ex  <= (if_rs2 == id_rd)  & id_ok  & if_b_reg;
            rs2_mem <= (if_rs2 == ex_rd)  & ex_ok  & if_b_reg;
            rs2_wb  <= (if_rs2 == mem_rd) & mem_ok & if_b_reg;
            rs2_use <= (if_rs2 != 5'd0) & if_b_reg;
        end
    end
endmodule
