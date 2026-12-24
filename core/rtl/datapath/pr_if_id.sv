`timescale 1ns/1ps

// =============================================================================
// Module : pr_if_id
// File   : core/rtl/datapath/pr_if_id.sv
// -----------------------------------------------------------------------------
// Pipeline register between IF and ID. Registers only; the controls come from
// early_decode, the register number matches are kept in operand_comparator.
//
// Ports
//   clk              in   1   clock
//   rst              in   1   synchronous reset, active high
//   pipeline_flush   in   1   1 = load a bubble (redirect in MEM)
//   pipeline_stall   in   1   1 = hold (late result, multiply / divide, memory wait)
//   if_instruction   in  32   fetched instruction
//   if_pc            in  32   its PC
//   if_a_pc, if_b_reg, if_late, if_imm_src   in   its controls (see early_decode)
//   id_*             out      the same for the instruction in ID
//   id_rs1, id_rs2   out  5   second copy of the rs1 / rs2 numbers, only for the
//                             register file addresses
//
// Rising edge: rst -> NOP (addi x0, x0, 0) and PC 0. flush -> bubble: only
// the opcode bits are cleared (opcode 0000000 decodes to nothing: no register
// write, no memory access, no branch); the other bits, the PC and the controls
// keep loading, so the flush (from the redirect) reaches 7 flip-flops only.
// Else if not stall -> load. Reset and flush win over stall.
// =============================================================================
module pr_if_id (
    input  logic        clk,
    input  logic        rst,
    input  logic        pipeline_flush,
    input  logic        pipeline_stall,

    input  logic [31:0] if_instruction,
    input  logic [31:0] if_pc,
    input  logic        if_a_pc,
    input  logic        if_b_reg,
    input  logic        if_late,
    input  logic [2:0]  if_imm_src,

    output logic [31:0] id_instruction,
    output logic [31:0] id_pc,
    output logic        id_a_pc,
    output logic        id_b_reg,
    output logic        id_late,
    output logic [2:0]  id_imm_src,
    output logic [4:0]  id_rs1 /* synthesis syn_preserve=1 */,
    output logic [4:0]  id_rs2 /* synthesis syn_preserve=1 */
);
    localparam logic [31:0] NOP = 32'h0000_0013; // addi x0, x0, 0

    // instruction bits 31:7, PC and controls: reset, then load whenever not stalled
    always_ff @(posedge clk) begin
        if (rst) begin
            id_instruction[31:7] <= NOP[31:7];
            id_pc                <= 32'd0;
            id_a_pc              <= 1'b0;
            id_b_reg             <= 1'b0;
            id_late              <= 1'b0;
            id_imm_src           <= 3'b000;
            id_rs1               <= 5'd0;
            id_rs2               <= 5'd0;
        end else if (!pipeline_stall) begin
            id_instruction[31:7] <= if_instruction[31:7];
            id_pc                <= if_pc;
            id_a_pc              <= if_a_pc;
            id_b_reg             <= if_b_reg;
            id_late              <= if_late;
            id_imm_src           <= if_imm_src;
            id_rs1               <= if_instruction[19:15];
            id_rs2               <= if_instruction[24:20];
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
