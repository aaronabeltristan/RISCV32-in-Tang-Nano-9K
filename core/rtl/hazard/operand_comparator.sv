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
//   match_rs1_ex, match_rs2_ex    out  1   the instruction in EX writes the register
//                                          that ID reads as operand a / b
//   match_rs1_mem, match_rs2_mem  out  1   ... the instruction in MEM ...
//   match_rs1_wb, match_rs2_wb    out  1   ... the instruction in WB ...
//   reads_rs1, reads_rs2          out  1   operand a / b of ID is a register other than x0
//
// Every compare looks one position younger: when the fetched instruction reaches
// ID, the instruction now in ID is in EX, and so on
// (match_rs1_ex <= if_rs1 == id_rd).
// During a stall the instruction in ID stays and the older ones move on, so the
// flags move along instead:
//   late result  EX -> MEM -> WB, a bubble enters EX
//   ex_busy      EX stays, a bubble enters MEM, MEM -> WB
//
// There is no flush: the flags of a bubble keep loading. A bubble uses no operand,
// so they never give a wrong result. They cost no stall either: a redirect puts
// bubbles into EX and MEM at the same time, and a bubble is never a late producer.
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
    output logic       match_rs1_ex, match_rs1_mem, match_rs1_wb, reads_rs1,
    output logic       match_rs2_ex, match_rs2_mem, match_rs2_wb, reads_rs2
);
    always_ff @(posedge clk) begin
        if (rst) begin
            {match_rs1_ex, match_rs1_mem, match_rs1_wb, reads_rs1} <= 4'b0000;
            {match_rs2_ex, match_rs2_mem, match_rs2_wb, reads_rs2} <= 4'b0000;
        end else if (mem_wait) begin
            // hold
        end else if (stall) begin
            match_rs1_ex  <= match_rs1_ex &  ex_busy;
            match_rs1_mem <= match_rs1_ex & ~ex_busy;
            match_rs1_wb  <= match_rs1_mem;
            match_rs2_ex  <= match_rs2_ex &  ex_busy;
            match_rs2_mem <= match_rs2_ex & ~ex_busy;
            match_rs2_wb  <= match_rs2_mem;
        end else begin
            match_rs1_ex  <= (if_rs1 == id_rd)  & id_ok  & if_a_reg;
            match_rs1_mem <= (if_rs1 == ex_rd)  & ex_ok  & if_a_reg;
            match_rs1_wb  <= (if_rs1 == mem_rd) & mem_ok & if_a_reg;
            reads_rs1     <= (if_rs1 != 5'd0) & if_a_reg;
            match_rs2_ex  <= (if_rs2 == id_rd)  & id_ok  & if_b_reg;
            match_rs2_mem <= (if_rs2 == ex_rd)  & ex_ok  & if_b_reg;
            match_rs2_wb  <= (if_rs2 == mem_rd) & mem_ok & if_b_reg;
            reads_rs2     <= (if_rs2 != 5'd0) & if_b_reg;
        end
    end
endmodule
