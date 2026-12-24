`timescale 1ns/1ps

// =============================================================================
// Module : data_ready_tb
// File   : core/sim/data_ready_tb.sv
// -----------------------------------------------------------------------------
// The data port with dmem_ready: two cores run the same program. The memory of the
// first is always ready; the memory of the second lets it wait. Both must do the
// same.
//
// Checks
//   - every register write, load and store of the second core, in order, against
//     the first
//   - no new request while one is not finished
//   - the second core needs the waited cycles more, and at most one for each
//     instruction that needs a word that waited (forwarded from WB, not from MEM)
//   - all registers and the data memory at the end
//
// Runs: no wait, always 1, random 0-3, random 0-40, and random with a reset in
// the middle of a wait. While a request is not finished, and while there is none,
// the read data is random; dmem_ready is random too while there is no request.
//
// Program: program7 and program8, or +HEX=<file> (must end in ECALL or in a jump
// to itself).
// =============================================================================

// one core with its two memories
module data_ready_system (
    input  logic        clk,
    input  logic        rst,
    input  int          mode,           // 0 none, 1 always 1, 2 random 0-3, 3 random 0-40
    output logic        write,          // register write, once per instruction
    output logic [4:0]  write_rd,
    output logic [31:0] write_data,
    output logic        access,         // data request
    output logic [31:0] access_addr,
    output logic [31:0] access_wdata,
    output logic [3:0]  access_be,
    output logic        finished,       // ECALL or a jump to itself is in MEM
    output int          waited,         // waited cycles
    output int          extra,          // stalls because a word that waited comes from WB
    output int          overlap         // requests while another one was not finished
);
    logic [31:0] imem [0:8191];
    logic [31:0] dmem [0:1023];

    logic [31:0] instruction_addr, instruction, addr, wdata, rdata;
    logic        instruction_en, read, ready;
    logic [3:0]  be;
    logic [31:0] garbage_or_ram;        // for dmem_rdata_fast

    rv32_core core (
        .clk              (clk),
        .rst              (rst),
        .if_instruction   (instruction),
        .pc_current       (),
        .instruction_addr (instruction_addr),
        .instruction_en   (instruction_en),
        .dmem_addr        (addr),
        .dmem_wdata       (wdata),
        .dmem_byte_en     (be),
        .dmem_read        (read),
        .dmem_ready       (ready),
        .dmem_rdata       (rdata),
        .dmem_rdata_fast  (garbage_or_ram)
    );

    always_ff @(posedge clk) if (instruction_en) instruction <= imem[instruction_addr[14:2]];

    // ---------- data memory with waits ----------
    logic        busy = 0;              // a request is being served
    int          left;                  // cycles it still waits
    logic [31:0] addr_q, wdata_q;
    logic [3:0]  be_q;
    logic [31:0] garbage;

    assign ready = busy ? (left == 0) : garbage[0];
    assign rdata = (busy && left == 0) ? dmem[addr_q[11:2]] : garbage;

    // the fast word is right only for an access that did not wait
    logic        first = 0;             // first cycle after the request
    assign garbage_or_ram = (first && left == 0) ? dmem[addr_q[11:2]] : ~garbage;
    always @(posedge clk) first <= !rst && !(busy && left != 0) && (read || be != 0);

    always @(posedge clk) begin
        garbage <= $urandom;
        if (rst) begin
            busy    <= 0;
            waited  <= 0;
            extra   <= 0;
            overlap <= 0;
        end else begin
            // not behind a taken branch: that instruction is flushed anyway
            if (core.mem_waited && core.mem_load_w && !core.mem_wait && !core.ex_busy && !core.ex_taken &&
                (core.sel_a_mem || core.sel_b_mem) && !((core.sel_a_ex || core.sel_b_ex) && core.ex_late_ok))
                extra <= extra + 1;
            if (busy && left != 0) begin
                left   <= left - 1;
                waited <= waited + 1;
                if (read || be != 0) overlap <= overlap + 1;
            end else begin
                if (busy)                       // finished in this cycle: do the store
                    for (int k = 0; k < 4; k++)
                        if (be_q[k]) dmem[addr_q[11:2]][8*k +: 8] = wdata_q[8*k +: 8];
                busy    <= read || be != 0;
                addr_q  <= addr;
                wdata_q <= wdata;
                be_q    <= be;
                case (mode)
                    0:       left <= 0;
                    1:       left <= 1;
                    2:       left <= $urandom_range(3);
                    default: left <= $urandom_range(40);
                endcase
            end
        end
    end

    // ---------- what the core does ----------
    assign write        = !rst && core.wb_reg_write && core.wb_rd != 0 && !core.mem_wait;
    assign write_rd     = core.wb_rd;
    assign write_data   = core.wb_result;
    assign access       = !rst && (read || be != 0);
    assign access_addr  = addr;
    assign access_wdata = wdata;
    assign access_be    = be;
    assign finished     = !rst && (core.mem_instruction == 32'h0000_0073 ||
                                   core.mem_instruction == 32'h0000_006F);
endmodule

module data_ready_tb;
    localparam int MAX_CYCLES = 40000;

    logic clk = 0;
    logic rst = 1, rst_b = 1;
    int   mode = 0;

    always #5 clk = ~clk;

    logic        a_write, b_write, a_access, b_access, a_fin, b_fin;
    logic [4:0]  a_rd, b_rd;
    logic [31:0] a_data, b_data, a_addr, b_addr, a_wdata, b_wdata;
    logic [3:0]  a_be, b_be;
    int          a_waited, b_waited, a_extra, b_extra, a_overlap, b_overlap;

    data_ready_system a (clk, rst,   0,    a_write, a_rd, a_data, a_access, a_addr, a_wdata, a_be, a_fin, a_waited, a_extra, a_overlap);
    data_ready_system b (clk, rst_b, mode, b_write, b_rd, b_data, b_access, b_addr, b_wdata, b_be, b_fin, b_waited, b_extra, b_overlap);

    // ---------- logs ----------
    logic [36:0] wlog [0:65535];        // register writes of a
    logic [67:0] mlog [0:65535];        // requests of a
    int na_w, nb_w, na_m, nb_m, cyc_a, cyc_b;
    logic done_a, done_b;
    int checks = 0, errors = 0;

    function automatic logic [31:0] lanes(input logic [31:0] d, input logic [3:0] be);
        return d & {{8{be[3]}}, {8{be[2]}}, {8{be[1]}}, {8{be[0]}}};
    endfunction

    task automatic check(input string name, input logic [67:0] got, input logic [67:0] want);
        checks++;
        if (got !== want) begin
            errors++;
            if (errors < 10) $display("ERROR mode %0d, %s: got %h, expected %h, time %0t", mode, name, got, want, $time);
        end
    endtask

    always @(posedge clk) if (!rst && !done_a) begin
        cyc_a++;
        if (a_write)  begin wlog[na_w] = {a_rd, a_data}; na_w++; end
        if (a_access) begin mlog[na_m] = {a_be, lanes(a_wdata, a_be), a_addr}; na_m++; end
        if (a_fin) done_a = 1;
    end

    logic compare = 0;                  // b runs after a, against its logs
    always @(posedge clk) if (!rst_b && compare && !done_b) begin
        cyc_b++;
        if (b_write) begin
            check("register write", {31'd0, b_rd, b_data}, {31'd0, wlog[nb_w]});
            nb_w++;
        end
        if (b_access) begin
            check("request", {b_be, lanes(b_wdata, b_be), b_addr}, mlog[nb_m]);
            nb_m++;
        end
        if (b_fin) done_b = 1;
    end

    task automatic fill();
        for (int i = 0; i < 1024; i++) begin
            a.dmem[i] = i * 32'h9E37_79B1;
            b.dmem[i] = i * 32'h9E37_79B1;
        end
    endtask

    task automatic run_b(input int m, input logic reset_in_wait);
        rst_b = 1; mode = m; compare = 0;
        repeat (3) @(posedge clk);
        for (int i = 0; i < 1024; i++) b.dmem[i] = i * 32'h9E37_79B1;
        #1 rst_b = 0;
        if (reset_in_wait) begin
            repeat (3) begin
                do begin @(posedge clk); #1; end while (!(b.core.mem_wait === 1'b1 && b.waited > 20));
                rst_b = 1;
                @(posedge clk); #1;
                check("reset during a wait", {67'd0, b.core.mem_wait}, 68'd0);
                @(posedge clk); #1 rst_b = 0;
            end
            rst_b = 1; @(posedge clk);
            for (int i = 0; i < 1024; i++) b.dmem[i] = i * 32'h9E37_79B1;
            #1 rst_b = 0;
        end
        nb_w = 0; nb_m = 0; cyc_b = 0; done_b = 0; compare = 1;
        while (!done_b && cyc_b < MAX_CYCLES) @(posedge clk);
        #1;
        check("finished",         {67'd0, done_b}, 68'd1);
        check("register writes",  nb_w, na_w);
        check("requests",         nb_m, na_m);
        // the added stall can cover one that would have come next, so extra is an
        // upper limit; without waits both are 0 and the count must be the same
        check("cycles, at least", cyc_b >= cyc_a + b_waited, 1);
        check("cycles, at most",  cyc_b <= cyc_a + b_waited + b_extra, 1);
        check("requests while waiting", b_overlap, 0);
        repeat (100) @(posedge clk);
        for (int i = 1; i < 32; i++)   check("register", b.core.u_regfile.gpr[i], a.core.u_regfile.gpr[i]);
        for (int i = 0; i < 1024; i++) check("data word", b.dmem[i], a.dmem[i]);
        if (reset_in_wait) $write("INFO   waits: mode %0d after resets", m);
        else               $write("INFO   waits: mode %0d", m);
        $display(", %0d cycles, %0d of them waited, %0d more stalls", cyc_b, b_waited, b_extra);
    endtask

    task automatic run_program(input string file);
        $display("INFO %s", file);
        for (int i = 0; i < 8192; i++) begin a.imem[i] = 32'h0000_006F; b.imem[i] = 32'h0000_006F; end   // jump to itself
        $readmemh(file, a.imem);
        $readmemh(file, b.imem);
        // register file: known start values, the same in both
        for (int i = 0; i < 32; i++) begin a.core.u_regfile.gpr[i] = 0; b.core.u_regfile.gpr[i] = 0; end
        rst = 1; rst_b = 1;
        repeat (3) @(posedge clk);
        fill();
        na_w = 0; na_m = 0; cyc_a = 0; done_a = 0;
        #1 rst = 0;
        while (!done_a && cyc_a < MAX_CYCLES) @(posedge clk);
        check("first core finished", {67'd0, done_a}, 68'd1);
        repeat (100) @(posedge clk);
        $display("INFO   always ready: %0d cycles, %0d register writes, %0d requests", cyc_a, na_w, na_m);
        for (int m = 0; m < 4; m++) begin
            for (int i = 0; i < 32; i++) b.core.u_regfile.gpr[i] = 0;
            run_b(m, 0);
        end
        for (int i = 0; i < 32; i++) b.core.u_regfile.gpr[i] = 0;
        run_b(3, 1);
    endtask

    string hex;
    initial begin
        if ($value$plusargs("HEX=%s", hex)) run_program(hex);
        else begin
            run_program("program/program7.hex");
            check("program7 passed", a.core.u_regfile.gpr[30], 1);
            run_program("program/program8.hex");
            check("program8 passed", a.core.u_regfile.gpr[30], 1);
        end
        if (errors == 0) $display("PASS: %0d checks, 0 errors", checks);
        else             $display("FAIL: %0d errors in %0d checks", errors, checks);
        $finish;
    end
endmodule
