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
//   id_rd, ex_rd, mem_rd   in  5   destination registers now in ID, EX, MEM
//   id_ok, ex_ok, mem_ok   in  1   that instruction writes a register other than x0
//   ex_busy          in   1   the instruction in EX stays there (multiply, divide)
//   rs1_ex, rs2_ex   out  1   operand a / b of ID is a register that the
//                             instruction in EX writes
//   rs1_mem, rs2_mem out  1   ... in MEM
//   rs1_wb, rs2_wb   out  1   ... in WB
//   rs1_use, rs2_use out  1   operand a / b of ID is a register other than x0
//   a_pc             out  1   operand a is the PC (AUIPC)
//   b_reg            out  1   operand b is rs2 (0: immediate)
//   late             out  1   the result of ID cannot be used by the next instruction
//                             without a stall: all but add, sub, logic, LUI, AUIPC
//   imm_src          out  3   immediate format (see imm_generator)
//   rf_rs1, rf_rs2   out  5   second copy of the rs1 / rs2 numbers, only for the
//                             register file addresses
//
// The register numbers are compared one stage early, in IF, against the stages
// one position younger: when the fetched instruction reaches ID, the
// instruction now in ID is in EX, and so on. During a stall the instruction in
// ID stays and the older ones move on, so the flags move along instead:
//   late result  EX -> MEM -> WB, a bubble enters EX
//   ex_busy      EX stays, a bubble enters MEM, MEM -> WB
// Operand a is a register for every opcode but AUIPC and LUI, operand b for R-type,
// store and branch. The operand kinds and imm_src follow the opcode only; they mean
// nothing for an instruction that does not use the operand.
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

    input  logic [4:0]  id_rd,
    input  logic [4:0]  ex_rd,
    input  logic [4:0]  mem_rd,
    input  logic        id_ok,
    input  logic        ex_ok,
    input  logic        mem_ok,
    input  logic        ex_busy,
    output logic        late,
    output logic        a_pc,
    output logic        b_reg,
    output logic [2:0]  imm_src,
    output logic [4:0]  rf_rs1 /* synthesis syn_preserve=1 */,
    output logic [4:0]  rf_rs2 /* synthesis syn_preserve=1 */,
    output logic        rs1_ex,
    output logic        rs2_ex,
    output logic        rs1_mem,
    output logic        rs2_mem,
    output logic        rs1_wb,
    output logic        rs2_wb,
    output logic        rs1_use,
    output logic        rs2_use
);
    localparam logic [31:0] NOP = 32'h0000_0013; // addi x0, x0, 0

    // instruction bits 31:7 and PC: reset, then load whenever not stalled
    always_ff @(posedge clk) begin
        if (rst) begin
            id_instruction[31:7] <= NOP[31:7];
            id_pc                <= 32'd0;
        end else if (!pipeline_stall) begin
            id_instruction[31:7] <= if_instruction[31:7];
            id_pc                <= if_pc;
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

    // register number compares (see header)
    logic [4:0] if_rs1, if_rs2;
    assign if_rs1 = if_instruction[19:15];
    assign if_rs2 = if_instruction[24:20];

    // operand kinds from the opcode: LUI 0110111 and AUIPC 0010111 are the only
    // ones with bits [4:2] = 101; rs2 is an operand of R 0110011, store 0100011
    // and branch 1100011: bit 5 = 1, bit 2 = 0
    logic if_a_reg, if_b_reg;
    assign if_a_reg = (if_instruction[4:2] != 3'b101);
    assign if_b_reg = if_instruction[5] & ~if_instruction[2];

    // late: an ALU instruction (R 01100 or I 00100 in [6:2]) is early unless it is
    // an M instruction, a shift (funct3 x01) or slt / sltu (funct3 01x)
    logic if_alu, if_early_f3, if_early;
    assign if_alu      = ~if_instruction[6] & if_instruction[4] & (if_instruction[3:2] == 2'b00);
    assign if_early_f3 = (if_instruction[13:12] != 2'b01) & (if_instruction[14:13] != 2'b01)
                       & ~(if_instruction[5] & if_instruction[25]);
    assign if_early    = if_a_reg ? (if_alu & if_early_f3) : 1'b1;      // LUI, AUIPC: early

    always_ff @(posedge clk) begin
        if (rst) begin
            {rs1_ex, rs1_mem, rs1_wb, rs1_use} <= 4'b0000;
            {rs2_ex, rs2_mem, rs2_wb, rs2_use} <= 4'b0000;
        end else if (pipeline_stall) begin
            rs1_ex  <= rs1_ex &  ex_busy;
            rs1_mem <= rs1_ex & ~ex_busy;
            rs1_wb  <= rs1_mem;
            rs2_ex  <= rs2_ex &  ex_busy;
            rs2_mem <= rs2_ex & ~ex_busy;
            rs2_wb  <= rs2_mem;
        end else begin
            rs1_ex  <= (if_rs1 == id_rd)  & id_ok & if_a_reg;
            rs1_mem <= (if_rs1 == ex_rd)  & ex_ok & if_a_reg;
            rs1_wb  <= (if_rs1 == mem_rd) & mem_ok & if_a_reg;
            rs1_use <= (if_rs1 != 5'd0) & if_a_reg;
            rs2_ex  <= (if_rs2 == id_rd)  & id_ok & if_b_reg;
            rs2_mem <= (if_rs2 == ex_rd)  & ex_ok & if_b_reg;
            rs2_wb  <= (if_rs2 == mem_rd) & mem_ok & if_b_reg;
            rs2_use <= (if_rs2 != 5'd0) & if_b_reg;
        end
    end

    always_ff @(posedge clk) begin
        if (rst) begin
            {a_pc, b_reg} <= 2'b00;
            late    <= 1'b0;
            imm_src <= 3'b000;
            rf_rs1  <= 5'd0;
            rf_rs2  <= 5'd0;
        end else if (!pipeline_stall) begin
            a_pc  <= ~if_a_reg & ~if_instruction[5];
            b_reg <= if_b_reg;
            late  <= ~if_early;
            case (if_instruction[6:2])
                5'b01000:           imm_src <= 3'b001;     // S: store
                5'b11000:           imm_src <= 3'b010;     // B: branch
                5'b11011:           imm_src <= 3'b011;     // J: JAL
                5'b01101, 5'b00101: imm_src <= 3'b100;     // U: LUI, AUIPC
                default:            imm_src <= 3'b000;     // I
            endcase
            rf_rs1 <= if_rs1;
            rf_rs2 <= if_rs2;
        end
    end
endmodule
