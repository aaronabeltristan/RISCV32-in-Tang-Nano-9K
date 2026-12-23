`timescale 1ns/1ps

// =============================================================================
// Self-checking testbench: divider against divider_ref (the divider of commit
// ef4d414), side by side with the same inputs. Every clock cycle it compares
// busy and done, and quotient / remainder whenever they are valid (from done
// until the next start). It also checks the result against the / and % operators.
//   test 1  corner operands, every pair
//   test 2  random operands of all sizes, with random gaps between divisions
//   test 3  start held high during the division, as the mdu does
//   test 4  reset at a random cycle of a division, then a normal division
// Run: .\run_sim.ps1 divider_equiv_tb
// =============================================================================
module divider_equiv_tb;
    logic        clk = 1'b0, rst = 1'b1, start = 1'b0;
    logic [31:0] dividend = 32'd0, divisor = 32'd0;
    logic [31:0] q0, r0, q1, r1;
    logic        busy0, done0, busy1, done1;

    int  checks = 0, errors = 0;
    logic valid = 1'b0;                 // results of the last division are valid

    always #5 clk = ~clk;

    divider_ref u_ref (.clk(clk), .rst(rst), .start(start), .dividend(dividend), .divisor(divisor),
                       .quotient(q0), .remainder(r0), .busy(busy0), .done(done0));
    // Differences of the port list: the non-zero byte flags come with the
    // dividend, and the remainder of an early case is the dividend, which the
    // mdu holds until done (here: held, the dividend of the last start).
    logic [31:0] held;
    logic [3:1]  dividend_nz;
    logic        early;
    assign dividend_nz = {|dividend[31:24], |dividend[23:16], |dividend[15:8]};
    always_ff @(posedge clk) if (start && !busy1) held <= dividend;

    divider dut (.clk(clk), .rst(rst), .start(start), .dividend(dividend), .divisor(divisor),
                 .dividend_nz(dividend_nz), .quotient(q1), .remainder(), .early(early),
                 .busy(busy1), .done(done1));
    assign r1 = early ? held : dut.r;

    // ---------- every cycle, just before the edge ----------
    always @(negedge clk) begin
        #4;
        if (done0) valid = 1'b1;
        if (busy0) valid = 1'b0;
        checks++;
        if ({busy0, done0} !== {busy1, done1}) begin
            errors++;
            if (errors < 20) $display("ERROR t=%0t busy/done: ref %b%b, dut %b%b", $time, busy0, done0, busy1, done1);
        end
        if (valid) begin
            checks++;
            if ({q0, r0} !== {q1, r1}) begin
                errors++;
                if (errors < 20) $display("ERROR t=%0t result: ref %h %h, dut %h %h", $time, q0, r0, q1, r1);
            end
        end
    end

    // hold = 1 keeps start high until done, like the mdu
    task automatic run(input logic [31:0] a, b, input logic hold, input int gap);
        int n;
        dividend = a; divisor = b; start = 1'b1;
        @(posedge clk); #1;
        if (!hold) begin start = 1'b0; dividend = $urandom; divisor = $urandom; end
        n = 0;
        while (!done0 && n < 50) begin @(posedge clk); #1; n++; end
        start = 1'b0;
        checks += 2;
        if (q1 !== ((b == 0) ? 32'hFFFF_FFFF : a / b)) begin errors++; $display("ERROR %h / %h: q %h", a, b, q1); end
        if (r1 !== ((b == 0) ? a : a % b))             begin errors++; $display("ERROR %h %% %h: r %h", a, b, r1); end
        repeat (1 + gap) @(posedge clk);
        #1;
    endtask

    logic [31:0] v [0:15];
    function automatic logic [31:0] rnd();
        return $urandom >> $urandom_range(0, 31);
    endfunction

    initial begin
        v[0] = 0; v[1] = 1; v[2] = 2; v[3] = 3; v[4] = 7; v[5] = 32'hFF; v[6] = 32'h100; v[7] = 32'hFFFF;
        v[8] = 32'h1_0000; v[9] = 32'hFF_FFFF; v[10] = 32'h100_0000; v[11] = 32'h7FFF_FFFF;
        v[12] = 32'h8000_0000; v[13] = 32'h8000_0001; v[14] = 32'hFFFF_FFFE; v[15] = 32'hFFFF_FFFF;
        repeat (3) @(posedge clk);
        #1 rst = 1'b0;

        for (int i = 0; i < 16; i++)
            for (int j = 0; j < 16; j++) run(v[i], v[j], 1'b0, 0);
        $display("test 1 done: corner operands");

        repeat (4000) run(rnd(), rnd(), 1'b0, $urandom_range(0, 3));
        $display("test 2 done: random operands");

        repeat (4000) run(rnd(), rnd(), 1'b1, $urandom_range(0, 1));
        $display("test 3 done: start held");

        repeat (1000) begin
            dividend = rnd(); divisor = rnd(); start = 1'b1;
            repeat ($urandom_range(1, 36)) @(posedge clk);
            #1 rst = 1'b1; start = $urandom_range(0, 1);
            @(posedge clk); #1;
            rst = 1'b0; start = 1'b0; valid = 1'b0;
            repeat ($urandom_range(0, 2)) @(posedge clk);
            #1 run(rnd(), rnd(), 1'b1, 0);
        end
        $display("test 4 done: reset during a division");

        if (errors == 0) $display("PASS: %0d checks, 0 errors", checks);
        else             $display("FAIL: %0d errors in %0d checks", errors, checks);
        $finish;
    end
endmodule
