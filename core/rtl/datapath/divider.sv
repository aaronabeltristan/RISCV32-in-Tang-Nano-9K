`timescale 1ns/1ps

// =============================================================================
// Module : divider
// File   : core/rtl/datapath/divider.sv
// -----------------------------------------------------------------------------
// Unsigned 32-bit radix-4 restoring divider with a leading-zero skip. Two
// quotient bits per cycle. Used by the mdu for DIV / DIVU / REM / REMU; the
// mdu passes the magnitudes and fixes the signs.
//
// Start (state IDLE, start = 1), one of three cases:
//   divisor = 0         quotient = all ones, remainder = dividend (the values
//                       RISC-V defines for DIVU / REMU by zero), done next cycle
//   dividend < divisor  quotient = 0, remainder = dividend, done next cycle
//   otherwise           skip the dividend's leading zeros, rounded down to an
//                       even number so the bit pairs stay aligned:
//                       count = (32 - skip) / 2 iterations, then CALC.
//                       3 * divisor is computed here once and kept in dvr3_q.
//
// CALC, one cycle per quotient digit (2 bits):
//   next_r = {r, next 2 dividend bits}
//   d3 = next_r - 3 * divisor   borrow 0  ->  digit 11, r = d3
//   d2 = next_r - 2 * divisor   borrow 0  ->  digit 10, r = d2
//   d1 = next_r - divisor       borrow 0  ->  digit 01, r = d1
//   (all borrow)                          ->  digit 00, r = next_r
// The three subtractions run side by side, one bit wider than next_r; the top
// bit of each difference is its borrow. The largest multiple that fits wins.
// The digit is shifted into q, the dividend register shifts left by 2.
//
// Latency: 1 cycle for the two early cases, 1 + count cycles otherwise,
// 17 at most (dividend with bit 31 or 30 set).
//
// Ports
//   clk        in   1   clock
//   rst        in   1   synchronous reset, active high
//   start      in   1   start a division; sampled in IDLE only, so it must be
//                       low in the cycle where done = 1, or a new one starts
//   dividend   in  32   read in the start cycle only
//   divisor    in  32   read in the start cycle only
//   quotient   out 32   valid from done until the next start
//   remainder  out 32   valid from done until the next start
//   busy       out  1   1 while iterating (CALC)
//   done       out  1   1 for one cycle when quotient / remainder are ready
// =============================================================================
module divider (
    input  logic        clk,
    input  logic        rst,

    input  logic        start,
    input  logic [31:0] dividend,
    input  logic [31:0] divisor,

    output logic [31:0] quotient,
    output logic [31:0] remainder,
    output logic        busy,
    output logic        done
);

    localparam logic IDLE = 1'b0,
                     CALC = 1'b1;

    logic        state;
    logic [5:0]  count;                 // iterations left
    logic [31:0] dvd_q;                 // dividend, shifted left 2 per iteration
    logic [31:0] dvr_q;                 // divisor
    logic [33:0] dvr3_q;                // 3 * divisor
    logic [31:0] q;                     // quotient, one digit shifted in per iteration
    logic [31:0] r;                     // partial remainder (always < divisor)

    assign quotient  = q;
    assign remainder = r;
    assign busy      = (state == CALC);

    // ---------- start: leading zeros of the dividend ----------
    logic [5:0] dvd_lzc;
    logic [5:0] skip;                   // leading zeros rounded down to even

    msb_search u_msb (
        .value          (dividend),
        .digit_position (dvd_lzc),
        .all_zero       ()
    );

    assign skip = dvd_lzc & 6'h3E;

    // ---------- CALC: three subtractions with borrow ----------
    logic [33:0] next_r;                // {r, next 2 dividend bits}
    logic [34:0] d1, d2, d3;            // [34] = borrow

    assign next_r = {r, dvd_q[31:30]};
    assign d1 = {1'b0, next_r} - {3'b000, dvr_q};
    assign d2 = {1'b0, next_r} - {2'b00, dvr_q, 1'b0};
    assign d3 = {1'b0, next_r} - {1'b0, dvr3_q};

    // ---------- control ----------
    always_ff @(posedge clk) begin
        if (rst) begin
            state <= IDLE;
            count <= 6'd0;
            done  <= 1'b0;
        end else begin
            case (state)
                IDLE: begin
                    done <= 1'b0;
                    if (start) begin
                        if ((divisor == 32'd0) || (dividend < divisor)) begin
                            done  <= 1'b1;              // early cases
                        end else begin
                            count <= 6'd16 - {1'b0, skip[5:1]};   // (32 - skip) / 2
                            state <= CALC;
                        end
                    end
                end

                CALC: begin
                    count <= count - 6'd1;
                    if (count == 6'd1) begin
                        done  <= 1'b1;
                        state <= IDLE;
                    end
                end
            endcase
        end
    end

    // ---------- datapath (no reset: always loaded at start before use) ----------
    always_ff @(posedge clk) begin
        case (state)
            IDLE: begin
                if (start) begin
                    if (divisor == 32'd0) begin
                        q <= 32'hFFFF_FFFF;             // divide by zero
                        r <= dividend;
                    end else if (dividend < divisor) begin
                        q <= 32'd0;
                        r <= dividend;
                    end else begin
                        dvd_q  <= dividend << skip;
                        dvr_q  <= divisor;
                        dvr3_q <= {1'b0, divisor, 1'b0} + {2'b00, divisor};
                        q      <= 32'd0;
                        r      <= 32'd0;
                    end
                end
            end

            CALC: begin
                if (!d3[34]) begin
                    r <= d3[31:0];
                    q <= {q[29:0], 2'b11};
                end else if (!d2[34]) begin
                    r <= d2[31:0];
                    q <= {q[29:0], 2'b10};
                end else if (!d1[34]) begin
                    r <= d1[31:0];
                    q <= {q[29:0], 2'b01};
                end else begin
                    r <= next_r[31:0];
                    q <= {q[29:0], 2'b00};
                end
                dvd_q <= dvd_q << 2;
            end
        endcase
    end

endmodule
