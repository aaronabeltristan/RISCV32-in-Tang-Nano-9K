`timescale 1ns/1ps
// Self-checking testbench for regfile.
// A plain array (ref_regs) is the reference model: every write goes to both
// the DUT and the model, and every read is compared against the model.
module regfile_tb;
    logic        clk = 0;
    logic        reg_write;
    logic [4:0]  rd, rs1, rs2;
    logic [31:0] wdata, rdata1, rdata2;

    logic [31:0] ref_regs [0:31];   // reference model
    int errors = 0;
    int seed = 42;
    int checks = 0;

    always #5 clk = ~clk;

    logic [31:0] raw1, raw2;        // read ports without the x0 check (not tested here)
    regfile dut (.*);

    // ---------- helpers ----------
    task automatic write_reg(input logic [4:0] r, input logic [31:0] v, input logic en = 1);
        reg_write = en; rd = r; wdata = v;
        @(posedge clk); #1;
        if (en && r != 0) ref_regs[r] = v;   // model: x0 never changes
        reg_write = 0;
    endtask

    task automatic check_read(input logic [4:0] a, input logic [4:0] b);
        rs1 = a; rs2 = b; #1;
        checks += 2;
        if (rdata1 !== ref_regs[a]) begin
            errors++;
            $display("ERROR rs1: x%0d = %h, expected %h", a, rdata1, ref_regs[a]);
        end
        if (rdata2 !== ref_regs[b]) begin
            errors++;
            $display("ERROR rs2: x%0d = %h, expected %h", b, rdata2, ref_regs[b]);
        end
    endtask

    initial begin
        $dumpfile("wform/regfile_tb.vcd");   // where to write
        $dumpvars(0, regfile_tb);            // 0 = everything below this module

        reg_write = 0; rd = 0; wdata = 0; rs1 = 0; rs2 = 0;
        for (int i = 0; i < 32; i++) ref_regs[i] = 32'd0;

        // 1. Fill every register with a unique value, read all back on both ports
        for (int i = 0; i < 32; i++) write_reg(i, 32'hA5A5_0000 | i);
        for (int i = 0; i < 32; i++) check_read(i, 31 - i);
        $display("test 1 done: write all, read all");

        // 2. x0 must stay 0 even after writes
        write_reg(0, 32'hFFFF_FFFF);
        check_read(0, 0);
        $display("test 2 done: x0 hardwired");

        // 3. reg_write = 0 must not write
        write_reg(7, 32'hDEAD_BEEF, 0);
        check_read(7, 7);
        $display("test 3 done: reg_write=0 ignored");

        // 4. Walking ones / zeros: catches stuck or shorted data bits
        for (int b = 0; b < 32; b++) begin
            write_reg(3, 32'd1 << b);      check_read(3, 3);
            write_reg(4, ~(32'd1 << b));   check_read(4, 4);
        end
        $display("test 4 done: walking ones/zeros");

        // 5. A write touches only its own register (decoder check)
        for (int i = 1; i < 32; i++) begin
            write_reg(i, $urandom);
            for (int j = 0; j < 32; j++) check_read(j, j);
        end
        $display("test 5 done: no cross-writes");

        // 6. Random: mixed writes and reads, fixed seed so failures repeat
        seed = ($urandom(seed));
        repeat (2000) begin
            write_reg($urandom_range(0, 31), $urandom, $urandom_range(0, 1));
            check_read($urandom_range(0, 31), $urandom_range(0, 31));
        end
        $display("test 6 done: 2000 random cycles");

        if (errors == 0) $display("PASS: %0d checks, 0 errors", checks);
        else             $display("FAIL: %0d errors in %0d checks", errors, checks);
        $finish;
    end
endmodule