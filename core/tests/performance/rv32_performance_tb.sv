`timescale 1ns/1ps

// =============================================================================
// Module : rv32_performance_tb
// File   : core/tests/performance/rv32_performance_tb.sv
// -----------------------------------------------------------------------------
// Runs one program on rv32_core and counts why cycles are lost.
//   vvp -n build/performance.vvp +PROGRAM=crc32
//
// Counting starts after  ori x0, x0, 1  and stops after  ori x0, x0, 2.
// The program ends at its ECALL with its own check in x3 (gp): 0 = correct.
//
// Every cycle goes to exactly one group:
//   instruction | jump | wait for a late result | multiply | divide | other
// "other" must stay 0.
// =============================================================================
module rv32_performance_tb;
    localparam longint      MAX_CYCLES = 20_000_000;
    localparam int          WORDS      = 32768;          // 128 KB, simulation only
    localparam logic [31:0] START      = 32'h00106013;   // ori x0, x0, 1
    localparam logic [31:0] STOP       = 32'h00206013;   // ori x0, x0, 2
    localparam logic [31:0] ECALL      = 32'h00000073;

    logic        clk = 0;
    logic        rst = 1;
    logic [31:0] instruction, pc_current, instruction_addr;
    logic        instruction_en;
    logic [31:0] dmem_addr, dmem_wdata, dmem_rdata;
    logic [3:0]  dmem_byte_en;
    logic        dmem_read;
    logic [31:0] mem [0:WORDS-1];
    string       program_name;

    always #5 clk = ~clk;

    rv32_core dut (
        .clk             (clk),
        .rst             (rst),
        .if_instruction  (instruction),
        .pc_current      (pc_current),
        .instruction_addr(instruction_addr),
        .instruction_en  (instruction_en),
        .dmem_addr       (dmem_addr),
        .dmem_wdata      (dmem_wdata),
        .dmem_byte_en    (dmem_byte_en),
        .dmem_read       (dmem_read),
        .dmem_ready      (1'b1),
        .dmem_rdata      (dmem_rdata),
        .dmem_rdata_fast (dmem_rdata)
    );

    // one memory with an instruction port and a data port, both answer after one edge
    always_ff @(posedge clk) begin
        if (instruction_en) instruction <= mem[instruction_addr[16:2]];
        dmem_rdata <= mem[dmem_addr[16:2]];
        for (int k = 0; k < 4; k++)
            if (dmem_byte_en[k]) mem[dmem_addr[16:2]][8*k +: 8] <= dmem_wdata[8*k +: 8];
    end

    // ---------- what the core does in this cycle ----------
    wire [31:0] ex_ins  = dut.ex_instruction;
    wire        retires = !rst && !dut.flush_ex_mem && ex_ins[6:0] != 7'd0;   // leaves EX, not a bubble
    // the instruction whose late result ID waits for: in EX, otherwise in MEM
    wire        from_ex = dut.ex_late_ok && (dut.match_rs1_ex || dut.match_rs2_ex);
    wire [31:0] late    = from_ex ? ex_ins : dut.mem_instruction;

    longint total = 0, cycles = 0, instr = 0, jumps = 0;
    longint wait_word = 0, wait_sub = 0, wait_shift = 0, wait_slt = 0, wait_mul = 0, wait_div = 0;
    longint mul = 0, div = 0, other;
    bit     counting = 0;

    always @(posedge clk) if (!rst) begin
        total++;
        if (counting) begin
            cycles++;
            if (retires) instr++;
            if (dut.mem_taken) jumps++;                              // costs 3 cycles
            else if (dut.ex_busy) begin
                if (ex_ins[14]) div++; else mul++;
            end else if (dut.u_hazard_unit.load_use) begin
                if (late[6:0] == 7'h03) begin
                    if (late[13:12] == 2'b10) wait_word++; else wait_sub++;
                end else if (late[6:0] == 7'h33 && late[25]) begin
                    if (late[14]) wait_div++; else wait_mul++;
                end else if (late[13:12] == 2'b01) wait_shift++;
                else wait_slt++;
            end
        end
        if (retires && ex_ins == START) counting = 1;
        if (retires && ex_ins == STOP)  counting = 0;

        if (dut.mem_instruction == ECALL) begin
            other = cycles - instr - 3*jumps - wait_word - wait_sub - wait_shift
                  - wait_slt - wait_mul - wait_div - mul - div;
            $display("%s %s cycles=%0d instr=%0d jumps=%0d word=%0d sub=%0d shift=%0d slt=%0d waitmul=%0d waitdiv=%0d mul=%0d div=%0d other=%0d",
                     (dut.u_regfile.gpr[3] == 0) ? "PASS" : "FAIL", program_name,
                     cycles, instr, jumps, wait_word, wait_sub, wait_shift, wait_slt, wait_mul, wait_div, mul, div, other);
            $finish;
        end
        if (total > MAX_CYCLES) begin
            $display("TIMEOUT %s pc=%h", program_name, pc_current);
            $finish;
        end
    end

    initial begin
        if (!$value$plusargs("PROGRAM=%s", program_name)) program_name = "crc32";
        for (int i = 0; i < WORDS; i++) mem[i] = 32'd0;
        $readmemh({"core/tests/performance/hex/", program_name, ".hex"}, mem);
        repeat (3) @(posedge clk);
        #1 rst = 0;
    end
endmodule
