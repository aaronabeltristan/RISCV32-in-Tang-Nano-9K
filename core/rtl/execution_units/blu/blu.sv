`timescale 1ns/1ps

// =============================================================================
// Module : blu
// File   : core/rtl/execution_units/blu/blu.sv
// -----------------------------------------------------------------------------
// Branch unit (EX): branch decision, branch / jump target and the link value.
// Combinational; works on the instruction in EX. The operation arrives encoded
// (blu_op from uop_decoder); it is 0 for every other instruction and for a
// bubble, so taken is 0 then.
//
//   branch_comparator  rs1 != rs2, in two halves
//   branch_logic       op + flags -> taken (no funct3 decode)
//   pc_adder x3        pc + imm (branch / JAL target), pc + 4 (link),
//                      rs1 + imm (JALR target before the bit-0 mask)
//   jalr_mask          clears bit 0 of rs1 + imm (spec)
//   target mux         op[3] (JALR) ? JALR target : pc + imm (the select is a
//                      decode bit; only taken depends on the compare)
//
// Ports
//   op            in   4   blu_op (from pr_id_ex): [2:0] see branch_logic, [3] JALR
//   rs1, rs2      in  32   operands a and b from pr_id_ex
//   borrow, lt_same, lt_sign  in 1 each   rs1 < rs2 in three parts, signed or
//                         unsigned (from the ALU, see alu.sv)
//   pc            in  32   PC of the instruction in EX
//   imm           in  32   immediate (B, J or I format)
//   taken         out  1   redirect: branch taken, JAL or JALR (registered in
//                          pr_ex_mem; drives the PC mux and hazard_unit from MEM)
//   target        out 32   redirect target: (rs1 + imm) & ~1 for JALR, else
//                          pc + imm (valid when taken = 1)
//   link          out 32   pc + 4: rd value of JAL / JALR (to pr_ex_mem)
//
// Notes
//   - The blu has its own rs1 + imm adder; the lsu has another one for the
//     data address.
//   - The blu does not use its unit bit: blu_op is already 0 for other units.
//   - link is never forwarded: when JAL / JALR reaches MEM the instructions
//     in IF, ID and EX are always flushed.
// =============================================================================
module blu (
    input  logic [3:0]  op,
    input  logic [31:0] rs1,
    input  logic [31:0] rs2,
    input  logic        borrow,        // less-than of rs1, rs2 in three parts (from the alu)
    input  logic        lt_same,
    input  logic        lt_sign,
    input  logic [31:0] pc,
    input  logic [31:0] imm,

    output logic        taken,
    output logic [31:0] target,
    output logic [31:0] link
);

    logic        ne_lo, ne_hi;     // branch_comparator flags
    logic [31:0] target_pcimm;     // pc + imm
    logic [31:0] jalr_sum;         // rs1 + imm before the bit-0 mask
    logic [31:0] target_jalr;      // (rs1 + imm) & ~1

    // equality of rs1 / rs2; less-than comes from the ALU
    branch_comparator u_branch_comparator (
        .a     (rs1),
        .b     (rs2),
        .ne_lo (ne_lo),
        .ne_hi (ne_hi)
    );

    // branch decision -> taken
    branch_logic u_branch_logic (
        .op    (op[2:0]),
        .ne_lo (ne_lo),
        .ne_hi (ne_hi),
        .borrow  (borrow),
        .lt_same (lt_same),
        .lt_sign (lt_sign),
        .taken (taken)
    );

    pc_adder u_pc_plusimm (        // branch / JAL target
        .A   (pc),
        .B   (imm),
        .out (target_pcimm)
    );

    pc_adder u_pc_plus4 (          // JAL / JALR link value
        .A   (pc),
        .B   (32'd4),
        .out (link)
    );

    pc_adder u_jalr_adder (        // rs1 + imm for JALR
        .A   (rs1),
        .B   (imm),
        .out (jalr_sum)
    );

    jalr_mask u_jalr_mask (        // clear bit 0 (spec)
        .addr   (jalr_sum),
        .target (target_jalr)
    );

    assign target = op[3] ? target_jalr : target_pcimm;   // op[3] = JALR

endmodule
