`timescale 1ns/1ps

// =============================================================================
// Module : divider
// File   : core/rtl/execution_units/mdu/divider.sv
// -----------------------------------------------------------------------------
// Unsigned 32-bit radix-2 restoring divider with a byte-aligned skip of the
// dividend's leading zero bytes. One quotient bit per cycle. Used by the mdu
// for DIV / DIVU / REM / REMU; the mdu passes the magnitudes and fixes the
// signs.
//
// Start (state IDLE, start = 1), one of three cases:
//   divisor = 0         quotient = all ones, remainder = dividend (the values
//                       RISC-V defines for DIVU / REMU by zero), done next cycle
//   dividend < divisor  quotient = 0, remainder = dividend, done next cycle
//   otherwise           skip the dividend's leading zero bytes (0, 8, 16 or
//                       24 bits): count = 32 - skip = 32, 24, 16 or 8
//                       iterations, then CALC.
//
// Every start loads all data registers in the same way: dvd_q, dvr_q, count,
// and r = dividend. Which case it is decides only state and done. The first two
// cases stay in IDLE, where dvd_q, dvr_q and count are not used and r already
// is the remainder. first_q makes the first CALC iteration use 0 instead of r.
//
// Byte skip: the highest non-zero byte of the dividend picks the shift and
// the iteration count:
//   dividend[31:24]  [23:16]  [15:8]   skip_sel  skip  dvd_norm            count
//   not 0            -        -        0         0     dividend            32
//   0                not 0    -        1         8     dividend << 8       24
//   0                0        not 0    2         16    dividend << 16      16
//   0                0        0        3         24    dividend << 24      8
// A dividend that is not 0 is never shifted past its leading 1. Up to 7
// leading zero bits inside the kept top byte are iterated over as 0 bits
// (at most 7 extra cycles compared with skipping exact bits).
//
// CALC, one cycle per quotient bit:
//   next_r = {r, next dividend bit}, with 0 for r in the first iteration
//   d1 = next_r - divisor       borrow 0  ->  bit 1, r = d1
//                               borrow 1  ->  bit 0, r = next_r
// One subtraction, one bit wider than next_r; its top bit is the borrow.
// The bit is shifted into q, the dividend register shifts left by 1.
//
// Latency: 1 cycle for the two early cases, 1 + count cycles otherwise:
// 9, 17, 25 or 33 (dividend top byte in [7:0], [15:8], [23:16], [31:24]),
// 33 at most.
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
    logic [31:0] dvd_q;                 // dividend, shifted left 1 per iteration
    logic [31:0] dvr_q;                 // divisor
    logic [31:0] q;                     // quotient, one bit shifted in per iteration
    logic [31:0] r;                     // partial remainder (< divisor after the first iteration)
    logic        first_q;               // first CALC iteration: r still holds the dividend

    assign quotient  = q;
    assign remainder = r;
    assign busy      = (state == CALC);

    // ---------- start: byte-aligned skip of the dividend's leading zero bytes ----------
    logic        nz3, nz2, nz1;         // dividend byte 3 / 2 / 1 is not 0
    logic [1:0]  skip_sel;              // leading zero bytes to skip (0-3)
    logic [31:0] dvd_norm;              // dividend << (8 * skip_sel)
    logic [5:0]  init_count;            // 32 - 8 * skip_sel

    assign nz3 = |dividend[31:24];
    assign nz2 = |dividend[23:16];
    assign nz1 = |dividend[15:8];

    assign skip_sel[1] = ~nz3 & ~nz2;
    assign skip_sel[0] = ~nz3 & (nz2 | ~nz1);

    // 4-way select by skip_sel (written with assign: iverilog does not support
    // constant part-selects inside always_comb)
    assign dvd_norm   = (skip_sel == 2'd0) ? dividend
                      : (skip_sel == 2'd1) ? {dividend[23:0], 8'd0}
                      : (skip_sel == 2'd2) ? {dividend[15:0], 16'd0}
                      :                      {dividend[7:0], 24'd0};

    assign init_count = (skip_sel == 2'd0) ? 6'd32
                      : (skip_sel == 2'd1) ? 6'd24
                      : (skip_sel == 2'd2) ? 6'd16
                      :                      6'd8;

    // ---------- CALC: one subtraction with borrow ----------
    logic [31:0] calc_r;                // partial remainder of this iteration
    logic [32:0] next_r;                // {calc_r, next dividend bit}
    logic [33:0] d1;                    // [33] = borrow

    assign calc_r = first_q ? 32'd0 : r;
    assign next_r = {calc_r, dvd_q[31]};
    assign d1 = {1'b0, next_r} - {2'b00, dvr_q};

    // ---------- control ----------
    always_ff @(posedge clk) begin
        if (rst) begin
            state   <= IDLE;
            count   <= 6'd0;
            done    <= 1'b0;
            first_q <= 1'b0;
        end else begin
            first_q <= (state == IDLE) && start;    // 1 only in the cycle after a start
            case (state)
                IDLE: begin
                    done <= 1'b0;
                    if (start) begin
                        count <= init_count;            // 32, 24, 16 or 8 (used in CALC only)
                        if ((divisor == 32'd0) || (dividend < divisor)) begin
                            done  <= 1'b1;              // early cases
                        end else begin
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
                    dvd_q <= dvd_norm;
                    dvr_q <= divisor;
                    r     <= dividend;                  // remainder of the early cases; see first_q
                    if (divisor == 32'd0) begin
                        q <= 32'hFFFF_FFFF;             // divide by zero
                    end else begin
                        q <= 32'd0;
                    end
                end
            end

            CALC: begin
                if (!d1[33]) begin
                    r <= d1[31:0];
                    q <= {q[30:0], 1'b1};
                end else begin
                    r <= next_r[31:0];
                    q <= {q[30:0], 1'b0};
                end
                dvd_q <= dvd_q << 1;
            end
        endcase
    end

endmodule
