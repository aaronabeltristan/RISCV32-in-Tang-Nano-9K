`timescale 1ns/1ps

// =============================================================================
// Module : msb_search
// File   : core/rtl/datapath/msb_search.sv
// -----------------------------------------------------------------------------
// Leading-zero count of a 32-bit value by binary search (used by divider).
// Each stage asks "is the upper half of the remaining bits all zero?" and
// keeps the half that holds the leading 1. The five answers, read from
// stage 1 to stage 5, are the leading-zero count in binary (16, 8, 4, 2, 1).
//
//   stage  bits looked at   sel = 1 when            adds to the count
//   1      value[31:0]      upper 16 bits are 0     16
//   2      16 kept bits     upper 8 bits are 0      8
//   3      8 kept bits      upper 4 bits are 0      4
//   4      4 kept bits      upper 2 bits are 0      2
//   5      2 kept bits      upper bit is 0          1
//
// value = 0 gives digit_position = 31 (every stage selects the lower half);
// all_zero tells that case apart from value = 1.
//
// Ports
//   value           in  32   value to search (the divider passes the dividend)
//   digit_position  out  6   number of leading zeros, 0-31 ([5] is always 0)
//   all_zero        out  1   1 when value = 0
// =============================================================================
module msb_search (
    input  logic [31:0] value,
    output logic [5:0]  digit_position,
    output logic        all_zero
);

    logic        stage1_sel, stage2_sel, stage3_sel, stage4_sel, stage5_sel;
    logic [15:0] stage1_bits;           // the 16 bits that hold the leading 1
    logic [7:0]  stage2_bits;           // the 8 bits of stage1_bits that hold it
    logic [3:0]  stage3_bits;           // the 4 bits of stage2_bits that hold it
    logic [1:0]  stage4_bits;           // the 2 bits of stage3_bits that hold it

    // stage 1: upper or lower 16 bits
    assign stage1_sel  = (value[31:16] == 16'd0);
    assign stage1_bits = stage1_sel ? value[15:0] : value[31:16];

    // stage 2: upper or lower 8 bits of stage 1
    assign stage2_sel  = (stage1_bits[15:8] == 8'd0);
    assign stage2_bits = stage2_sel ? stage1_bits[7:0] : stage1_bits[15:8];

    // stage 3: upper or lower 4 bits of stage 2
    assign stage3_sel  = (stage2_bits[7:4] == 4'd0);
    assign stage3_bits = stage3_sel ? stage2_bits[3:0] : stage2_bits[7:4];

    // stage 4: upper or lower 2 bits of stage 3
    assign stage4_sel  = (stage3_bits[3:2] == 2'd0);
    assign stage4_bits = stage4_sel ? stage3_bits[1:0] : stage3_bits[3:2];

    // stage 5: if bit 1 is 0, the leading 1 is bit 0
    assign stage5_sel  = ~stage4_bits[1];

    // the select lines are the leading-zero count in binary
    assign digit_position = {1'b0, stage1_sel, stage2_sel, stage3_sel, stage4_sel, stage5_sel};
    assign all_zero       = (value == 32'd0);

endmodule
