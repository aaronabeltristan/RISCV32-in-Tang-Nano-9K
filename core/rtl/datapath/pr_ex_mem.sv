`timescale 1ns/1ps

// =============================================================================
// Module : pr_ex_mem
// File   : core/rtl/datapath/pr_ex_mem.sv
// -----------------------------------------------------------------------------
// Pipeline register between EX and MEM.
//
// Results: one field per source. When an instruction is in MEM, the fields of the
// other sources are 0, so MEM combines them with an OR and needs no select (for a
// bubble a field can have any value; nothing uses it then):
//   alu_res   add / subtract / logic, LUI, AUIPC
//   link      JAL / JALR: PC + 4 (bit 0 is always 0 there); slt / sltu: bit 0
//   mdu_res   multiply / divide
//   sh_*      shift: value, fill, shamt[0] and direction for shifter_mem
// Loads: load_w = LW, load_sub = byte or halfword load (lsu_op, addr_lo pick
// the bytes).
// Redirect: taken, target.
// mem_access: a load or store is in MEM; it stays there until the memory is ready.
//
// Rising edge: rst -> everything 0 (instruction NOP). flush (bubble) clears the
// instruction, the register write with its flag, load_sub (it can stall ID) and
// the redirect and mem_access; the data fields keep loading, nothing uses them then.
// stall holds every field; hazard_unit never sets it together with flush.
// =============================================================================
module pr_ex_mem (
    input  logic        clk,
    input  logic        rst,
    input  logic        pipeline_flush,
    input  logic        pipeline_stall,

    // which instruction is in EX
    input  logic        ex_is_link,
    input  logic        ex_is_mdu,
    input  logic        ex_is_shift,
    input  logic        ex_is_load_w,
    input  logic        ex_is_load_sub,
    input  logic        ex_access,        // load or store

    // data
    input  logic [31:0] ex_instruction,
    input  logic [31:0] ex_alu_res,
    input  logic [31:0] ex_pc_plus4,
    input  logic        ex_borrow,        // slt / sltu result = (borrow & slt_same) | slt_sign
    input  logic        ex_slt_same /* synthesis syn_keep=1 */,
    input  logic        ex_slt_sign /* synthesis syn_keep=1 */,
    input  logic [31:0] ex_mdu_res,
    input  logic [31:0] ex_sh_part,
    input  logic        ex_sh_fill,
    input  logic        ex_sh_amt0,
    input  logic        ex_sh_left,
    input  logic [2:0]  ex_lsu_op,
    input  logic [1:0]  ex_addr_lo,
    input  logic [31:0] ex_target,
    output logic [31:0] mem_instruction,
    output logic [31:0] mem_alu_res,
    output logic [31:0] mem_link,
    output logic [31:0] mem_mdu_res,
    output logic [31:0] mem_sh_part,
    output logic        mem_sh_fill,
    output logic        mem_sh_amt0,
    output logic        mem_sh_left,
    output logic        mem_load_w,
    output logic        mem_load_sub,
    output logic        mem_access,
    output logic [2:0]  mem_lsu_op,
    output logic [1:0]  mem_addr_lo,
    output logic [31:0] mem_target,

    // controls
    input  logic        ex_reg_write,
    input  logic        ex_fwd_ok,        // writes a register other than x0
    input  logic        ex_taken,
    output logic        mem_reg_write,
    output logic        mem_fwd_ok,
    output logic        mem_taken
);
    localparam logic [31:0] NOP = 32'h0000_0013; // addi x0, x0, 0

    always_ff @(posedge clk) begin
        if (rst) begin
            mem_alu_res  <= 32'd0;
            mem_target   <= 32'd0;
            mem_lsu_op   <= 3'd0;
            mem_addr_lo  <= 2'd0;
            mem_load_w   <= 1'b0;
            mem_sh_amt0  <= 1'b0;
            mem_sh_left  <= 1'b0;
        end else if (!pipeline_stall) begin
            mem_alu_res  <= ex_alu_res;
            mem_target   <= ex_target;
            mem_lsu_op   <= ex_lsu_op;
            mem_addr_lo  <= ex_addr_lo;
            mem_load_w   <= ex_is_load_w;
            mem_sh_amt0  <= ex_sh_amt0;
            mem_sh_left  <= ex_sh_left;
        end
    end

    // fields that are 0 for other instructions
    always_ff @(posedge clk) begin
        if (rst || (!ex_is_mdu && !pipeline_stall)) mem_mdu_res <= 32'd0;
        else if (!pipeline_stall)                   mem_mdu_res <= ex_mdu_res;
    end

    always_ff @(posedge clk) begin
        if (rst || (!ex_is_shift && !pipeline_stall)) begin
            mem_sh_part <= 32'd0;
            mem_sh_fill <= 1'b0;
        end else if (!pipeline_stall) begin
            mem_sh_part <= ex_sh_part;
            mem_sh_fill <= ex_sh_fill;
        end
    end

    always_ff @(posedge clk) begin
        if (rst || (!ex_is_link && !pipeline_stall)) mem_link[31:1] <= 31'd0;
        else if (!pipeline_stall)                    mem_link[31:1] <= ex_pc_plus4[31:1];
        if (rst)                                     mem_link[0]    <= 1'b0;
        else if (!pipeline_stall)                    mem_link[0]    <= (ex_borrow & ex_slt_same) | ex_slt_sign;
    end

    // fields a bubble clears
    always_ff @(posedge clk) begin
        if (rst || pipeline_flush) begin
            mem_instruction <= NOP;
            mem_reg_write   <= 1'b0;
            mem_fwd_ok      <= 1'b0;
            mem_load_sub    <= 1'b0;
            mem_access      <= 1'b0;
            mem_taken       <= 1'b0;
        end else if (!pipeline_stall) begin
            mem_instruction <= ex_instruction;
            mem_reg_write   <= ex_reg_write;
            mem_fwd_ok      <= ex_fwd_ok;
            mem_load_sub    <= ex_is_load_sub;
            mem_access      <= ex_access;
            mem_taken       <= ex_taken;
        end
    end
endmodule
