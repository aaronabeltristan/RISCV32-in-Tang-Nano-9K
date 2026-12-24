`timescale 1ns/1ps

// =============================================================================
// Testbench : mdu_div_tb
// File      : core/sim/mdu_div_tb.sv
// -----------------------------------------------------------------------------
// Directed DIV / DIVU / REM / REMU through the mdu (and its divider) across the
// byte boundaries of the byte-aligned skip, back to back like the pipeline
// (valid stays 1, a new divide starts the cycle after the previous one ends).
// Every dividend in DVD is divided by every divisor in DVR with all four
// funct3 values, then dividends around +/- powers of two, then RANDOM_N random
// pairs. Checks:
//   result      against a reference model of the RISC-V M rules
//   cycles      cycles in EX = 5 when rs2 = 0 or |rs1| < |rs2|, otherwise
//               5 + count, count = 32 / 24 / 16 / 8 from the top non-zero byte
//               of |rs1|  (so 37, 29, 21 or 13): setup, negate and start
//               cycles, the divider, then the sign cycle
// Run: .\run_sim.ps1 mdu_div_tb
// =============================================================================
module mdu_div_tb;

    localparam int RANDOM_N = 4000;

    logic        clk = 1'b0;
    logic        rst = 1'b1;
    logic        valid = 1'b0;
    logic [31:0] rs1 = 32'd0, rs2 = 32'd0;
    logic [2:0]  funct3 = 3'b100;
    logic        busy;
    logic [31:0] result;

    int checks = 0, errors = 0;

    always #5 clk = ~clk;

    mdu dut (
        .clk(clk), .rst(rst), .valid(valid), .go(1'b1),
        .rs1(rs1), .rs2(rs2), .funct3(funct3),
        .busy(busy), .result(result)
    );

    // directed values (functions, not array literals: iverilog cannot assign
    // a whole unpacked array)
    localparam int N_DVD = 15, N_DVR = 11;

    function automatic logic [31:0] dvd_val(input int i);
        case (i)
            0: return 32'h0;          1: return 32'h1;          2: return 32'h7F;
            3: return 32'h80;         4: return 32'hFF;         5: return 32'h100;
            6: return 32'h7FFF;       7: return 32'hFFFF;       8: return 32'h1_0000;
            9: return 32'h7F_FFFF;   10: return 32'hFF_FFFF;   11: return 32'h100_0000;
           12: return 32'h7FFF_FFFF; 13: return 32'h8000_0000; default: return 32'hFFFF_FFFF;
        endcase
    endfunction

    function automatic logic [31:0] dvr_val(input int i);
        case (i)
            0: return 32'h0;          1: return 32'h1;          2: return 32'h2;
            3: return 32'h3;          4: return 32'h7;          5: return 32'hFF;
            6: return 32'h100;        7: return 32'hFFFF;       8: return 32'h7FFF_FFFF;
            9: return 32'h8000_0000;  default: return 32'hFFFF_FFFF;
        endcase
    endfunction

    // funct3 4..7 = DIV, DIVU, REM, REMU
    function automatic logic [2:0] f3_val(input int k);
        return 3'b100 | k[1:0];
    endfunction

    // ---------- reference ----------
    function automatic logic [31:0] ref_result(input logic [2:0] f3,
                                               input logic [31:0] a, b);
        logic [31:0] ma, mb, q, r;
        logic        na, nb;
        case (f3)
            3'b101: return (b == 0) ? 32'hFFFF_FFFF : a / b;
            3'b111: return (b == 0) ? a : a % b;
            default: begin
                na = a[31]; nb = b[31];
                ma = na ? -a : a;  mb = nb ? -b : b;
                if (b == 0) return (f3 == 3'b100) ? 32'hFFFF_FFFF : a;
                q = ma / mb;  r = ma % mb;
                if (f3 == 3'b100) return (na ^ nb) ? -q : q;   // -2^31 / -1 gives -2^31
                return na ? -r : r;
            end
        endcase
    endfunction

    function automatic int ref_cycles(input logic [2:0] f3, input logic [31:0] a, b);
        logic [31:0] ma, mb;
        ma = (!f3[0] && a[31]) ? -a : a;
        mb = (!f3[0] && b[31]) ? -b : b;
        if (b == 0 || ma < mb)   return 5;
        if (ma[31:24] != 0)      return 37;
        if (ma[23:16] != 0)      return 29;
        if (ma[15:8]  != 0)      return 21;
        return 13;
    endfunction

    // ---------- one divide, back to back ----------
    task automatic run_div(input logic [2:0] f3, input logic [31:0] a, b);
        int cyc;
        logic [31:0] exp_r;
        int exp_c;
        funct3 = f3; rs1 = a; rs2 = b; valid = 1'b1;
        exp_r = ref_result(f3, a, b);
        exp_c = ref_cycles(f3, a, b);
        cyc = 1;
        #1;
        while (busy && cyc <= 40) begin
            @(posedge clk); #1;
            // the pipeline does not hold rs1 / rs2 during a divide: scramble them
            rs1 = ~a; rs2 = a ^ b;
            cyc++;
        end
        if (busy) begin
            $display("ERROR f3=%b %h / %h: no done after 40 cycles", f3, a, b);
            errors++;
        end
        checks += 2;
        if (result !== exp_r) begin
            errors++;
            $display("ERROR f3=%b rs1=%h rs2=%h: result %h, expected %h", f3, a, b, result, exp_r);
        end
        if (cyc != exp_c) begin
            errors++;
            $display("ERROR f3=%b rs1=%h rs2=%h: %0d cycles in EX, expected %0d", f3, a, b, cyc, exp_c);
        end
        @(posedge clk); #1;                     // the divide leaves EX on this edge
    endtask

    initial begin
        logic [31:0] a, b;
        repeat (2) @(posedge clk);
        #1 rst = 1'b0;

        for (int i = 0; i < N_DVD; i++)
            for (int j = 0; j < N_DVR; j++)
                for (int k = 0; k < 4; k++)
                    run_div(f3_val(k), dvd_val(i), dvr_val(j));

        // magnitudes around powers of two, both signs: the +1 of the negate can
        // carry into a byte that was 0, which the byte skip must see
        for (int i = 0; i < 32; i++)
            for (int j = -2; j <= 2; j++)
                for (int k = 0; k < 4; k++) begin
                    run_div(f3_val(k),  (32'd1 << i) + j, 32'd1);
                    run_div(f3_val(k), -(32'd1 << i) + j, 32'd1);
                    run_div(f3_val(k), -(32'd1 << i) + j, 32'd7);
                end

        repeat (RANDOM_N) begin
            a = $urandom >> ($urandom % 32);
            b = $urandom >> ($urandom % 32);
            if ($urandom % 2) a = -a;
            if ($urandom % 2) b = -b;
            run_div(f3_val($urandom % 4), a, b);
        end

        $display("mdu_div_tb: %0d checks, %0d errors", checks, errors);
        if (errors == 0) $display("PASS"); else $display("FAIL");
        $finish;
    end

endmodule
