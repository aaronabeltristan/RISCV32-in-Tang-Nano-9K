`timescale 1ns/1ps

// =============================================================================
// Module : hazard_unit
// File   : core/rtl/hazard/hazard_unit.sv
// -----------------------------------------------------------------------------
// Forwarding selects, late-result (load-use) stall, divide hold and flushes
// for the 5-stage pipeline.
// Pure combinational logic on register numbers and controls (no data), so its
// outputs are ready early in the cycle.
//
// Ports
//   id_rs1, id_rs2   in   5   registers read by the instruction in ID
//   ex_rd            in   5   register written by the instruction in EX
//   ex_reg_write     in   1   EX writes ex_rd
//   ex_late          in   1   EX result cannot be forwarded next cycle: a load
//                             or a shift (the result is in pr_mem_wb only one
//                             cycle later)
//   ex_busy          in   1   a multiply or divide in EX is not finished (mdu busy)
//   mem_rd           in   5   register written by the instruction in MEM
//   mem_reg_write    in   1   MEM writes mem_rd
//   mem_taken        in   1   redirect in MEM (blu taken, registered in pr_ex_mem)
//   id_fwd_a         out  2   producer of rs1: 01 = the instruction now in EX (1 ahead;
//                             forwarded from pr_ex_mem when ID moves to EX), 10 = the
//                             instruction now in MEM (2 ahead; from pr_mem_wb), 00 = none
//   id_fwd_b         out  2   same for rs2 (rv32_core turns these into the F1 / F2 selects)
//   stall_pc         out  1   hold the PC and the fetch (late result or divide)
//   stall_if_id      out  1   hold pr_if_id (late result or divide)
//   stall_id_ex      out  1   hold pr_id_ex: the divide stays in EX
//   stall_ex_mem     out  1   tied 0
//   flush_if_id      out  1   bubble into pr_if_id (redirect)
//   flush_id_ex      out  1   bubble into pr_id_ex (redirect or late result,
//                             not while a divide holds EX)
//   flush_ex_mem     out  1   bubble into pr_ex_mem (redirect, or while a
//                             divide holds EX)
//
// Forwarding (computed in ID, used in EX one cycle later): the nearer producer
// wins (it is newer); x0 is never forwarded. A producer 3 ahead (in WB) is
// covered by the WB bypass on the register file outputs in rv32_core.
// Late result (load-use): a load or shift in EX whose rd (not x0)
// equals id_rs1 or id_rs2 (rs2 is compared even when unused: an extra stall
// only costs a cycle).
// Divide hold: while ex_busy, IF, ID and EX hold and MEM gets bubbles. In the
// cycle the divider is done, ex_busy drops and the divide moves on (its
// result is forwarded from pr_ex_mem, no extra stall). A multiply holds the
// same way for one cycle (its setup cycle).
// Redirect: taken branch, JAL or JALR, decided in EX and registered in
// pr_ex_mem; it acts from MEM. The three younger instructions (IF, ID, EX)
// are wrong-path and are flushed. The wrong-path instruction in EX can be a
// load or shift (late-result stall) or a divide: the redirect wins, so no stall is
// raised while it is in MEM (rv32_core also blocks that instruction's
// memory request and divide start, so ex_busy stays 0).
// =============================================================================
module hazard_unit (
    // ID: registers the instruction in ID reads
    input  logic [4:0] id_rs1,
    input  logic [4:0] id_rs2,
    // EX: register the instruction in EX writes, whether its result is late
    // (load or shift) and whether a divide is still running
    input  logic [4:0] ex_rd,
    input  logic       ex_reg_write,
    input  logic       ex_late,
    input  logic       ex_busy,
    // MEM: register the instruction in MEM writes, and its redirect
    input  logic [4:0] mem_rd,
    input  logic       mem_reg_write,
    input  logic       mem_taken,

    // forwarding selects for the ID operands: 00 = register file, 01 = EX result, 10 = MEM result
    output logic [1:0] id_fwd_a,
    output logic [1:0] id_fwd_b,

    // pipeline control
    output logic       stall_pc,
    output logic       stall_if_id,
    output logic       stall_id_ex,
    output logic       stall_ex_mem,
    output logic       flush_if_id,
    output logic       flush_id_ex,
    output logic       flush_ex_mem
);
    // Forwarding selects: which instruction ahead writes the register the
    // instruction in ID reads. They are registered in pr_id_ex and used in EX,
    // where the instruction now in EX has moved to MEM (pr_ex_mem) and the one
    // now in MEM to WB (pr_mem_wb). The nearer producer is newer and wins.
    // x0 is never forwarded. A load or shift 1 ahead cannot be forwarded in time: the
    // late-result stall below covers that case.
    always_comb begin
        if (ex_reg_write && (ex_rd != 5'd0) && (ex_rd == id_rs1))         id_fwd_a = 2'b01;
        else if (mem_reg_write && (mem_rd != 5'd0) && (mem_rd == id_rs1)) id_fwd_a = 2'b10;
        else                                                              id_fwd_a = 2'b00;

        if (ex_reg_write && (ex_rd != 5'd0) && (ex_rd == id_rs2))         id_fwd_b = 2'b01;
        else if (mem_reg_write && (mem_rd != 5'd0) && (mem_rd == id_rs2)) id_fwd_b = 2'b10;
        else                                                              id_fwd_b = 2'b00;
    end

    // Late-result (load-use) hazard: a load or shift in EX has its result only in MEM
    // (registered in pr_mem_wb a cycle later). If the instruction in ID reads
    // that register, hold PC and pr_if_id for one cycle and send a bubble into
    // pr_id_ex; next cycle it is in MEM, 2 ahead, and its result is
    // forwarded from pr_mem_wb. (rs2 is compared even
    // for instructions that do not read it: an extra stall only costs one cycle.)
    logic load_use;
    assign load_use = ex_late && (ex_rd != 5'd0) && ((ex_rd == id_rs1) || (ex_rd == id_rs2));

    // Control hazard: a taken branch or jump is decided in EX, registered in
    // pr_ex_mem, and acts one cycle later from MEM; the three instructions
    // fetched after it (in pr_if_id, pr_id_ex and pr_ex_mem's input) are
    // wrong-path. JAL / JALR write rd in WB like any instruction.
    logic redirect;
    assign redirect = mem_taken;

    // Divide hold: the divide stays in EX until the divider is done. PC,
    // pr_if_id and pr_id_ex hold; pr_ex_mem gets a bubble every held cycle so
    // MEM does not write the divide more than once. The load_use bubble is
    // also gated with !ex_busy so it can never replace a held divide in
    // pr_id_ex (load_use needs a load or shift in EX, ex_busy a multiply
    // or divide, so both are not 1 together).
    // A redirect wins over both: the stalling instruction is wrong-path.
    logic hold;
    assign hold         = (load_use || ex_busy) && !redirect;
    assign stall_pc     = hold;
    assign stall_if_id  = hold;
    assign stall_id_ex  = ex_busy && !redirect;
    assign flush_id_ex  = redirect || (load_use && !ex_busy);
    assign flush_if_id  = redirect;
    assign flush_ex_mem = redirect || ex_busy;

    assign stall_ex_mem = 1'b0;
endmodule
