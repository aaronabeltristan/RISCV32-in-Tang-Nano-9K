`timescale 1ns/1ps

// =============================================================================
// Module : mdu
// File   : core/rtl/execution_units/mdu/mdu.sv
// -----------------------------------------------------------------------------
// Multiply / divide unit of the M extension, next to the ALU. Starts in EX
// from the forwarded rs1 / rs2 (after F1 / F2); its 32-bit result is captured
// in pr_ex_mem (mdu_res) at the end of EX, read in MEM and forwarded from there.
//
//   funct3  instruction  rs1       rs2       result
//   000     MUL          either    either    product[31:0]
//   001     MULH         signed    signed    product[63:32]
//   010     MULHSU       signed    unsigned  product[63:32]
//   011     MULHU        unsigned  unsigned  product[63:32]
//   100     DIV          signed    signed    quotient
//   101     DIVU         unsigned  unsigned  quotient
//   110     REM          signed    signed    remainder (sign of rs1)
//   111     REMU         unsigned  unsigned  remainder
//
// Multiply (funct3[2] = 0): both operands are extended to 33 bits (sign bit
// for a signed operand, 0 for an unsigned one), so one 33 x 33 signed
// multiplier serves all four (one DSP block on the FPGA). The half is picked
// in EX and the 32-bit result is captured in pr_ex_mem.
// One cycle in EX, like any ALU instruction.
//
// Divide (funct3[2] = 1), stays in EX while it runs (busy = 1 holds IF, ID
// and EX, see hazard_unit):
//   setup cycle  a signed operand is negated if it is negative (two's
//                complement: invert, add 1); the magnitudes and the result
//                sign are captured in mag1_q / mag2_q / neg_q
//   start cycle  the divider starts from those registers (radix-4, 2
//                quotient bits per cycle)
//   done cycle   the divider reports done: the selected quotient or remainder
//                is sign-fixed, captured in pr_ex_mem like a product, and
//                the divide moves on to MEM
//
//   cycles in EX   3 when rs2 = 0 or |rs1| < |rs2|; otherwise 7, 11, 15 or
//                  19 (3 + divider count of 4, 8, 12 or 16, set by the
//                  highest non-zero byte of |rs1|); 19 at most
//
// Sign of the result: the quotient is negated when the signs differ (not for
// a divide by zero); the remainder takes the sign of rs1.
// Special cases (RISC-V values, no trap):
//   x / 0        DIV, DIVU: all ones (-1)   REM, REMU: rs1
//                (the divider gives all ones and |rs1|; the quotient is not
//                negated, the remainder takes the sign of rs1 as usual)
//   -2^31 / -1   DIV: -2^31   REM: 0
//                (|-2^31| = 0x8000_0000 unsigned, / 1 = 0x8000_0000, signs
//                equal, so no negation: the result is -2^31 as required)
//
// Ports
//   clk     in   1   clock
//   rst     in   1   synchronous reset, active high
//   valid   in   1   the instruction in EX is an M-extension instruction    EX
//   rs1     in  32   operand A (forwarded rs1, from pr_id_ex)               EX
//   rs2     in  32   operand B (forwarded rs2, from pr_id_ex)               EX
//   funct3  in   3   funct3 of the instruction in EX                        EX
//   busy    out  1   a divide in EX is not finished: hold IF, ID and EX     EX
//   result  out 32   result of the instruction in EX (to pr_ex_mem)         EX
//
// While the divide is in EX, pr_id_ex holds it, so valid and funct3 stay the
// same. rs1 and rs2 may change during the hold (they are forwarded, and the
// producers move on), so the divide reads them only in its setup cycle and
// works from mag1_q / mag2_q / neg_q afterwards.
// The result is forwarded from pr_ex_mem: a dependent instruction right after
// a multiply or divide does not wait.
// =============================================================================
module mdu (
    input  logic        clk,
    input  logic        rst,

    input  logic        valid,
    input  logic [31:0] rs1,
    input  logic [31:0] rs2,
    input  logic [2:0]  funct3,

    output logic        busy,
    output logic [31:0] result
);

    // =====================================================================
    // Multiply (combinational in EX)
    // =====================================================================
    logic               a_signed, b_signed;
    logic signed [32:0] a33, b33;
    logic signed [65:0] product;
    logic        [31:0] mul_res;

    assign a_signed = (funct3[1:0] != 2'b11);               // MUL, MULH, MULHSU
    assign b_signed = ~funct3[1];                           // MUL, MULH

    assign a33 = {a_signed & rs1[31], rs1};
    assign b33 = {b_signed & rs2[31], rs2};

    assign product = a33 * b33;                             // both signed: signed multiply
    assign mul_res = (funct3[1:0] == 2'b00) ? product[31:0] : product[63:32];

    // =====================================================================
    // Divide
    // =====================================================================
    logic        is_div;                // a divide is in EX
    logic        div_signed;            // DIV, REM
    logic        rs1_neg, rs2_neg;      // signed operand is negative
    logic        setup_q;               // the setup cycle of this divide is done
    logic [31:0] mag1_q, mag2_q;        // |rs1|, |rs2| for the divider
    logic        neg_q;                 // negate the selected divider output
    logic        rem_q;                 // REM / REMU: pick the remainder
    logic        div_start, div_done;
    logic [31:0] quotient, remainder;
    logic [31:0] div_sel, div_res;

    assign is_div     = valid & funct3[2];
    assign div_signed = ~funct3[0];
    assign rs1_neg    = div_signed & rs1[31];
    assign rs2_neg    = div_signed & rs2[31];

    // Magnitude: (x ^ {32{neg}}) + neg gives x when neg = 0 and ~x + 1 = -x
    // when neg = 1 (two's complement: invert every bit, then add 1).
    logic [31:0] mag1, mag2;
    assign mag1 = (rs1 ^ {32{rs1_neg}}) + {31'd0, rs1_neg};
    assign mag2 = (rs2 ^ {32{rs2_neg}}) + {31'd0, rs2_neg};

    // setup cycle: magnitudes and result sign into registers next to the divider
    always_ff @(posedge clk) begin
        if (rst) begin
            setup_q <= 1'b0;
        end else if (div_done) begin
            setup_q <= 1'b0;                // this divide leaves EX now
        end else if (is_div) begin
            setup_q <= 1'b1;
        end
    end

    always_ff @(posedge clk) begin
        if (is_div && !setup_q) begin
            mag1_q <= mag1;
            mag2_q <= mag2;
            neg_q  <= funct3[1] ? rs1_neg
                                : ((rs1_neg ^ rs2_neg) & (rs2 != 32'd0));
            rem_q  <= funct3[1];
        end
    end

    // start once the setup is done; the divider samples start only in IDLE,
    // and in the done cycle (IDLE again) start must be low
    assign div_start = is_div & setup_q & ~div_done;
    assign busy      = is_div & ~div_done;

    divider u_divider (
        .clk       (clk),
        .rst       (rst),
        .start     (div_start),
        .dividend  (mag1_q),
        .divisor   (mag2_q),
        .quotient  (quotient),
        .remainder (remainder),
        .busy      (),
        .done      (div_done)
    );

    // sign fix (used in the done cycle)
    assign div_sel = rem_q ? remainder : quotient;
    assign div_res = neg_q ? (32'd0 - div_sel) : div_sel;

    // =====================================================================
    // Result for pr_ex_mem (mdu_res): only the cycle in which the instruction
    // leaves EX matters
    // =====================================================================
    assign result = funct3[2] ? div_res : mul_res;

endmodule
