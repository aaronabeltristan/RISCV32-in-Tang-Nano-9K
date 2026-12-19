`timescale 1ns/1ps

// =============================================================================
// Module : hazard_unit
// File   : core/rtl/hazard/hazard_unit.sv
// -----------------------------------------------------------------------------
// Forwarding selects, load-use stall and flushes for the 4-stage pipeline.
// Pure combinational logic on register numbers and controls (no data), so its
// outputs are ready early in the cycle.
//
// Ports
//   id_rs1, id_rs2   in   5   registers read by the instruction in ID
//   ex_rd            in   5   register written by the instruction in EX
//   ex_reg_write     in   1   EX writes ex_rd
//   ex_mem_read      in   1   EX is a load
//   ex_pc_src        in   2   next-PC select from branch_logic (00 = no redirect)
//   mem_rd           in   5   register written by the instruction in MEM
//   mem_reg_write    in   1   MEM writes mem_rd
//   id_fwd_a         out  2   rs1 source in ID: 00 register file, 01 EX result, 10 MEM result
//   id_fwd_b         out  2   rs2 source in ID, same encoding
//   stall_pc         out  1   hold the PC (load-use)
//   stall_if_id      out  1   hold pr_if_id (load-use)
//   stall_id_ex      out  1   tied 0
//   stall_ex_mem     out  1   tied 0
//   flush_if_id      out  1   bubble into pr_if_id (redirect)
//   flush_id_ex      out  1   bubble into pr_id_ex (redirect or load-use)
//   flush_ex_mem     out  1   tied 0
//
// Forwarding: EX wins over MEM (it is newer); x0 is never forwarded.
// Load-use: load in EX and its rd (not x0) equals id_rs1 or id_rs2 (rs2 is
// compared even when unused: an extra stall only costs a cycle).
// Redirect: taken branch, JAL or JALR in EX; the two younger instructions are
// wrong-path. A load is never a redirect, so the two never coincide.
// =============================================================================
module hazard_unit (
    // ID: registers the instruction in ID reads
    input  logic [4:0] id_rs1,
    input  logic [4:0] id_rs2,
    // EX: register the instruction in EX writes, whether it is a load, and its next-PC select
    input  logic [4:0] ex_rd,
    input  logic       ex_reg_write,
    input  logic       ex_mem_read,
    input  logic [1:0] ex_pc_src,
    // MEM: register the instruction in MEM writes
    input  logic [4:0] mem_rd,
    input  logic       mem_reg_write,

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
    // Data hazard (forwarding): EX and MEM write the register file only at the
    // end of MEM, so an instruction in ID that reads the same register takes the
    // newer value. EX is younger than MEM, so EX wins. x0 is never forwarded.
    // A load in EX has no data yet; the load-use stall below covers that case.
    always_comb begin
        if (ex_reg_write && (ex_rd != 5'd0) && (ex_rd == id_rs1))         id_fwd_a = 2'b01;
        else if (mem_reg_write && (mem_rd != 5'd0) && (mem_rd == id_rs1)) id_fwd_a = 2'b10;
        else                                                              id_fwd_a = 2'b00;

        if (ex_reg_write && (ex_rd != 5'd0) && (ex_rd == id_rs2))         id_fwd_b = 2'b01;
        else if (mem_reg_write && (mem_rd != 5'd0) && (mem_rd == id_rs2)) id_fwd_b = 2'b10;
        else                                                              id_fwd_b = 2'b00;
    end

    // Load-use hazard: a load in EX gets its data only in MEM. If the
    // instruction in ID reads that register, hold PC and pr_if_id for one cycle
    // and send a bubble into pr_id_ex; next cycle the load is in MEM and its
    // data is forwarded. (rs2 is compared even for instructions that do not
    // read it: an extra stall only costs one cycle.)
    logic load_use;
    assign load_use = ex_mem_read && (ex_rd != 5'd0) &&
                      ((ex_rd == id_rs1) || (ex_rd == id_rs2));

    // Control hazard: a taken branch or jump is resolved in EX; the two
    // instructions fetched after it (in pr_if_id and pr_id_ex) are wrong-path.
    // The branch itself goes on to MEM (JAL / JALR write rd there).
    // A load in EX is never a branch, so load_use and a redirect never coincide.
    logic redirect;
    assign redirect = (ex_pc_src != 2'b00);

    assign stall_pc     = load_use;
    assign stall_if_id  = load_use;
    assign flush_id_ex  = load_use || redirect;
    assign flush_if_id  = redirect;

    assign stall_id_ex  = 1'b0;
    assign stall_ex_mem = 1'b0;
    assign flush_ex_mem = 1'b0;
endmodule
