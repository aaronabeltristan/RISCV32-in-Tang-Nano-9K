`timescale 1ns/1ps

// =============================================================================
// Testbench : mdu_mul_tb
// File      : core/sim/mdu_mul_tb.sv
// -----------------------------------------------------------------------------
// MUL / MULH / MULHSU / MULHU through the mdu, back to back like the pipeline
// (valid stays 1, the next instruction starts the cycle after one ends).
// Checks:
//   result   against a 64-bit reference product
//   cycles   2 in EX (setup cycle with busy = 1, then the done cycle)
//   hold     rs1 / rs2 change after the setup cycle (as forwarding does in
//            the pipeline); the result must still come from the setup values
// Part 1: every pair of the edge values below with all four funct3.
// Part 2: random multiplies and divides mixed, so a multiply directly after a
//         divide (and the reverse) is covered; divide cycles as in mdu_div_tb.
// Run: .\run_sim.ps1 mdu_mul_tb
// =============================================================================
module mdu_mul_tb;

    localparam int RANDOM_N = 6000;
    localparam int N_VAL    = 12;

    logic        clk = 1'b0;
    logic        rst = 1'b1;
    logic        valid = 1'b0;
    logic [31:0] rs1 = 32'd0, rs2 = 32'd0;
    logic [2:0]  funct3 = 3'b000;
    logic        busy;
    logic [31:0] result;

    int checks = 0, errors = 0;

    always #5 clk = ~clk;

    mdu dut (
        .clk(clk), .rst(rst), .valid(valid), .go(1'b1),
        .rs1(rs1), .rs2(rs2), .funct3(funct3),
        .busy(busy), .result(result)
    );

    function automatic logic [31:0] val(input int i);
        case (i)
            0: return 32'h0;          1: return 32'h1;          2: return 32'hFFFF_FFFF;
            3: return 32'h7;          4: return 32'hFFFF_FFFD;  5: return 32'h7FFF_FFFF;
            6: return 32'h8000_0000;  7: return 32'h0000_FFFF;  8: return 32'hFFFF_0000;
            9: return 32'h1234_5678; 10: return 32'h9ABC_DEF0;  default: return 32'h8000_0001;
        endcase
    endfunction

    // ---------- reference ----------
    function automatic logic [31:0] ref_mul(input logic [2:0] f3, input logic [31:0] a, b);
        logic signed [65:0] p;
        logic signed [32:0] a33, b33;
        a33 = {(f3[1:0] != 2'b11) & a[31], a};      // MUL, MULH, MULHSU: rs1 signed
        b33 = {~f3[1] & b[31], b};                   // MUL, MULH: rs2 signed
        p = a33 * b33;
        return (f3[1:0] == 2'b00) ? p[31:0] : p[63:32];
    endfunction

    function automatic logic [31:0] ref_div(input logic [2:0] f3, input logic [31:0] a, b);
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
                if (f3 == 3'b100) return (na ^ nb) ? -q : q;
                return na ? -r : r;
            end
        endcase
    endfunction

    function automatic int ref_cycles(input logic [2:0] f3, input logic [31:0] a, b);
        logic [31:0] ma, mb;
        if (!f3[2]) return 2;                        // multiply
        ma = (!f3[0] && a[31]) ? -a : a;
        mb = (!f3[0] && b[31]) ? -b : b;
        if (b == 0 || ma < mb)   return 5;
        if (ma[31:24] != 0)      return 37;
        if (ma[23:16] != 0)      return 29;
        if (ma[15:8]  != 0)      return 21;
        return 13;
    endfunction

    // ---------- one instruction, back to back ----------
    task automatic run_op(input logic [2:0] f3, input logic [31:0] a, b);
        int cyc;
        logic [31:0] exp_r;
        int exp_c;
        funct3 = f3; rs1 = a; rs2 = b; valid = 1'b1;
        exp_r = f3[2] ? ref_div(f3, a, b) : ref_mul(f3, a, b);
        exp_c = ref_cycles(f3, a, b);
        cyc = 1;
        #1;
        while (busy && cyc <= 40) begin
            @(posedge clk); #1;
            rs1 = ~a ^ 32'h5A5A_A5A5; rs2 = a + b;   // forwarded values move on
            cyc++;
        end
        if (busy) begin
            $display("ERROR f3=%b %h, %h: no done after 40 cycles", f3, a, b);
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
        @(posedge clk); #1;                          // the instruction leaves EX on this edge
    endtask

    initial begin
        logic [31:0] a, b;
        logic [2:0]  f;
        repeat (2) @(posedge clk);
        #1 rst = 1'b0;

        for (int i = 0; i < N_VAL; i++)
            for (int j = 0; j < N_VAL; j++)
                for (int k = 0; k < 4; k++)
                    run_op(k, val(i), val(j));

        repeat (RANDOM_N) begin
            a = $urandom;
            b = $urandom >> ($urandom % 32);
            if ($urandom % 2) b = -b;
            f = $urandom % 8;
            run_op(f, a, b);
        end

        $display("mdu_mul_tb: %0d checks, %0d errors", checks, errors);
        if (errors == 0) $display("PASS"); else $display("FAIL");
        $finish;
    end

endmodule
