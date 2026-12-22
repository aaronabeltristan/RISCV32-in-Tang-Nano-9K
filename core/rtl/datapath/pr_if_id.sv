`timescale 1ns/1ps

// =============================================================================
// Module : pr_if_id
// File   : core/rtl/datapath/pr_if_id.sv
// -----------------------------------------------------------------------------
// Pipeline register between IF and ID.
//
// Ports
//   clk              in   1   clock
//   rst              in   1   synchronous reset, active high
//   pipeline_flush   in   1   1 = load a bubble (redirect in MEM)
//   pipeline_stall   in   1   1 = hold (load-use stall or divide hold)
//   if_instruction   in  32   fetched instruction
//   if_pc            in  32   its PC
//   id_instruction   out 32   instruction in ID
//   id_pc            out 32   its PC
//   id_rs1_cmp       out  5   second copy of id_instruction[19:15] (rs1)
//   id_rs2_cmp       out  5   second copy of id_instruction[24:20] (rs2)
//
// The rs copies always equal the instruction fields. They serve the register
// number compares (hazard_unit and the WB bypass); the instruction fields
// serve the register file addresses and the decoder.
//
// Rising edge: rst -> NOP (addi x0, x0, 0) and PC 0. flush -> bubble: only
// the opcode bits are cleared (opcode 0000000 decodes to nothing: no register
// write, no memory access, no branch); the other bits and the PC keep loading,
// so the flush (from the redirect) reaches 7 flip-flops instead of 64.
// The stale rs1 / rs2 bits of a bubble can match a load's rd and cost one
// extra stall cycle (rare, no wrong result). Else if not stall -> load.
// Reset and flush win over stall.
// =============================================================================
module pr_if_id (
    input  logic        clk,
    input  logic        rst,
    input  logic        pipeline_flush,
    input  logic        pipeline_stall,

    input  logic [31:0] if_instruction,
    input  logic [31:0] if_pc,
    output logic [31:0] id_instruction,
    output logic [31:0] id_pc,
    output logic [4:0]  id_rs1_cmp /* synthesis syn_preserve=1 */,
    output logic [4:0]  id_rs2_cmp /* synthesis syn_preserve=1 */
);
    localparam logic [31:0] NOP = 32'h0000_0013; // addi x0, x0, 0

    // instruction bits 31:7 and PC: reset, then load whenever not stalled
    always_ff @(posedge clk) begin
        if (rst) begin
            id_instruction[31:7] <= NOP[31:7];
            id_pc                <= 32'd0;
            id_rs1_cmp           <= NOP[19:15];
            id_rs2_cmp           <= NOP[24:20];
        end else if (!pipeline_stall) begin
            id_instruction[31:7] <= if_instruction[31:7];
            id_pc                <= if_pc;
            id_rs1_cmp           <= if_instruction[19:15];
            id_rs2_cmp           <= if_instruction[24:20];
        end
    end

    // opcode: a bubble (flush) makes it 0000000, which decodes to nothing
    always_ff @(posedge clk) begin
        if (rst) begin
            id_instruction[6:0] <= NOP[6:0];
        end else if (pipeline_flush) begin
            id_instruction[6:0] <= 7'd0;
        end else if (!pipeline_stall) begin
            id_instruction[6:0] <= if_instruction[6:0];
        end
    end
endmodule