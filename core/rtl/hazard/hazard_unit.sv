`timescale 1ns/1ps

// =============================================================================
// Module : hazard_unit
// File   : core/rtl/hazard/hazard_unit.sv
// -----------------------------------------------------------------------------
// Operand sources, late-result stall, multiply / divide hold, data memory wait
// and flushes for the 5-stage pipeline. Only register flags and controls, no data.
//
// Operand sources (used by the two operand_mux in ID): the nearest older
// instruction that writes the register wins, because it is newer. The match flags
// come from operand_comparator and are 0 when the instruction ahead writes no register
// or x0, and for a bubble.
//
// Names: match_rs1_ex = the instruction in EX writes the rs1 that ID reads,
//        reads_rs1    = ID reads rs1 (not x0),
//        sel_a_ex     = operand a is taken from EX (_mem, _wb; _rf = register file)
//
//   producer now in   result usable in ID when it is
//   EX                an add / subtract or logic instruction (also LUI, AUIPC)
//   MEM               anything but a byte or halfword load, or a load that had to wait
//   WB                always
// Otherwise the instruction in ID waits (late result) and a bubble enters EX:
//   producer                              directly behind   one in between
//   add, sub, logic, LUI, AUIPC           0 cycles          0
//   shift, slt, multiply, divide, LW      1                 0
//   LB, LH, LBU, LHU                      2                 1
// The flags are 0 for an operand that is not a register, so an instruction does
// not wait for a register it does not read. Exception: JAL and the SYSTEM and FENCE
// opcodes count as reading rs1 (see early_decode), so instruction bits [19:15] can
// match a late producer by chance. That costs stall cycles, never a wrong result.
//
// Hold: while a multiply or divide runs (ex_busy), IF, ID and EX hold and MEM
// gets bubbles.
// Wait: while the load or store in MEM is not finished (mem_wait), every stage
// holds and nothing is flushed. A redirect cannot happen in that time, because the
// instruction in MEM is not a branch or jump.
// Redirect: taken branch, JAL or JALR, decided in EX, registered in pr_ex_mem,
// acts from MEM. The three younger instructions are flushed; it wins over every
// stall, because the stalling instruction is wrong-path.
// =============================================================================
module hazard_unit (
    // register number matches of the instruction in ID (from operand_comparator)
    input  logic       match_rs1_ex, match_rs1_mem, match_rs1_wb, reads_rs1,
    input  logic       match_rs2_ex, match_rs2_mem, match_rs2_wb, reads_rs2,
    // instructions ahead: result late
    input  logic       ex_late,
    input  logic       mem_late,
    input  logic       ex_busy,
    input  logic       mem_wait,
    input  logic       mem_taken,

    // operand sources, one-hot or none
    output logic       sel_a_ex, sel_a_mem, sel_a_wb, sel_a_rf,
    output logic       sel_b_ex, sel_b_mem, sel_b_wb, sel_b_rf,

    // pipeline control
    output logic       stall_pc,
    output logic       stall_if_id,
    output logic       stall_id_ex,
    output logic       stall_ex_mem,
    output logic       stall_mem_wb,
    output logic       flush_if_id,
    output logic       flush_id_ex,
    output logic       flush_ex_mem
);
    assign sel_a_ex  = match_rs1_ex;
    assign sel_a_mem = match_rs1_mem & ~match_rs1_ex;
    assign sel_a_wb  = match_rs1_wb  & ~match_rs1_mem & ~match_rs1_ex;
    assign sel_a_rf  = reads_rs1     & ~match_rs1_wb & ~match_rs1_mem & ~match_rs1_ex;

    assign sel_b_ex  = match_rs2_ex;
    assign sel_b_mem = match_rs2_mem & ~match_rs2_ex;
    assign sel_b_wb  = match_rs2_wb  & ~match_rs2_mem & ~match_rs2_ex;
    assign sel_b_rf  = reads_rs2     & ~match_rs2_wb & ~match_rs2_mem & ~match_rs2_ex;

    // late result: the source of an operand is not ready yet
    logic load_use;
    assign load_use = ((sel_a_ex | sel_b_ex) & ex_late) | ((sel_a_mem | sel_b_mem) & mem_late);

    logic redirect;
    assign redirect = mem_taken;

    logic hold;
    assign hold         = (load_use | ex_busy | mem_wait) & ~redirect;
    assign stall_pc     = hold;
    assign stall_if_id  = hold;
    assign stall_id_ex  = (ex_busy | mem_wait) & ~redirect;
    assign stall_ex_mem = mem_wait;
    assign stall_mem_wb = mem_wait;
    assign flush_id_ex  = redirect | (load_use & ~ex_busy & ~mem_wait);
    assign flush_if_id  = redirect;
    assign flush_ex_mem = redirect | (ex_busy & ~mem_wait);
endmodule
