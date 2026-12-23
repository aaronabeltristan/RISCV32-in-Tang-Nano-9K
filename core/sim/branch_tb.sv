`timescale 1ns/1ps

// =============================================================================
// Self-checking testbench for the branch decision: instruction -> uop_decoder ->
// alu (less-than) and blu -> taken and target, against a reference written with
// the comparison operators. Also checks slt / sltu through the same decoder.
//   test 1  corner operands, every pair, every funct3 (also the reserved ones)
//   test 2  random operands: unrelated, equal, and different in one bit
// Run: .\run_sim.ps1 branch_tb
// =============================================================================
module branch_tb;
    logic [31:0] instruction, a, b, pc, imm;
    logic [4:0]  unit;
    logic [9:0]  alu_op;
    logic [3:0]  blu_op, lsu_op;
    logic [2:0]  mdu_op;
    logic [31:0] alu_out, target, link;
    logic        zero, lt, taken;

    int checks = 0, errors = 0;

    logic        borrow, lt_same, lt_sign;      // less-than in three parts, alu -> blu
    uop_decoder u_dec (.instruction(instruction), .unit(unit), .alu_op(alu_op), .blu_op(blu_op),
                       .lsu_op(lsu_op), .mdu_op(mdu_op));
    alu u_alu (.A(a), .B(b), .alu_ctl(alu_op), .out(alu_out), .zero(zero), .lt(lt),
                 .borrow(borrow), .lt_same(lt_same), .lt_sign(lt_sign));
    blu dut (.op(blu_op), .rs1(a), .rs2(b), .borrow(borrow), .lt_same(lt_same), .lt_sign(lt_sign), .pc(pc), .imm(imm),
             .taken(taken), .target(target), .link(link));

    task automatic one(input logic [6:0] opcode, input logic [2:0] f3, input logic exp_taken);
        instruction = $urandom;
        instruction[31:25] = 7'd0; instruction[14:12] = f3; instruction[6:0] = opcode;
        pc = $urandom & ~32'd3; imm = $urandom;
        #1;
        checks += 2;
        if (taken !== exp_taken) begin
            errors++;
            if (errors < 20) $display("ERROR op %b f3 %b a %h b %h: taken %b, expected %b", opcode, f3, a, b, taken, exp_taken);
        end
        if (link !== pc + 32'd4) errors++;
        if (exp_taken) begin
            checks++;
            if (target !== ((opcode == 7'b1100111) ? ((a + imm) & ~32'd1) : (pc + imm))) begin
                errors++;
                if (errors < 20) $display("ERROR op %b target %h", opcode, target);
            end
        end
    endtask

    task automatic all(input logic [31:0] x, y);
        a = x; b = y;
        one(7'b1100011, 3'b000, x == y);
        one(7'b1100011, 3'b001, x != y);
        one(7'b1100011, 3'b010, 1'b0);
        one(7'b1100011, 3'b011, 1'b0);
        one(7'b1100011, 3'b100, $signed(x) <  $signed(y));
        one(7'b1100011, 3'b101, $signed(x) >= $signed(y));
        one(7'b1100011, 3'b110, x <  y);
        one(7'b1100011, 3'b111, x >= y);
        one(7'b1101111, 3'b000, 1'b1);                  // JAL
        one(7'b1100111, 3'b000, 1'b1);                  // JALR
        one(7'b0110111, 3'b000, 1'b0);                  // LUI
        one(7'b0110011, 3'b010, 1'b0);                  // SLT: not a branch
        checks++; if (alu_out !== {31'd0, $signed(x) < $signed(y)}) begin errors++; $display("ERROR slt %h %h", x, y); end
        one(7'b0110011, 3'b011, 1'b0);                  // SLTU
        checks++; if (alu_out !== {31'd0, x < y}) begin errors++; $display("ERROR sltu %h %h", x, y); end
    endtask

    logic [31:0] v [0:11];
    initial begin
        v[0] = 0; v[1] = 1; v[2] = 2; v[3] = 32'h7FFF_FFFE; v[4] = 32'h7FFF_FFFF; v[5] = 32'h8000_0000;
        v[6] = 32'h8000_0001; v[7] = 32'hFFFF_FFFE; v[8] = 32'hFFFF_FFFF; v[9] = 32'h0000_FFFF;
        v[10] = 32'hFFFF_0000; v[11] = 32'h0001_0000;
        for (int i = 0; i < 12; i++)
            for (int j = 0; j < 12; j++) all(v[i], v[j]);
        $display("test 1 done: corner operands");
        repeat (20000) begin
            logic [31:0] x;
            x = $urandom;
            all(x, $urandom);
            all(x, x);
            all(x, x ^ (32'd1 << $urandom_range(0, 31)));
        end
        $display("test 2 done: random operands");
        if (errors == 0) $display("PASS: %0d checks, 0 errors", checks);
        else             $display("FAIL: %0d errors in %0d checks", errors, checks);
        $finish;
    end
endmodule
