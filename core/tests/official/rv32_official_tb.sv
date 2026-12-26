`timescale 1ns/1ps

// =============================================================================
// Module : rv32_official_tb
// File   : core/tests/official/rv32_official_tb.sv
// -----------------------------------------------------------------------------
// Runs one official riscv-tests program (rv32ui or rv32um) on rv32_core.
//   vvp -n build/official.vvp +TEST=add          (add +VCD for a waveform)
//
// Files: core/tests/official/hex/<name>.imem.hex  -> instruction memory
//        core/tests/official/hex/<name>.dmem.hex  -> data memory
//
// The test ends at its first ECALL (the core treats it as a no-op).
// At that moment x3 (gp) holds the result:
//   gp == 1          pass
//   gp == 2*n + 1    test case n failed (search <test_n> in dump/<name>.dump)
// =============================================================================
module rv32_official_tb;
    localparam int          MAX_CYCLES = 5000;   // longest test needs ~550
    localparam logic [31:0] ECALL      = 32'h00000073;
    localparam int          IMEM_WORDS = 1024;   // instruction memory size in words (power of 2, at least 256)
    localparam int          IMEM_AW    = $clog2(IMEM_WORDS);   // word index bits: PC[IMEM_AW+1:2]

    logic        clk = 0;
    logic        rst = 1;
    logic [31:0] instruction;
    logic [31:0] pc_current;                    // PC of the instruction being executed
    logic [31:0] instruction_addr;              // next PC: instruction memory address (rising-edge fetch)
    logic        instruction_en;                // instruction memory read enable (0 = stall)
    logic [31:0] dmem_addr, dmem_wdata, dmem_rdata;
    logic [3:0]  dmem_byte_en;

    logic [31:0] load_buf [0:IMEM_WORDS-1];       // hex file is read here first (also the data file)
    string       name, imem_file, dmem_file;
    int          cycles = 0;
    int          instret = 0;                   // instructions retired (see below)
    int          n_redirect = 0;                // redirects taken from MEM (3 cycles each)
    int          n_load_use = 0;                // load-use bubbles (1 cycle each)
    int          n_hold = 0;                    // multiply / divide hold cycles
    int          edges_after_rst = 0;
    logic [31:0] gp;

    always #5 clk = ~clk;

    // ---------- retired-instruction count ----------
    // One per clock edge at which the instruction in EX moves on to MEM.
    // Not counted:
    //   - bubbles: a flushed pr_id_ex entry has opcode 0 (redirect, load-use)
    //   - flush_ex_mem = 1: a divide still running (it is counted once, in its
    //     done cycle) or the wrong-path instruction during a redirect
    //   - the first two edges after reset: they move the reset NOPs of
    //     pr_id_ex and pr_if_id (addi x0, x0, 0), not program instructions
    //   - anything after the ECALL: counting stops once the ECALL is in MEM
    // The ECALL itself is counted. Signals are read at the edge, before the
    // pipeline registers update.
    // Lost cycles, counted over the same edges:
    //   n_redirect  mem_taken = 1: IF, ID and EX are flushed (3 cycles)
    //   n_load_use  a load-use bubble enters pr_id_ex (no redirect, no hold)
    //   n_hold      ex_busy = 1 without a redirect (multiply / divide hold)
    always @(posedge clk) begin
        if (!rst && dut.mem_instruction !== ECALL) begin
            if (edges_after_rst >= 2 && !dut.flush_ex_mem && dut.ex_instruction[6:0] != 7'b0)
                instret++;
            if (edges_after_rst >= 2) begin
                if (dut.mem_taken)
                    n_redirect++;
                else if (dut.ex_busy)
                    n_hold++;
                else if (dut.u_hazard_unit.load_use)
                    n_load_use++;
            end
            edges_after_rst++;
        end
    end

    // ---------- core and memories ----------
    rv32_core dut (
        .clk          (clk),
        .rst          (rst),
        .if_instruction (instruction),
        .pc_current   (pc_current),
        .instruction_addr (instruction_addr),
        .instruction_en   (instruction_en),
        .dmem_addr    (dmem_addr),
        .dmem_wdata   (dmem_wdata),
        .dmem_byte_en (dmem_byte_en),
        .dmem_read    (),
        .dmem_ready   (1'b1),
        .dmem_rdata   (dmem_rdata),
        .dmem_rdata_fast (dmem_rdata)
    );

    // MEM_FILE is only a placeholder: the test program is loaded below
    instruction_memory #(
        .WORDS    (IMEM_WORDS),
        .MEM_FILE ("program/program1.hex")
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

    initial begin
        if (!$value$plusargs("TEST=%s", name)) begin
            $display("usage: vvp -n build/official.vvp +TEST=<name>");
            $finish;
        end
        imem_file = {"core/tests/official/hex/", name, ".imem.hex"};
        dmem_file = {"core/tests/official/hex/", name, ".dmem.hex"};

        if ($test$plusargs("VCD")) begin
            $dumpfile("wform/official.vcd");
            $dumpvars(0, rv32_official_tb);
        end

        // load after instruction_memory's own $readmemh at time 0
        #1;
        for (int i = 0; i < IMEM_WORDS; i++) load_buf[i] = 32'h0;
        $readmemh(imem_file, load_buf);
        for (int i = 0; i < IMEM_WORDS; i++) u_imem.memory[i] = load_buf[i];

        for (int i = 0; i < IMEM_WORDS; i++) load_buf[i] = 32'h0;
        $readmemh(dmem_file, load_buf);
        for (int i = 0; i < 256; i++) begin
            u_dmem.lane0[i] = load_buf[i][7:0];
            u_dmem.lane1[i] = load_buf[i][15:8];
            u_dmem.lane2[i] = load_buf[i][23:16];
            u_dmem.lane3[i] = load_buf[i][31:24];
        end

        // reset for 2 cycles
        repeat (2) @(posedge clk);
        #2 rst = 0;

        // run until ECALL or timeout
        forever begin
            @(posedge clk);
            // rising-edge fetch: the instruction must be the word at the current PC
            if (instruction !== u_imem.memory[pc_current[IMEM_AW+1:2]]) begin
                $display("FETCH    %s  PC = %h  instr = %h, memory holds %h",
                         name, pc_current, instruction, u_imem.memory[pc_current[IMEM_AW+1:2]]);
                $finish;
            end
            // stop when the ECALL is in MEM. The instruction right ahead of it
            // is then in WB (not yet written); the tests write gp at least three
            // instructions before the ECALL, so gp is final here
            if (dut.mem_instruction === ECALL) begin
                gp = dut.u_regfile.gpr[3];
                if (gp === 32'd1)
                    $display("PASS     %s  (%0d cycles, %0d instr, %0d redirect, %0d load-use, %0d hold)",
                             name, cycles, instret, n_redirect, n_load_use, n_hold);
                else
                    $display("FAIL     %s  test case %0d  (gp = %h)",
                             name, gp >> 1, gp);
                $finish;
            end
            cycles++;
            if (cycles == MAX_CYCLES) begin
                $display("TIMEOUT  %s  PC = %h  gp = %h", name, pc_current, dut.u_regfile.gpr[3]);
                $finish;
            end
        end
    end
endmodule
