`timescale 1ns/1ps
// Self-checking testbench for store_unit.
// Part 1: directed cases with literal expected values (every SB lane, both SH halves,
//         SW, the documented misaligned behaviour, write disabled, invalid funct3).
// Part 2: every mem_write / funct3 / addr_lo combination with random data, checked
//         against a reference model that SHIFTS the data into place and builds the
//         enables with a loop (a different style from the RTL, which replicates).
// Only the enabled byte lanes of wdata are compared; disabled lanes are don't-care.
module store_unit_tb;
    logic        mem_write;
    logic [2:0]  funct3;
    logic [1:0]  addr_lo;
    logic [31:0] store_data;
    logic [31:0] wdata;
    logic [3:0]  byte_en;

    int errors = 0;
    int checks = 0;
    int seed   = 7;

    localparam logic [2:0] SB = 3'b000, SH = 3'b001, SW = 3'b010;

    store_unit dut (.*);

    // ---------- reference model: returns {byte_en, data} ----------
    function automatic logic [35:0] ref_store(input logic we, input logic [2:0] f3,
                                              input logic [1:0] lo, input logic [31:0] d);
        logic [3:0]  be;
        logic [31:0] data;
        be   = 4'b0000;
        data = 32'd0;
        if (we) begin
            case (f3)
                SB: begin
                    for (int k = 0; k < 4; k++) be[k] = (k == lo);
                    data = {24'd0, d[7:0]} << (8 * lo);
                end
                SH: begin                                   // assumes aligned: lo[0] ignored
                    for (int k = 0; k < 4; k++) be[k] = ((k / 2) == lo[1]);
                    data = {16'd0, d[15:0]} << (16 * lo[1]);
                end
                SW: begin                                   // assumes aligned: lo ignored
                    be   = 4'b1111;
                    data = d;
                end
                default: ;                                  // not a store: nothing written
            endcase
        end
        return {be, data};
    endfunction

    // ---------- helper ----------
    task automatic check(input logic we, input logic [2:0] f3, input logic [1:0] lo,
                         input logic [31:0] d, input logic [3:0] exp_be,
                         input logic [31:0] exp_data, input string name);
        logic [31:0] mask;
        mem_write = we; funct3 = f3; addr_lo = lo; store_data = d; #1;
        mask = {{8{exp_be[3]}}, {8{exp_be[2]}}, {8{exp_be[1]}}, {8{exp_be[0]}}};
        checks += 2;
        if (byte_en !== exp_be) begin
            errors++;
            $display("ERROR %-34s we=%b f3=%b lo=%0d d=%h: byte_en=%b, expected %b",
                     name, we, f3, lo, d, byte_en, exp_be);
        end
        if ((wdata & mask) !== (exp_data & mask)) begin
            errors++;
            $display("ERROR %-34s we=%b f3=%b lo=%0d d=%h: wdata=%h, expected %h (mask %h)",
                     name, we, f3, lo, d, wdata, exp_data, mask);
        end
    endtask

    initial begin
        logic [35:0] r;

        $dumpfile("wform/store_unit_tb.vcd");
        $dumpvars(0, store_unit_tb);

        // ---------- 1. Directed cases ----------
        // SB: one lane per offset
        check(1, SB, 2'd0, 32'h123456AB, 4'b0001, 32'h000000AB, "sb lane 0");
        check(1, SB, 2'd1, 32'h123456AB, 4'b0010, 32'h0000AB00, "sb lane 1");
        check(1, SB, 2'd2, 32'h123456AB, 4'b0100, 32'h00AB0000, "sb lane 2");
        check(1, SB, 2'd3, 32'h123456AB, 4'b1000, 32'hAB000000, "sb lane 3");
        // SH: low and high half
        check(1, SH, 2'd0, 32'h1234BEEF, 4'b0011, 32'h0000BEEF, "sh low half");
        check(1, SH, 2'd2, 32'h1234BEEF, 4'b1100, 32'hBEEF0000, "sh high half");
        // SW
        check(1, SW, 2'd0, 32'hDEADBEEF, 4'b1111, 32'hDEADBEEF, "sw");
        // documented simplification: misaligned SH/SW use the aligned position
        check(1, SH, 2'd1, 32'h1234BEEF, 4'b0011, 32'h0000BEEF, "sh misaligned -> low half");
        check(1, SH, 2'd3, 32'h1234BEEF, 4'b1100, 32'hBEEF0000, "sh misaligned -> high half");
        check(1, SW, 2'd3, 32'hDEADBEEF, 4'b1111, 32'hDEADBEEF, "sw misaligned -> whole word");
        // write disabled: nothing written, whatever funct3 says
        check(0, SW, 2'd0, 32'hFFFFFFFF, 4'b0000, 32'h00000000, "mem_write=0 sw");
        check(0, SB, 2'd2, 32'hFFFFFFFF, 4'b0000, 32'h00000000, "mem_write=0 sb");
        // invalid store sizes: nothing written
        for (int f = 3; f <= 7; f++)
            check(1, f[2:0], 2'd0, 32'hFFFFFFFF, 4'b0000, 32'h00000000, "invalid funct3");
        $display("test 1 done: directed cases");

        // ---------- 2. Every combination, random data ----------
        seed = $urandom(seed);
        for (int we = 0; we <= 1; we++)
            for (int f = 0; f <= 7; f++)
                for (int lo = 0; lo <= 3; lo++)
                    repeat (200) begin
                        logic [31:0] d;
                        d = $urandom;
                        r = ref_store(we[0], f[2:0], lo[1:0], d);
                        check(we[0], f[2:0], lo[1:0], d, r[35:32], r[31:0], "random");
                    end
        $display("test 2 done: 200 random cases per mem_write/funct3/addr_lo");

        if (errors == 0) $display("PASS: %0d checks, 0 errors", checks);
        else             $display("FAIL: %0d errors in %0d checks", errors, checks);
        $finish;
    end
endmodule