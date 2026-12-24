`timescale 1ns/1ps

// =============================================================================
// Module : mdu
// File   : core/rtl/execution_units/mdu/mdu.sv
// -----------------------------------------------------------------------------
// Multiply / divide unit of the M extension, next to the ALU. Starts in EX
// from the operands in pr_id_ex; its 32-bit result is captured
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
// multiplier serves all four (one DSP block on the FPGA). Two cycles in EX
// (busy = 1 in the first, like a short divide):
//   setup cycle  the 33-bit operands are captured in a33_q / b33_q
//   done cycle   a33_q * b33_q; the half is picked and the 32-bit result is
//                captured in pr_ex_mem
//
// Divide (funct3[2] = 1), stays in EX while it runs (busy = 1 holds IF, ID
// and EX, see hazard_unit):
//   setup cycle  rs1 / rs2 and their signs are captured, a negative signed
//                operand inverted
//   negate cycle 1 is added to an inverted operand (two's complement), the sign
//                of the result goes into neg_q
//   start cycle  the divider starts from mag1_q / mag2_q (radix-2, 1
//                quotient bit per cycle)
//   done cycle   the divider reports done: the selected quotient or remainder
//                is captured in dres_q
//   sign cycle   dres_q is sign-fixed, captured in pr_ex_mem like a product,
//                and the divide moves on to MEM
//
//   cycles in EX   5 when rs2 = 0 or |rs1| < |rs2|; otherwise 13, 21, 29 or
//                  37 (5 + divider count of 8, 16, 24 or 32, set by the
//                  highest non-zero byte of |rs1|); 37 at most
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
//   go      in   1   1 = it may start in this cycle; 0 on the wrong path     EX
//                    and while the pipeline waits for the memory
//   rs1     in  32   operand A (rs1, from pr_id_ex)                         EX
//   rs2     in  32   operand B (rs2, from pr_id_ex)                         EX
//   funct3  in   3   funct3 of the instruction in EX                        EX
//   busy    out  1   a multiply or divide in EX is not finished: hold IF,   EX
//                    ID and EX (multiply: its setup cycle; divide: until done)
//   last    out  1   last busy cycle: busy is 0 in the next one
//   result  out 32   result of the instruction in EX (to pr_ex_mem)         EX
//
// The operands are read only in the setup cycle; while go = 0 that cycle repeats.
// The result is forwarded from MEM: a dependent instruction right after a
// multiply or divide waits one cycle.
// =============================================================================
module mdu (
    input  logic        clk,
    input  logic        rst,

    input  logic        valid,
    input  logic        go,
    input  logic [31:0] rs1,
    input  logic [31:0] rs2,
    input  logic [2:0]  funct3,

    output logic        busy,
    output logic        last,           // busy is 0 in the next cycle
    output logic [31:0] result
);

    // =====================================================================
    // Multiply: setup cycle registers the operands, done cycle multiplies
    // =====================================================================
    logic               setup_q;        // the setup cycle of this multiply / divide is done
    logic               is_mul;         // a multiply is in EX
    logic               mul_done;       // multiply done cycle
    logic               a_signed, b_signed;
    logic signed [32:0] a33, b33;
    logic signed [32:0] a33_q, b33_q;   // operands, registered in the setup cycle
    logic signed [65:0] product;
    logic        [31:0] mul_res;

    assign is_mul   = valid & ~funct3[2];
    assign mul_done = is_mul & setup_q;

    assign a_signed = (funct3[1:0] != 2'b11);               // MUL, MULH, MULHSU
    assign b_signed = ~funct3[1];                           // MUL, MULH

    assign a33 = {a_signed & rs1[31], rs1};
    assign b33 = {b_signed & rs2[31], rs2};

    always_ff @(posedge clk) begin
        if (is_mul && !setup_q) begin
            a33_q <= a33;
            b33_q <= b33;
        end
    end

    assign product = a33_q * b33_q;                         // both signed: signed multiply
    assign mul_res = (funct3[1:0] == 2'b00) ? product[31:0] : product[63:32];

    // =====================================================================
    // Divide
    // =====================================================================
    logic        is_div;                // a divide is in EX
    logic        div_signed;            // DIV, REM
    logic        rs1_neg_q, rs2_neg_q;  // signed operand is negative
    logic        mag_done_q;            // the negate cycle of this divide is done
    logic [31:0] mag1_q, mag2_q;        // rs1, rs2 after the setup cycle; |rs1|, |rs2| after the negate cycle
    logic [3:1]  nz_q;                  // byte k of |rs1| is not 0
    logic        neg_q;                 // negate the selected divider output
    logic        rem_q;                 // REM / REMU: pick the remainder
    logic        div_start, div_done;
    logic        fin_q;                 // the divider result is in dres_q: sign fix, leave EX
    logic [31:0] dres_q;                // selected divider output, inverted when neg_q
    logic [31:0] quotient, remainder;
    logic [31:0] div_res;

    assign is_div     = valid & funct3[2];
    assign div_signed = ~funct3[0];

    // Two's complement in two steps: a negative operand is captured inverted
    // (setup cycle), then 1 is added (negate cycle).
    logic        rs1_neg, rs2_neg;
    assign rs1_neg = div_signed & rs1[31];
    assign rs2_neg = div_signed & rs2[31];

    // setup_q: first EX cycle done (multiply or divide)
    always_ff @(posedge clk) begin
        if (rst) begin
            setup_q <= 1'b0;
        end else if (fin_q || mul_done) begin
            setup_q <= 1'b0;                // this multiply / divide leaves EX now
        end else if ((is_div || is_mul) && go) begin
            setup_q <= 1'b1;
        end
    end

    always_ff @(posedge clk) begin
        if (is_div && !setup_q) begin           // setup cycle
            mag1_q    <= rs1 ^ {32{rs1_neg}};
            mag2_q    <= rs2 ^ {32{rs2_neg}};
            rs1_neg_q <= rs1_neg;
            rs2_neg_q <= rs2_neg;
            rem_q     <= funct3[1];
        end else if (is_div && !mag_done_q) begin // negate cycle
            // divisor = 0 keeps its sign positive; an inverted -1 is 0 here too, so
            // the sign flag is checked as well
            mag1_q    <= mag1_q + {31'd0, rs1_neg_q};
            // Bytes of the sum that are not 0. The 1 reaches byte k only if all
            // bits below are 1. A byte that wraps to 0 is counted as not 0, but
            // then the byte above it is not 0 either, and only the highest one
            // matters to the divider.
            nz_q[3]   <= (|mag1_q[31:24]) | (rs1_neg_q & (&mag1_q[23:0]));
            nz_q[2]   <= (|mag1_q[23:16]) | (rs1_neg_q & (&mag1_q[15:0]));
            nz_q[1]   <= (|mag1_q[15:8])  | (rs1_neg_q & (&mag1_q[7:0]));
            mag2_q    <= mag2_q + {31'd0, rs2_neg_q};
            neg_q     <= rem_q ? rs1_neg_q
                               : ((rs1_neg_q ^ rs2_neg_q) & ((mag2_q != 32'd0) | rs2_neg_q));
        end
    end

    always_ff @(posedge clk) begin
        if (rst || fin_q) mag_done_q <= 1'b0;   // fin_q: this divide leaves EX now
        else              mag_done_q <= is_div & setup_q;
    end

    // start once the negate cycle is done; the divider samples start only in
    // IDLE, and in the done and sign-fix cycles (IDLE again) start must be low
    assign div_start = is_div & mag_done_q & ~div_done & ~fin_q;
    assign busy      = (is_div & ~fin_q) | (is_mul & ~setup_q);

    assign last      = (is_mul & ~setup_q) | div_done;

    divider u_divider (
        .clk       (clk),
        .rst       (rst),
        .start     (div_start),
        .dividend  (mag1_q),
        .divisor   (mag2_q),
        .dividend_nz (nz_q),
        .quotient  (quotient),
        .remainder (remainder),
        .early     (),
        .busy      (),
        .done      (div_done)
    );

    // done cycle: the selected output goes into dres_q, inverted for a negative
    // result; the sign cycle adds 1 then (two's complement)
    always_ff @(posedge clk) begin
        if (rst) fin_q <= 1'b0;
        else     fin_q <= div_done;
    end

    always_ff @(posedge clk) begin
        dres_q <= (rem_q ? remainder : quotient) ^ {32{neg_q}};
    end

    assign div_res = dres_q + {31'd0, neg_q};

    // =====================================================================
    // Result for pr_ex_mem (mdu_res): only the cycle in which the instruction
    // leaves EX matters
    // =====================================================================
    assign result = funct3[2] ? div_res : mul_res;

endmodule
