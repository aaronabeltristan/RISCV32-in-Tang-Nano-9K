`timescale 1ns/1ps

// =============================================================================
// Module : core_memory_tb
// File   : memory/sim/core_memory_tb.sv
// -----------------------------------------------------------------------------
// rv32_core with main_memory: code, data and stack in one 8 KB memory.
// Runs program11, loaded from the four files that split_hex.ps1 writes:
//   .\tools\split_hex.ps1 program\program11.hex
//   .\tools\run_sim.ps1 core_memory_tb
//
// Checks
//   - the memory holds program11.hex at the start (the four files are up to date)
//   - every fetch is in the code region, every store in the data region, every
//     load inside the memory
//   - the result of the program (see program11.S)
// =============================================================================
module core_memory_tb;
    localparam int WORDS      = 2048;
    localparam int MAX_CYCLES = 40000;

    // memory map
    localparam logic [31:0] CODE_BASE = 32'h0000_0000;
    localparam logic [31:0] DATA_BASE = 32'h0000_1000;
    localparam logic [31:0] MEM_END   = 32'h0000_2000;

    logic        clk = 0;
    logic        rst = 1;
    logic        instruction_en;
    logic [31:0] instruction_addr, instruction;
    logic        dmem_read;
    logic [3:0]  dmem_byte_en;
    logic [31:0] dmem_addr, dmem_wdata, dmem_rdata;

    int checks = 0, errors = 0;
    int cycles = 0, stores = 0, loads = 0;

    always #5 clk = ~clk;

    // ---------- core and memory ----------
    rv32_core #(.RESET_ADDR(CODE_BASE)) u_core (
        .clk              (clk),
        .rst              (rst),
        .if_instruction   (instruction),
        .pc_current       (),
        .instruction_addr (instruction_addr),
        .instruction_en   (instruction_en),
        .dmem_addr        (dmem_addr),
        .dmem_wdata       (dmem_wdata),
        .dmem_byte_en     (dmem_byte_en),
        .dmem_read        (dmem_read),
        .dmem_ready       (1'b1),
        .dmem_rdata       (dmem_rdata),
        .dmem_rdata_fast  (dmem_rdata)
    );

    main_memory #(
        .WORDS (WORDS),
        .INIT0 ("build/program11_byte0.hex"),
        .INIT1 ("build/program11_byte1.hex"),
        .INIT2 ("build/program11_byte2.hex"),
        .INIT3 ("build/program11_byte3.hex")
    ) u_memory (
        .clk          (clk),
        .instr_en     (instruction_en),
        .instr_addr   (instruction_addr),
        .instr_rdata  (instruction),
        .data_byte_en (dmem_byte_en),
        .data_addr    (dmem_addr),
        .data_wdata   (dmem_wdata),
        .data_rdata   (dmem_rdata)
    );

    function automatic logic [31:0] mem_word(input logic [31:0] addr);
        return {u_memory.u_byte3.mem[addr[12:2]], u_memory.u_byte2.mem[addr[12:2]],
                u_memory.u_byte1.mem[addr[12:2]], u_memory.u_byte0.mem[addr[12:2]]};
    endfunction

    task automatic check(input string name, input logic [31:0] got, input logic [31:0] want);
        checks++;
        if (got !== want) begin
            errors++;
            if (errors < 10) $display("ERROR %s: got %h, expected %h", name, got, want);
        end
    endtask

    task automatic check_region(input string name, input logic [31:0] addr,
                                input logic [31:0] first, input logic [31:0] after);
        checks++;
        if (!(addr >= first && addr < after)) begin
            errors++;
            if (errors < 10) $display("ERROR %s at %h, outside %h-%h, time %0t",
                                      name, addr, first, after - 32'd1, $time);
        end
    endtask

    // ---------- memory map, every cycle ----------
    always @(posedge clk) if (!rst) begin
        cycles++;
        if (instruction_en) check_region("fetch", instruction_addr, CODE_BASE, DATA_BASE);
        if (dmem_byte_en !== 4'b0000) begin
            stores++;
            check_region("store", dmem_addr, DATA_BASE, MEM_END);
        end
        if (dmem_read !== 1'b0) begin
            loads++;
            check_region("load", dmem_addr, CODE_BASE, MEM_END);
        end
    end

    // ---------- run ----------
    logic [31:0] program_words [0:WORDS-1];

    initial begin
        $dumpfile("wform/core_memory_tb.vcd");
        $dumpvars(0, core_memory_tb);

        for (int i = 0; i < WORDS; i++) program_words[i] = 32'd0;
        $readmemh("program/program11.hex", program_words);
        #1;
        for (int i = 0; i < WORDS; i++) check("loaded word", mem_word(4 * i), program_words[i]);
        if (errors != 0) begin
            $display("ERROR the memory does not hold program11.hex: run .\\tools\\split_hex.ps1 program\\program11.hex");
            $display("FAIL: %0d errors in %0d checks", errors, checks);
            $finish;
        end

        repeat (2) @(posedge clk);
        #2 rst = 0;

        // ends with x30 = 1 (pass) or x29 = number of the failing check;
        // both are unknown until the program clears them
        while (cycles < MAX_CYCLES
               && (u_core.u_regfile.gpr[30] !== 32'd1)
               && (u_core.u_regfile.gpr[29] > 32'd0) !== 1'b1) @(posedge clk);
        repeat (10) @(posedge clk);
        #1;

        check("x30, passed",         u_core.u_regfile.gpr[30], 32'd1);
        check("x29, failing check",  u_core.u_regfile.gpr[29], 32'd0);
        check("x31, last check",     u_core.u_regfile.gpr[31], 32'd17);
        check("sp",                  u_core.u_regfile.gpr[2],  MEM_END);
        check("word 0x1000",         mem_word(DATA_BASE),      32'h600D_C0DE);
        for (int i = 0; i < 1024; i++) check("code word", mem_word(4 * i), program_words[i]);

        $display("INFO %0d cycles, %0d loads, %0d stores", cycles, loads, stores);
        if (errors == 0) $display("PASS: %0d checks, 0 errors", checks);
        else             $display("FAIL: %0d errors in %0d checks", errors, checks);
        $finish;
    end
endmodule
