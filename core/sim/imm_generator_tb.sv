    `timescale 1ns/1ps
// Self-checking testbench for imm_generator.
// Part 1: real instructions (machine code from the GNU assembler), edge values per format.
// Part 2: random instructions checked against a reference model written bit by bit
//         from the RISC-V spec tables (a different style from the RTL on purpose).
module imm_generator_tb;
    logic [31:0] instr;
    logic [2:0]  imm_src;
    logic [31:0] imm_ext;

    int errors = 0;
    int checks = 0;
    int seed   = 7;

    localparam logic [2:0] I = 3'b000, S = 3'b001, B = 3'b010, J = 3'b011, U = 3'b100;

    imm_generator dut (.*);

    // ---------- reference model ----------
    function automatic logic [31:0] ref_imm(input logic [31:0] in, input logic [2:0] src);
        logic [31:0] r;
        r = '0;
        case (src)
            I: begin
                for (int k = 0; k <= 11; k++) r[k] = in[20 + k];
                for (int k = 12; k <= 31; k++) r[k] = in[31];
            end
            S: begin
                for (int k = 0; k <= 4;  k++) r[k] = in[7 + k];
                for (int k = 5; k <= 11; k++) r[k] = in[20 + k];
                for (int k = 12; k <= 31; k++) r[k] = in[31];
            end
            B: begin
                r[0] = 1'b0;
                for (int k = 1; k <= 4;  k++) r[k] = in[7 + k];
                for (int k = 5; k <= 10; k++) r[k] = in[20 + k];
                r[11] = in[7];
                for (int k = 12; k <= 31; k++) r[k] = in[31];
            end
            J: begin
                r[0] = 1'b0;
                for (int k = 1;  k <= 10; k++) r[k] = in[20 + k];
                r[11] = in[20];
                for (int k = 12; k <= 19; k++) r[k] = in[k];
                for (int k = 20; k <= 31; k++) r[k] = in[31];
            end
            U: begin
                for (int k = 12; k <= 31; k++) r[k] = in[k];
            end
            default: r = 'x;
        endcase
        return r;
    endfunction

    // ---------- helper ----------
    task automatic check(input logic [31:0] in, input logic [2:0] src,
                         input logic [31:0] expected, input string name);
        instr = in; imm_src = src; #1;
        checks++;
        if (imm_ext !== expected) begin
            errors++;
            $display("ERROR %-24s instr=%h src=%0d: got %h, expected %h",
                     name, in, src, imm_ext, expected);
        end
    endtask

    initial begin
        $dumpfile("wform/imm_generator_tb.vcd");
        $dumpvars(0, imm_generator_tb);

        // ---------- 1. Real instructions: max, min, negative per format ----------
        check(32'hfff00093, I, 32'hFFFFFFFF, "addi x1,x0,-1");
        check(32'h7ff00093, I, 32'h000007FF, "addi x1,x0,2047");
        check(32'h80012283, I, 32'hFFFFF800, "lw x5,-2048(x2)");
        check(32'h004100e7, I, 32'h00000004, "jalr x1,4(x2)");

        check(32'hfe512c23, S, 32'hFFFFFFF8, "sw x5,-8(x2)");
        check(32'h7e512fa3, S, 32'h000007FF, "sw x5,2047(x2)");
        check(32'h80118023, S, 32'hFFFFF800, "sb x1,-2048(x3)");

        check(32'hfe000ee3, B, 32'hFFFFFFFC, "beq x0,x0,-4");
        check(32'h7e209fe3, B, 32'h00000FFE, "bne x1,x2,+4094");
        check(32'h8020c063, B, 32'hFFFFF000, "blt x1,x2,-4096");

        check(32'hffdff0ef, J, 32'hFFFFFFFC, "jal x1,-4");
        check(32'h001000ef, J, 32'h00000800, "jal x1,+2048");
        check(32'h7ffff06f, J, 32'h000FFFFE, "jal x0,+1048574");
        check(32'h8000006f, J, 32'hFFF00000, "jal x0,-1048576");

        check(32'h123450b7, U, 32'h12345000, "lui x1,0x12345");
        check(32'hfffff0b7, U, 32'hFFFFF000, "lui x1,0xFFFFF");
        check(32'h00001097, U, 32'h00001000, "auipc x1,1");
        $display("test 1 done: %0d real instructions", checks);

        // ---------- 2. Random instructions vs reference model ----------
        seed = $urandom(seed);
        repeat (5000) begin
            logic [31:0] r;
            logic [2:0]  s;
            r = $urandom;
            s = $urandom_range(0, 4);        // valid formats only
            check(r, s, ref_imm(r, s), "random");
        end
        $display("test 2 done: 5000 random instructions");

        if (errors == 0) $display("PASS: %0d checks, 0 errors", checks);
        else             $display("FAIL: %0d errors in %0d checks", errors, checks);
        $finish;
    end
endmodule