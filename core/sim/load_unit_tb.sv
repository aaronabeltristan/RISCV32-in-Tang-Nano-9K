`timescale 1ns/1ps
// Self-checking testbench for load_unit.
// Part 1: directed cases on rdata = 0x80FF7F01 (each byte has a different sign bit),
//         every load at every offset with literal expected values, the documented
//         misaligned behaviour, and X for the three non-load funct3 values.
// Part 2: every valid load at every offset with random words, checked against a
//         reference model that shifts the lane down and sign-extends with a signed
//         cast (a different style from the RTL, which replicates the sign bit).
module load_unit_tb;
    logic [2:0]  funct3;
    logic [1:0]  addr_lo;
    logic [31:0] rdata;
    logic [31:0] load_data;

    int errors = 0;
    int checks = 0;
    int seed   = 5;

    localparam logic [2:0] LB = 3'b000, LH = 3'b001, LW = 3'b010, LBU = 3'b100, LHU = 3'b101;

    // load_unit gives the value without its extension bits; they are added here as
    // in the core (pr_mem_wb and WB), so the checks see the complete value.
    logic [31:0] part;
    logic        sign;
    load_unit dut (.funct3(funct3), .addr_lo(addr_lo), .rdata(rdata), .load_data(part), .sign(sign));
    assign load_data = part | {{16{sign & ~funct3[1]}}, {8{sign & (funct3[1:0] == 2'b00)}}, 8'd0};

    // ---------- reference model ----------
    function automatic logic [31:0] ref_load(input logic [2:0] f3, input logic [1:0] lo,
                                             input logic [31:0] w);
        logic [31:0]        down;
        logic signed [7:0]  b_s;
        logic signed [15:0] h_s;
        logic [31:0]        r;
        case (f3)
            LB, LBU: begin
                down = w >> (8 * lo);
                b_s  = down[7:0];
                r    = (f3 == LB) ? 32'($signed(b_s)) : {24'd0, down[7:0]};
            end
            LH, LHU: begin                              // assumes aligned: lo[0] ignored
                down = w >> (16 * lo[1]);
                h_s  = down[15:0];
                r    = (f3 == LH) ? 32'($signed(h_s)) : {16'd0, down[15:0]};
            end
            LW:      r = w;                             // assumes aligned: lo ignored
            default: r = 'x;
        endcase
        return r;
    endfunction

    // ---------- helpers ----------
    task automatic check(input logic [2:0] f3, input logic [1:0] lo, input logic [31:0] w,
                         input logic [31:0] expected, input string name);
        funct3 = f3; addr_lo = lo; rdata = w; #1;
        checks++;
        if (load_data !== expected) begin
            errors++;
            $display("ERROR %-30s f3=%b lo=%0d rdata=%h: load_data=%h, expected %h",
                     name, f3, lo, w, load_data, expected);
        end
    endtask

    task automatic check_x(input logic [2:0] f3, input logic [1:0] lo, input logic [31:0] w);
        funct3 = f3; addr_lo = lo; rdata = w; #1;
        checks++;
        if (load_data !== {32{1'bx}}) begin
            errors++;
            $display("ERROR %-30s f3=%b lo=%0d: load_data=%h, expected all X",
                     "non-load funct3", f3, lo, load_data);
        end
    endtask

    initial begin
        localparam logic [31:0] W = 32'h80FF7F01;   // bytes: 80 FF 7F 01

        $dumpfile("wform/load_unit_tb.vcd");
        $dumpvars(0, load_unit_tb);

        // ---------- 1. Directed cases ----------
        // LB: sign from bit 7 of each lane
        check(LB,  2'd0, W, 32'h00000001, "lb  lane 0 (01, positive)");
        check(LB,  2'd1, W, 32'h0000007F, "lb  lane 1 (7F, positive)");
        check(LB,  2'd2, W, 32'hFFFFFFFF, "lb  lane 2 (FF, negative)");
        check(LB,  2'd3, W, 32'hFFFFFF80, "lb  lane 3 (80, negative)");
        // LBU: same lanes, zero-filled
        check(LBU, 2'd0, W, 32'h00000001, "lbu lane 0");
        check(LBU, 2'd1, W, 32'h0000007F, "lbu lane 1");
        check(LBU, 2'd2, W, 32'h000000FF, "lbu lane 2");
        check(LBU, 2'd3, W, 32'h00000080, "lbu lane 3");
        // LH / LHU: sign from bit 15 of the selected half
        check(LH,  2'd0, W, 32'h00007F01, "lh  low half (positive)");
        check(LH,  2'd2, W, 32'hFFFF80FF, "lh  high half (negative)");
        check(LHU, 2'd0, W, 32'h00007F01, "lhu low half");
        check(LHU, 2'd2, W, 32'h000080FF, "lhu high half");
        // LW
        check(LW,  2'd0, W, 32'h80FF7F01, "lw");
        // documented simplification: misaligned LH/LHU/LW use the aligned position
        check(LH,  2'd1, W, 32'h00007F01, "lh  misaligned -> low half");
        check(LH,  2'd3, W, 32'hFFFF80FF, "lh  misaligned -> high half");
        check(LHU, 2'd3, W, 32'h000080FF, "lhu misaligned -> high half");
        check(LW,  2'd3, W, 32'h80FF7F01, "lw  misaligned -> whole word");
        // non-load funct3: X
        for (int lo = 0; lo <= 3; lo++) begin
            check_x(3'b011, lo[1:0], W);
            check_x(3'b110, lo[1:0], W);
            check_x(3'b111, lo[1:0], W);
        end
        $display("test 1 done: directed cases");

        // ---------- 2. Random words, every valid load and offset ----------
        seed = $urandom(seed);
        for (int k = 0; k < 5; k++) begin
            logic [2:0] f3;
            f3 = (k == 0) ? LB : (k == 1) ? LH : (k == 2) ? LW : (k == 3) ? LBU : LHU;
            for (int lo = 0; lo <= 3; lo++)
                repeat (500) begin
                    logic [31:0] w;
                    w = $urandom;
                    check(f3, lo[1:0], w, ref_load(f3, lo[1:0], w), "random");
                end
        end
        $display("test 2 done: 500 random words per load and offset");

        if (errors == 0) $display("PASS: %0d checks, 0 errors", checks);
        else             $display("FAIL: %0d errors in %0d checks", errors, checks);
        $finish;
    end
endmodule