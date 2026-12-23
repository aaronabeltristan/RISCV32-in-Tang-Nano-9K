`timescale 1ns/1ps
// Self-checking testbench for alu and shifter. In the core the shifter runs
// in MEM and replaces the ALU result for a shift (rv32_core: mem_alu_sh); this
// testbench combines the two the same way and checks the combined result.
// Part 1: directed edge cases (signed vs unsigned, shifts, wraparound, branch compares).
// Part 2: every operation with random operands, checked against a reference model
//         written with 64-bit arithmetic and bit loops (a different style from the RTL).
// The zero flag is checked on every non-shift case (for a shift the ALU result
// is 0 by design and zero is unused by the core).
module alu_tb;
    logic [31:0] A, B;
    logic [3:0]  alu_op;
    logic [9:0]  alu_ctl;       // alu_op decoded by alu_ctrl (in the core this happens in ID)
    logic [31:0] out;
    logic        zero;
    logic        lt;            // less-than flag (checked for slt and sltu)
    logic [31:0] sh_y;          // shifter result
    logic [31:0] res;           // ALU result, or the shifter result for a shift
    logic        is_shift;

    int errors = 0;
    int checks = 0;
    int seed   = 11;

    localparam logic [3:0] ADD = 4'b0000, SUB = 4'b0001, AND = 4'b0010, OR  = 4'b0011,
                           XOR = 4'b0100, SLT = 4'b0101, SLTU = 4'b0110,
                           SLL = 4'b0111, SRL = 4'b1000, SRA = 4'b1001;

    alu_ctrl u_ctl (.alu_op(alu_op), .alu_ctl(alu_ctl));
    logic [31:0] sum, logic_out;                // parts of the result, checked through out and lt
    logic        borrow, lt_same, lt_sign;
    alu dut (.*);
    shifter u_sh (.a(A), .shamt(B[4:0]), .op_sll(alu_ctl[3]), .op_sra(alu_ctl[9]), .y(sh_y));

    assign is_shift = alu_ctl[3] | alu_ctl[4];
    assign res      = is_shift ? sh_y : out;

    // ---------- reference model ----------
    function automatic logic [31:0] ref_alu(input logic [31:0] a, input logic [31:0] b,
                                            input logic [3:0] op);
        longint unsigned ua, ub, full;
        int              sa, sb;          // int is 32-bit signed
        int unsigned     sh;
        logic [31:0]     r;
        ua = a; ub = b; sa = a; sb = b; sh = b[4:0];
        case (op)
            ADD:  begin full = ua + ub;                 r = full[31:0]; end
            SUB:  begin full = ua + 64'h1_0000_0000 - ub; r = full[31:0]; end
            AND:  for (int k = 0; k < 32; k++) r[k] = a[k] & b[k];
            OR:   for (int k = 0; k < 32; k++) r[k] = a[k] | b[k];
            XOR:  for (int k = 0; k < 32; k++) r[k] = a[k] ^ b[k];
            SLT:  r = (sa < sb) ? 32'd1 : 32'd0;
            SLTU: r = (ua < ub) ? 32'd1 : 32'd0;
            SLL:  begin full = ua * (64'd1 << sh);      r = full[31:0]; end
            SRL:  begin full = ua / (64'd1 << sh);      r = full[31:0]; end
            SRA:  begin
                      r = a;
                      for (int k = 0; k < sh; k++) r = {a[31], r[31:1]};
                  end
            default: r = 'x;
        endcase
        return r;
    endfunction

    // ---------- helper ----------
    task automatic check(input logic [3:0] op, input logic [31:0] a, input logic [31:0] b,
                         input logic [31:0] expected, input string name);
        A = a; B = b; alu_op = op; #1;
        checks += is_shift ? 1 : 2;
        if (res !== expected) begin
            errors++;
            $display("ERROR %-28s A=%h B=%h: out=%h, expected %h", name, a, b, res, expected);
        end
        if (!is_shift && zero !== (expected == 32'd0)) begin
            errors++;
            $display("ERROR %-28s A=%h B=%h: zero=%b, expected %b", name, a, b, zero, expected == 32'd0);
        end
    endtask

    initial begin
        $dumpfile("wform/alu_tb.vcd");
        $dumpvars(0, alu_tb);

        // ---------- 1. Directed edge cases ----------
        // add / sub wraparound and zero flag
        check(ADD, 32'hFFFFFFFF, 32'd1,        32'h00000000, "add wrap to 0 (zero=1)");
        check(ADD, 32'h7FFFFFFF, 32'd1,        32'h80000000, "add signed overflow");
        check(SUB, 32'd0,        32'd1,        32'hFFFFFFFF, "sub 0-1 wraps");
        check(SUB, 32'd1234,     32'd1234,     32'h00000000, "sub equal -> zero (beq)");
        check(SUB, 32'd5,        32'd3,        32'h00000002, "sub not equal (bne)");
        // logic
        check(AND, 32'hF0F0F0F0, 32'h0FF00FF0, 32'h00F000F0, "and");
        check(OR,  32'hF0F0F0F0, 32'h0FF00FF0, 32'hFFF0FFF0, "or");
        check(XOR, 32'hFFFFFFFF, 32'hFFFFFFFF, 32'h00000000, "xor self -> 0");
        // slt vs sltu with negatives
        check(SLT,  32'hFFFFFFFF, 32'd1,        32'd1, "slt  -1 < 1");
        check(SLTU, 32'hFFFFFFFF, 32'd1,        32'd0, "sltu 0xFFFFFFFF < 1");
        check(SLT,  32'h80000000, 32'h7FFFFFFF, 32'd1, "slt  min < max");
        check(SLTU, 32'h80000000, 32'h7FFFFFFF, 32'd0, "sltu 0x80000000 < 0x7FFFFFFF");
        check(SLT,  32'h7FFFFFFF, 32'hFFFFFFFF, 32'd0, "slt  max < -1 (blt overflow case)");
        check(SLT,  32'd5,        32'd5,        32'd0, "slt  equal");
        check(SLTU, 32'd3,        32'd5,        32'd1, "sltu 3 < 5");
        // shifts
        check(SLL, 32'h00000001, 32'd31,       32'h80000000, "sll by 31");
        check(SLL, 32'h12345678, 32'd0,        32'h12345678, "sll by 0");
        check(SLL, 32'h00000001, 32'h00000021, 32'h00000002, "sll uses only B[4:0] (33->1)");
        check(SRL, 32'h80000000, 32'd4,        32'h08000000, "srl negative fills 0");
        check(SRA, 32'h80000000, 32'd4,        32'hF8000000, "sra negative fills 1");
        check(SRA, 32'h40000000, 32'd4,        32'h04000000, "sra positive fills 0");
        check(SRA, 32'h80000000, 32'd31,       32'hFFFFFFFF, "sra by 31");
        check(SRL, 32'hFFFFFFFF, 32'h00000020, 32'hFFFFFFFF, "srl uses only B[4:0] (32->0)");
        $display("test 1 done: directed edge cases");

        // ---------- 2. Random operands, every operation ----------
        seed = $urandom(seed);
        for (int op = 0; op <= 9; op++) begin
            repeat (2000) begin
                logic [31:0] a, b;
                a = $urandom;
                b = $urandom;
                if ($urandom_range(0, 3) == 0) b = a;   // sometimes equal operands
                check(op[3:0], a, b, ref_alu(a, b, op[3:0]), "random");
            end
        end
        $display("test 2 done: 2000 random cases per operation");

        if (errors == 0) $display("PASS: %0d checks, 0 errors", checks);
        else             $display("FAIL: %0d errors in %0d checks", errors, checks);
        $finish;
    end
endmodule