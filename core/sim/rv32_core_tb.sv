`timescale 1ns/1ps
// Testbench for rv32_core.
//
// Choose the test with TEST below:
//   TEST = 1  basic test:   program/program1.hex  (ADD, ADDI, x0 stays 0)
//   TEST = 2  full ALU and memory test:
//                           program/program2.hex  (every R-type and I-type ALU
//                           instruction, every load and store size)
//   TEST = 3  control flow: program/program3.hex  (loop, all branches taken and
//                           not taken, JAL/JALR call and return, LUI, AUIPC)
//   TEST = 7  core integrity: program/program7.hex (self-checking: every ALU
//                           op, LUI/AUIPC, all branches, JAL/JALR, every load
//                           and store size, forwarding from EX and MEM, load-use
//                           stalls, wrong-path flushes, link read at a jump target,
//                           immediate bits that look like registers). See program/program7.S.
//   TEST = 8  M extension:  program/program8.hex (self-checking, 129 checks: all
//                           multiply and divide instructions on edge values, the
//                           stall after a multiply or divide, the divide hold,
//                           forwarding into and out of the MDU, wrong-path M ops).
//                           See program/program8.S (assemble with rv32_assembler.ps1).
//   TEST = 10 instruction memory above 4 KB: program/program10.hex (self-checking,
//                           9 checks: code past 4, 8, 16 KB and near 32 KB reached
//                           by straight-line fetch, JAL, JALR and a loop).
//                           Needs IMEM_WORDS = 8192. See program/program10.S
//                           (.\rv32_assembler.ps1 program\program10.S -ImemWords 8192).
//
// The core, instruction_memory and data_memory are connected here
// (the core has no memory inside).
// Runs the program, prints one trace line per executed instruction,
// then checks the register file and data memory through hierarchical names.
// Memory arrays are mirrored into plain wires so they appear in the VCD:
//   GTKWave: rv32_core_tb -> regs[n] -> x      (register xn)
//            rv32_core_tb -> imem[n] -> word   (instruction memory word n)
//            rv32_core_tb -> dmem[n] -> word   (data memory word n)
module rv32_core_tb;
    localparam int TEST       = 8;
    // The program name gets exactly its own width: the ?: below makes all names
    // as wide as the longest, and the zero byte this puts in front of a shorter
    // name makes Icarus 12 reject it as a file name.
    localparam int NAME_LEN   = (TEST >= 10) ? 21 : 20;     // characters in the name chosen below
    localparam [8*NAME_LEN-1:0] PROGRAM = (TEST == 1) ? "program/program1.hex" :
                                 (TEST == 2) ? "program/program2.hex" :
                                 (TEST == 3) ? "program/program3.hex" :
                                 (TEST == 6) ? "program/program6.hex" :
                                 (TEST == 8) ? "program/program8.hex" :
                                 (TEST == 10) ? "program/program10.hex" : "program/program7.hex";
    localparam int RUN_CYCLES = (TEST == 1) ? 30 : (TEST == 2) ? 70 : (TEST == 3) ? 130 :
                                (TEST == 6) ? 40 : (TEST == 8) ? 4000 :
                                (TEST == 10) ? 3000 : 1000;  // TEST 7 needs ~700, TEST 10 ~1,200 (estimates)
    localparam bit RST_PULSE  = 1;              // 1-cycle reset while a redirect is in MEM (see below)
    localparam int IMEM_SHOW  = 48;             // instruction memory words to dump
    localparam int DMEM_SHOW  = 20;             // data memory words to dump (0x40 = word 16)
    localparam int IMEM_WORDS = 1024;           // instruction memory size in words (power of 2)
    localparam int IMEM_AW    = $clog2(IMEM_WORDS);   // word index bits: PC[IMEM_AW+1:2]

    logic        clk = 0;
    logic        rst = 1;
    logic [31:0] instruction;
    logic [31:0] pc_current;                    // PC of the instruction being fetched (IF)
    logic [31:0] instruction_addr;              // next PC: instruction memory address (rising-edge fetch)
    logic        instruction_en;                // instruction memory read enable (0 = stall)

    logic [31:0] dmem_addr, dmem_wdata, dmem_rdata;
    logic [3:0]  dmem_byte_en;

    int errors = 0;
    int checks = 0;

    always #5 clk = ~clk;                       // 10 ns period

    // ---------- core and memories ----------
    rv32_core dut (
        .clk              (clk),
        .rst              (rst),
        .if_instruction   (instruction),
        .pc_current       (pc_current),
        .instruction_addr (instruction_addr),
        .instruction_en   (instruction_en),
        .dmem_addr        (dmem_addr),
        .dmem_wdata       (dmem_wdata),
        .dmem_byte_en     (dmem_byte_en),
        .dmem_read        (),
        .dmem_ready       (1'b1),
        .dmem_rdata       (dmem_rdata),
        .dmem_rdata_fast  (dmem_rdata)
    );

    instruction_memory #(
        .WORDS    (IMEM_WORDS),
        .MEM_FILE (PROGRAM)
    ) u_imem (
        .clk         (clk),
        .en          (instruction_en),
        .address     (instruction_addr),
        .instruction (instruction)
    );

    data_memory u_dmem (
        .clk     (clk),
        .addr    (dmem_addr),
        .wdata   (dmem_wdata),
        .byte_en (dmem_byte_en),
        .rdata   (dmem_rdata)
    );

    // ---------- mirrors for the waveform ----------
    genvar g;
    generate
        for (g = 0; g < 32; g++) begin : regs
            wire [31:0] x = dut.u_regfile.gpr[g];
        end
        for (g = 0; g < IMEM_SHOW; g++) begin : imem
            wire [31:0] word = u_imem.memory[g];
        end
        for (g = 0; g < DMEM_SHOW; g++) begin : dmem
            wire [31:0] word = {u_dmem.lane3[g], u_dmem.lane2[g],
                                u_dmem.lane1[g], u_dmem.lane0[g]};
        end
    endgenerate

    // ---------- trace: EX redirect / store and WB register write at each rising edge ----------
    always @(posedge clk) if (!rst)
        $display("t=%0t  IF_PC=%h  EX_PC=%h  EX_instr=%h  MEM_taken=%b  byte_en=%b  stall=%b  |  MEM_instr=%h  WB: reg_write=%b  rd=x%0d  result=%h",
                 $time, pc_current, dut.ex_pc, dut.ex_instruction,
                 dut.mem_taken, dmem_byte_en, dut.stall_pc,
                 dut.mem_instruction, dut.wb_rf_write, dut.wb_rd, dut.wb_result);


    // ---------- invariants of the redirect from MEM ----------
    // While a redirect is in MEM the instruction in EX is wrong-path: it must
    // not reach memory, and no stall may be raised (the redirect wins).
    always @(posedge clk) if (!rst)
        if (dut.mem_taken && (dut.dmem_byte_en != 4'b0000 || dut.dmem_read || dut.stall_pc)) begin
            errors++;
            $display("ERROR wrong-path request or stall during a redirect at t=%0t", $time);
        end

    // ---------- fetch alignment ----------
    // Checks that if_instruction matches the word at pc_current (IF stage).
    // Note: on a 2-stage core with redirects/flushes, this may need a guard
    // if instruction_addr is driven from ID-stage pc_src.
    always @(posedge clk) if (!rst)
        if (instruction !== u_imem.memory[pc_current[IMEM_AW+1:2]]) begin
            errors++;
            $display("ERROR fetch: IF_PC=%h  if_instr=%h, memory holds %h",
                     pc_current, instruction, u_imem.memory[pc_current[IMEM_AW+1:2]]);
        end

    // ---------- helpers ----------
    task automatic check_reg(input int r, input logic [31:0] expected);
        checks++;
        if (dut.u_regfile.gpr[r] !== expected) begin
            errors++;
            $display("ERROR x%0d = %h, expected %h", r, dut.u_regfile.gpr[r], expected);
        end
    endtask

    function automatic logic [31:0] dmem_word(input int w);
        return {u_dmem.lane3[w], u_dmem.lane2[w], u_dmem.lane1[w], u_dmem.lane0[w]};
    endfunction

    // ---------- test 1: basic (program1.hex) ----------
    task automatic checks_basic();
        check_reg(1, 32'd5);            // addi x1, x0, 5
        check_reg(2, 32'd7);            // addi x2, x0, 7
        check_reg(3, 32'd12);           // add  x3, x1, x2
        check_reg(4, 32'hFFFFFFFF);     // addi x4, x0, -1   (sign-extended immediate)
        check_reg(5, 32'd11);           // add  x5, x3, x4   (12 + -1)
        check_reg(6, 32'd0);            // add  x6, x0, x0   (x0 reads as 0)

        checks++;                       // no store in this program: memory untouched
        if (u_dmem.lane0[0] !== 8'bx) begin
            errors++;
            $display("ERROR data memory word 0 was written");
        end
    endtask

    // ---------- test 2: ALU and memory (program2.hex) ----------
    task automatic checks_alu_mem();
        // R-type (x1 = 7, x2 = -3)
        check_reg( 1, 32'h00000007);    // addi  x1, x0, 7
        check_reg( 2, 32'hFFFFFFFD);    // addi  x2, x0, -3
        check_reg( 3, 32'h0000000A);    // sub   7 - (-3) = 10
        check_reg( 4, 32'h00000005);    // and
        check_reg( 5, 32'hFFFFFFFF);    // or
        check_reg( 6, 32'hFFFFFFFA);    // xor
        check_reg( 7, 32'h00000001);    // slt   -3 < 7 (signed)
        check_reg( 8, 32'h00000000);    // sltu  0xFFFFFFFD < 7 is false
        check_reg( 9, 32'h00000380);    // sll   7 << 7
        check_reg(10, 32'h01FFFFFF);    // srl   fills with 0
        check_reg(11, 32'hFFFFFFFF);    // sra   fills with 1

        // I-type
        check_reg(12, 32'h00000003);    // andi
        check_reg(13, 32'h0000000F);    // ori
        check_reg(14, 32'hFFFFFFF8);    // xori  -1 = NOT
        check_reg(15, 32'h00000001);    // slti  -3 < 0
        check_reg(16, 32'h00000001);    // sltiu 7 < 8
        check_reg(17, 32'h00000070);    // slli
        check_reg(18, 32'h0000000F);    // srli
        check_reg(19, 32'hFFFFFFFE);    // srai  (instr[30] = 1)
        check_reg(20, 32'hFFFFFFFF);    // addi -1 must ADD, not SUB (instr[30] = 1)

        // loads and stores (base x21 = 0x40)
        check_reg(21, 32'h00000040);
        check_reg(22, 32'hFFFFFFFD);    // sw then lw
        check_reg(23, 32'h00000007);    // sb then lb (positive byte)
        check_reg(24, 32'hFFFFFFFD);    // sh then lh  (sign-extended)
        check_reg(25, 32'h0000FFFD);    // sh then lhu (zero-extended)
        check_reg(26, 32'hFFFFFFFD);    // lb  of 0xFD (sign-extended)
        check_reg(27, 32'h000000FD);    // lbu of 0xFD (zero-extended)
        check_reg(28, 32'h07FFFFFD);    // sb into byte 3 only, then lw

        checks++;                       // memory word at byte address 0x40
        if (dmem_word(16) !== 32'h07FFFFFD) begin
            errors++;
            $display("ERROR mem[0x40] = %h, expected 07fffffd", dmem_word(16));
        end
    endtask

    // ---------- test 3: control flow (program3.hex) ----------
    task automatic checks_control_flow();
        check_reg( 1, 32'h00000000);    // loop counter ran down to 0
        check_reg( 2, 32'h0000000F);    // 5 + 4 + 3 + 2 + 1 (bne taken 4 times)
        check_reg( 3, 32'hFFFFFFFF);    // -1
        check_reg( 4, 32'h00000001);    // 1
        check_reg( 5, 32'h00000088);    // jal x5: return address = PC + 4
        check_reg( 6, 32'h0000007B);    // 123, set inside func
        check_reg( 7, 32'h0000002A);    // 42, set after jalr returned
        check_reg( 8, 32'h12345000);    // lui
        check_reg( 9, 32'h0000109C);    // auipc at 0x09C: 0x9C + 0x1000
        check_reg(10, 32'h00000000);    // no skipped instruction ran (all 6 taken + JALR)
        check_reg(11, 32'h00000006);    // all 6 not-taken branches fell through
        check_reg(12, 32'h000000A8);    // jalr x12: return address = PC + 4
        check_reg(13, 32'h000000AD);    // odd jump address
        check_reg(14, 32'h00000007);    // jalr landed on 0xAD & ~1 = 0xAC

        checks++;                       // program ends in "jal x0, end" at 0xB0
        // pipelined: the IF PC cycles through the end loop (0xB0 and the three
        // flushed fetches after it), so any of 0xB0..0xBC means "in the end loop"
        if (pc_current < 32'h000000B0 || pc_current > 32'h000000BC) begin
            errors++;
            $display("ERROR PC = %h, expected 000000b0 (end loop)", pc_current);
        end
    endtask

    // ---------------- test 6 (Simple Branch Logic for IF_ID pipeline) -------------
    task automatic check_branch_logic();
        check_reg(1, 32'd1);
        check_reg(2, 32'd1);
        check_reg(3, 32'd1);

        checks++;
        if (dut.u_regfile.gpr[10] === 32'd1) begin
            errors++;
            $display("ERROR x10 leaked (shadow instruction executed)");
        end

        checks++;
        if (dut.u_regfile.gpr[11] === 32'd1) begin
            errors++;
            $display("ERROR x11 leaked (shadow instruction executed)");
        end

        $display("INFO program6: x10=%h x11=%h PC=%h",
                    dut.u_regfile.gpr[10], dut.u_regfile.gpr[11], pc_current);
    endtask

    // ---------- test 7: core integrity (program7.hex) ----------
    // The program checks itself; it ends in pass_loop with x30 = 1, or in
    // fail_loop with x29 = number of the failing check (see program7.S).
    task automatic checks_integrity();
        checks++;
        if (dut.u_regfile.gpr[30] !== 32'd1 || dut.u_regfile.gpr[29] !== 32'd0) begin
            errors++;
            if (dut.u_regfile.gpr[29] !== 32'd0)
                $display("ERROR program7 failed at check %0d (see program7.S)", dut.u_regfile.gpr[29]);
            else
                $display("ERROR program7 did not finish (last check started: %0d)", dut.u_regfile.gpr[31]);
        end
        check_reg(31, 32'd109);         // last check reached
        check_reg(28, 32'd0);           // no wrong-path instruction ran

        checks++;                       // signature written on pass (byte address 0x3FC)
        if (dmem_word(255) !== 32'h600DC0DE) begin
            errors++;
            $display("ERROR mem[0x3FC] = %h, expected 600dc0de", dmem_word(255));
        end
    endtask

    // ---------- test 8: M extension (program8.hex) ----------
    // Self-checking like program7: pass_loop with x30 = 1, or fail_loop with
    // x29 = number of the failing check (see program8.S).
    task automatic checks_m_extension();
        checks++;
        if (dut.u_regfile.gpr[30] !== 32'd1 || dut.u_regfile.gpr[29] !== 32'd0) begin
            errors++;
            if (dut.u_regfile.gpr[29] !== 32'd0)
                $display("ERROR program8 failed at check %0d (see program8.S)", dut.u_regfile.gpr[29]);
            else
                $display("ERROR program8 did not finish (last check started: %0d)", dut.u_regfile.gpr[31]);
        end
        check_reg(31, 32'd129);         // last check reached

        checks++;                       // signature written on pass (byte address 0x3FC)
        if (dmem_word(255) !== 32'h600DC0DE) begin
            errors++;
            $display("ERROR mem[0x3FC] = %h, expected 600dc0de", dmem_word(255));
        end
    endtask

    // ---------- test 10: instruction memory above 4 KB (program10.hex) ----------
    // Self-checking like program7: pass_loop with x30 = 1, or fail_loop with
    // x29 = number of the failing check (see program10.S). The program is
    // 7,972 words, so it needs IMEM_WORDS = 8192.
    task automatic checks_upper_imem();
        checks++;
        if (IMEM_WORDS < 8192) begin
            errors++;
            $display("ERROR TEST 10 needs IMEM_WORDS = 8192 (now %0d)", IMEM_WORDS);
        end
        checks++;
        if (dut.u_regfile.gpr[30] !== 32'd1 || dut.u_regfile.gpr[29] !== 32'd0) begin
            errors++;
            if (dut.u_regfile.gpr[29] !== 32'd0)
                $display("ERROR program10 failed at check %0d (see program10.S)", dut.u_regfile.gpr[29]);
            else
                $display("ERROR program10 did not finish (last check started: %0d)", dut.u_regfile.gpr[31]);
        end
        check_reg(31, 32'd9);           // last check reached

        checks++;                       // signature written on pass (byte address 0x3FC)
        if (dmem_word(255) !== 32'h600DC0DE) begin
            errors++;
            $display("ERROR mem[0x3FC] = %h, expected 600dc0de", dmem_word(255));
        end
    endtask

    initial begin
        $dumpfile("wform/rv32_core_tb.vcd");
        $dumpvars(0, rv32_core_tb);
        $display("Running test %0d: %s", TEST, PROGRAM);

        // reset for 2 cycles, released away from the clock edges
        repeat (2) @(posedge clk);
        #2 rst = 0;

        // 1-cycle reset while a taken branch / jump is in MEM: on that reset
        // edge mem_taken is still 1, and the fetch must still read RESET_ADDR
        // (same edge that resets the PC). Then the program runs again from
        // the start (register file and data memory are not reset).
        if (RST_PULSE) begin : rst_pulse
            int n;
            n = 0;
            do begin
                @(posedge clk); #1;
                n++;
            end while (dut.mem_taken !== 1'b1 && n < 1000);
            if (dut.mem_taken !== 1'b1) begin
                $display("NOTE 1-cycle reset test skipped: no redirect in MEM within 1000 cycles");
            end else begin
                rst = 1;                        // one reset edge, mem_taken = 1 at that edge
                @(posedge clk); #1;
                checks++;
                if (pc_current !== 32'd0 || instruction !== u_imem.memory[0]) begin
                    errors++;
                    $display("ERROR 1-cycle reset during a redirect: PC = %h, instr = %h, expected PC 0, instr %h",
                             pc_current, instruction, u_imem.memory[0]);
                end
                #1 rst = 0;
            end
        end

        repeat (RUN_CYCLES) @(posedge clk);
        #1;

        case (TEST)
            1:  checks_basic();
            2:  checks_alu_mem();
            3:  checks_control_flow();
            6:  check_branch_logic();
            7:  checks_integrity();
            8:  checks_m_extension();
           10:  checks_upper_imem();
           default:;
        endcase

        // all tests: x0 must never be written
        checks++;
        if (dut.u_regfile.gpr[0] === 32'd1) begin
            errors++;
            $display("ERROR x0 was written");
        end

        if (errors == 0) $display("PASS: %0d checks, 0 errors", checks);
        else             $display("FAIL: %0d errors in %0d checks", errors, checks);
        $finish;
    end
endmodule
