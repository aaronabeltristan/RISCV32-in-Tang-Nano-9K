`timescale 1ns/1ps

// =============================================================================
// Module : alu_ctrl
// File   : core/rtl/control_unit/alu_ctrl.sv
// -----------------------------------------------------------------------------
// Decodes alu_op (4-bit encoding from alu_decoder) into alu_ctl, a bundle the
// ALU uses without further decoding. Runs in ID; alu_ctl travels to EX in
// pr_id_ex, so EX picks the ALU result with a short one-hot AND-OR.
//
// Ports
//   alu_op   in   4   0000 ADD, 0001 SUB, 0010 AND, 0011 OR, 0100 XOR, 0101 SLT,
//                     0110 SLTU, 0111 SLL, 1000 SRL, 1001 SRA
//   alu_ctl  out 10   decoded control:
//                       [0] SEL_ARITH  result = A + B or A - B
//                       [1] SEL_LOGIC  result = A & B, A | B or A ^ B
//                       [2] SEL_CMP    result = slt / sltu (0 or 1)
//                       [3] SEL_SLL    result = A << B[4:0]
//                       [4] SEL_SR     result = A >> B[4:0] (logical or arithmetic)
//                       [5] SUB        arithmetic: 1 = subtract
//                       [7:6] LOGIC    logic: 00 AND, 01 OR, 10 XOR
//                       [8] UNSIGNED   compare: 1 = sltu
//                       [9] SRA        shift right: 1 = arithmetic
//
// Bits [4:0] are one-hot; an unused alu_op selects no group (ALU result 0).
// =============================================================================
module alu_ctrl (
    input  logic [3:0] alu_op,      // from alu_decoder
    output logic [9:0] alu_ctl
);
    localparam logic [3:0] ADD  = 4'b0000, SUB  = 4'b0001, AND  = 4'b0010, OR  = 4'b0011,
                           XOR  = 4'b0100, SLT  = 4'b0101, SLTU = 4'b0110,
                           SLL  = 4'b0111, SRL  = 4'b1000, SRA  = 4'b1001;

    always_comb begin
        alu_ctl = 10'd0;
        case (alu_op)
            ADD:  alu_ctl[0] = 1'b1;
            SUB:  begin alu_ctl[0] = 1'b1; alu_ctl[5] = 1'b1; end
            AND:  begin alu_ctl[1] = 1'b1; alu_ctl[7:6] = 2'b00; end
            OR:   begin alu_ctl[1] = 1'b1; alu_ctl[7:6] = 2'b01; end
            XOR:  begin alu_ctl[1] = 1'b1; alu_ctl[7:6] = 2'b10; end
            SLT:  alu_ctl[2] = 1'b1;
            SLTU: begin alu_ctl[2] = 1'b1; alu_ctl[8] = 1'b1; end
            SLL:  alu_ctl[3] = 1'b1;
            SRL:  alu_ctl[4] = 1'b1;
            SRA:  begin alu_ctl[4] = 1'b1; alu_ctl[9] = 1'b1; end
            default: ;                  // unused alu_op: no group selected
        endcase
    end
endmodule
