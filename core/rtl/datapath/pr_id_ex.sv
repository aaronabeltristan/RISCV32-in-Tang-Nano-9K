`timescale 1ns/1ps

// =============================================================================
// Module : pr_id_ex
// File   : core/rtl/datapath/pr_id_ex.sv
// -----------------------------------------------------------------------------
// Pipeline register between ID and EX: the data for EX, the micro-op (unit
// and operation of each unit) and the write-back controls decoded in ID.
//
// Ports (each id_<x> input has an ex_<x> output)
//   clk              in   1   clock
//   rst              in   1   synchronous reset, active high
//   pipeline_flush   in   1   1 = load a bubble (redirect or load-use)
//   pipeline_stall   in   1   1 = hold (multiply / divide in EX, or memory wait)
//   instruction      32   rd = [11:7] is used in EX / MEM / WB; the rest is kept
//                         for the simulation view (unread bits are removed
//                         by synthesis)
//   pc               32   for PC + imm and PC + 4
//   imm32            32   immediate: lsu / blu adders, PC + imm
//   a                32   final operand a: rs1 (after forwarding, see
//                         operand_mux), or PC (AUIPC), or 0 (LUI)
//   b                32   final operand b: rs2 (after forwarding), or imm
//                         (I-type, LUI, AUIPC)
//   alu_op           10   decoded ALU control, see alu_ctrl.sv
//   lsu_op            4   {store, unsigned, size[1:0]}
//   mdu_op            3   mdu operation (funct3)
//   unit              5   one-hot execution unit: bit 0 alu, 1 blu, 2 lsu,
//                         3 mdu, 4 reserved
//   blu_op            4   branch / jump operation (see uop_decoder)
//   reg_write         1   write rd (in WB)
//   result_src        2   00 ALU, 01 load, 10 PC + 4, 11 MDU
//
// Rising edge: rst -> everything reset (instruction NOP, data 0, controls 0).
// flush -> bubble: only the fields that cause an effect are cleared (unit,
// which gates the lsu strobes and starts the mdu; blu_op, which drives taken
// directly; reg_write; result_src) plus the opcode bits of the instruction
// (opcode 0000000 decodes to nothing and is never mistaken for ECALL); the
// data fields and alu_op / lsu_op / mdu_op keep loading, their values
// are not used by a bubble. This keeps the flush (redirect or load-use) on
// 21 flip-flops instead of all of them. Else if not stall -> load.
// =============================================================================
module pr_id_ex (
    input  logic        clk,
    input  logic        rst,
    input  logic        pipeline_flush,
    input  logic        pipeline_stall,

    // data
    input  logic [31:0] id_instruction,
    input  logic [31:0] id_pc,
    input  logic [31:0] id_imm32,
    input  logic [31:0] id_a,           // final operands, forwarding included
    input  logic [31:0] id_b,
    input  logic [9:0]  id_alu_op,      // unit operations (used only with their unit bit)
    input  logic [3:0]  id_lsu_op,
    input  logic [2:0]  id_mdu_op,
    output logic [31:0] ex_instruction,
    output logic [31:0] ex_pc,
    output logic [31:0] ex_imm32,
    output logic [31:0] ex_a,
    output logic [31:0] ex_b,
    output logic [9:0]  ex_alu_op,
    output logic        ex_sh_left /* synthesis syn_preserve=1 */,  // second copy of ex_alu_op[3], for the shifter
    output logic [3:0]  ex_lsu_op,
    output logic [2:0]  ex_mdu_op,

    // effect controls (decoded in ID; cleared by a bubble)
    input  logic [4:0]  id_unit,
    input  logic [3:0]  id_blu_op,
    input  logic        id_reg_write,
    input  logic [1:0]  id_result_src,
    input  logic        id_fwd_ok,        // writes a register other than x0
    input  logic        id_late_ok,       // the same, and the result is late (load or shift)
    output logic [4:0]  ex_unit,
    output logic [3:0]  ex_blu_op,
    output logic        ex_reg_write,
    output logic [1:0]  ex_result_src,
    output logic        ex_fwd_ok,
    output logic        ex_late_ok
);
    localparam logic [31:0] NOP = 32'h0000_0013; // addi x0, x0, 0

    // Data fields: reset, then load whenever not stalled. They do not look at
    // the flush (a bubble's data is never used), so the flush does not reach
    // their reset or enable pins.
    always_ff @(posedge clk) begin
        if (rst) begin
            ex_instruction[31:7] <= NOP[31:7];
            ex_pc                <= 32'd0;
            ex_imm32             <= 32'd0;
            ex_a                 <= 32'd0;
            ex_b                 <= 32'd0;
            ex_alu_op            <= 10'd0;
            ex_sh_left           <= 1'b0;
            ex_lsu_op            <= 4'd0;
            ex_mdu_op            <= 3'd0;
        end else if (!pipeline_stall) begin
            ex_instruction[31:7] <= id_instruction[31:7];
            ex_pc                <= id_pc;
            ex_imm32             <= id_imm32;
            ex_a                 <= id_a;
            ex_b                 <= id_b;
            ex_alu_op            <= id_alu_op;
            ex_sh_left           <= id_alu_op[3];
            ex_lsu_op            <= id_lsu_op;
            ex_mdu_op            <= id_mdu_op;
        end
    end

    // Effect fields: a bubble (rst or flush) clears them: no unit (no memory
    // access, no mdu start), no branch or jump, no register write; the opcode
    // becomes 0000000 (decodes to nothing, never ECALL).
    always_ff @(posedge clk) begin
        if (rst) begin
            ex_instruction[6:0]  <= NOP[6:0];
            ex_unit              <= 5'd0;
            ex_blu_op            <= 4'd0;
            ex_reg_write         <= 1'b0;
            ex_result_src        <= 2'b00;
            ex_fwd_ok            <= 1'b0;
            ex_late_ok           <= 1'b0;
        end else if (pipeline_flush) begin
            ex_instruction[6:0]  <= 7'd0;
            ex_unit              <= 5'd0;
            ex_blu_op            <= 4'd0;
            ex_reg_write         <= 1'b0;
            ex_result_src        <= 2'b00;
            ex_fwd_ok            <= 1'b0;
            ex_late_ok           <= 1'b0;
        end else if (!pipeline_stall) begin
            ex_instruction[6:0]  <= id_instruction[6:0];
            ex_unit              <= id_unit;
            ex_blu_op            <= id_blu_op;
            ex_reg_write         <= id_reg_write;
            ex_result_src        <= id_result_src;
            ex_fwd_ok            <= id_fwd_ok;
            ex_late_ok           <= id_late_ok;
        end
    end
endmodule
