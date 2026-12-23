`timescale 1ns/1ps

// =============================================================================
// Module : main_memory_tb
// File   : memory/sim/main_memory_tb.sv
// -----------------------------------------------------------------------------
// Checks main_memory (and dpbram) against a model: random byte writes and reads
// on both ports, hold of the instruction word, hold of a byte that is written.
// Reading a word on port A in the cycle it is written on B is avoided.
// =============================================================================
module main_memory_tb;
    localparam int WORDS = 2048;

    logic        clk = 0;
    logic        instr_en;
    logic [31:0] instr_addr, instr_rdata;
    logic [3:0]  data_byte_en;
    logic [31:0] data_addr, data_wdata, data_rdata;

    main_memory #(.WORDS(WORDS)) dut (.*);

    always #5 clk = ~clk;

    logic [31:0] model [0:WORDS-1];
    logic [31:0] exp_a, exp_b;
    int checks = 0, errors = 0;

    task automatic check(input string name, input logic [31:0] got, input logic [31:0] want);
        checks++;
        if (got !== want) begin
            errors++;
            if (errors < 10) $display("%s: got %h, expected %h at %0t", name, got, want, $time);
        end
    endtask

    // drive one cycle, update the model, compare both outputs
    task automatic cycle(input logic en, input logic [31:0] ia, input logic [3:0] be,
                         input logic [31:0] da, input logic [31:0] wd);
        logic [10:0] iw, dw;
        iw = ia[12:2];
        dw = da[12:2];
        @(negedge clk);
        instr_en = en;  instr_addr = ia;
        data_byte_en = be;  data_addr = da;  data_wdata = wd;
        if (en) exp_a = model[iw];
        for (int k = 0; k < 4; k++) begin
            if (be[k]) model[dw][8*k +: 8] = wd[8*k +: 8];
            else       exp_b[8*k +: 8]     = model[dw][8*k +: 8];
        end
        @(posedge clk);
        #1;
        check("instr", instr_rdata, exp_a);
        check("data",  data_rdata,  exp_b);
    endtask

    logic [31:0] ia, da;
    logic [3:0]  be;

    initial begin
        instr_en = 0;  data_byte_en = 0;  instr_addr = 0;  data_addr = 0;  data_wdata = 0;
        // fill through port B (outputs not compared yet)
        for (int i = 0; i < WORDS; i++) begin
            @(negedge clk);
            data_byte_en = 4'b1111;  data_addr = 32'(i) << 2;  data_wdata = $urandom;
            model[i] = data_wdata;
        end
        @(negedge clk);
        data_byte_en = 4'b0000;  data_addr = 0;  instr_en = 1;  instr_addr = 0;
        @(posedge clk);
        #1;
        exp_a = model[0];
        exp_b = model[0];
        check("instr", instr_rdata, exp_a);
        check("data",  data_rdata,  exp_b);

        // every word on both ports
        for (int i = 0; i < WORDS; i++)
            cycle(1'b1, 32'(i) << 2, 4'b0000, 32'(WORDS - 1 - i) << 2, 32'd0);

        // random traffic, half of it in 16 words so that the ports meet often
        for (int i = 0; i < 50000; i++) begin
            ia = $urandom;
            da = $urandom;
            if (i[0]) begin
                ia[12:6] = 7'd0;
                da[12:6] = 7'd0;
            end
            be = ($urandom_range(0, 1) == 1) ? 4'($urandom) : 4'b0000;
            if (be != 0 && ia[12:2] == da[12:2]) ia[2] = ~ia[2];
            cycle($urandom_range(0, 3) != 0, ia, be, da, $urandom);
        end

        if (errors == 0) $display("PASS: %0d checks, 0 errors", checks);
        else             $display("FAIL: %0d errors in %0d checks", errors, checks);
        $finish;
    end
endmodule
