`timescale 1ns/1ps

// =============================================================================
// Module : data_interconnect_tb
// File   : memory/sim/data_interconnect_tb.sv
// -----------------------------------------------------------------------------
// data_interconnect with main_memory and a device that waits 0 to 6 cycles.
// Random loads and stores to both, sent as rv32_core sends them: a new request at
// the earliest in the cycle in which the one before is finished.
//
// Checks
//   - every load gives the value of the model: memory and device do not mix, also
//     when their low address bits are the same
//   - an access to the memory never waits; one to the device waits as long as the
//     device says
//   - the device sees each request once and unchanged until it is finished
//   - memory and device contents at the end
// =============================================================================
module data_interconnect_tb;
    logic clk = 0, rst = 1;
    always #5 clk = ~clk;

    logic [31:0] core_addr = 0, core_wdata = 0, core_rdata;
    logic [3:0]  core_byte_en = 0;
    logic        core_read = 0, core_ready;
    logic [31:0] ram_addr, ram_wdata, ram_rdata;
    logic [3:0]  ram_byte_en;
    logic        dev_valid, dev_ready;
    logic [31:0] dev_addr, dev_wdata, dev_rdata;
    logic [3:0]  dev_byte_en;

    data_interconnect dut (.*);

    main_memory u_memory (
        .clk          (clk),
        .instr_en     (1'b0),
        .instr_addr   (32'd0),
        .instr_rdata  (),
        .data_byte_en (ram_byte_en),
        .data_addr    (ram_addr),
        .data_wdata   (ram_wdata),
        .data_rdata   (ram_rdata)
    );

    int checks = 0, errors = 0;
    task automatic check(input string name, input logic [31:0] got, input logic [31:0] want);
        checks++;
        if (got !== want) begin
            errors++;
            if (errors < 10) $display("ERROR %s: got %h, expected %h, time %0t", name, got, want, $time);
        end
    endtask

    // ---------- device: 16 words, waits ----------
    logic [31:0] device [0:15];
    logic [31:0] noise;
    int          left = 0, dev_count = 0;

    assign dev_ready = dev_valid ? (left == 0) : noise[0];
    assign dev_rdata = (dev_valid && left == 0) ? device[dev_addr[5:2]] : noise;

    logic        seen = 0;              // the request was there in the last cycle, unfinished
    logic [67:0] seen_req;
    always @(posedge clk) begin
        noise <= $urandom;
        if (!rst && dev_valid) begin
            if (seen) begin
                checks++;
                if (seen_req !== {dev_byte_en, dev_wdata, dev_addr}) begin
                    errors++;
                    $display("ERROR device request changed while waiting, time %0t", $time);
                end
            end
            seen     <= (left != 0);
            seen_req <= {dev_byte_en, dev_wdata, dev_addr};
            if (left != 0) left <= left - 1;
            else begin
                dev_count <= dev_count + 1;
                for (int k = 0; k < 4; k++)
                    if (dev_byte_en[k]) device[dev_addr[5:2]][8*k +: 8] <= dev_wdata[8*k +: 8];
                left <= ($urandom_range(2) == 0) ? 0 : $urandom_range(6);
            end
        end
    end

    // ---------- model ----------
    logic [31:0] m_ram [0:15], m_dev [0:15];
    int sent_dev = 0;

    // the request before this one
    logic        p_busy = 0, p_read = 0, p_dev = 0;
    logic [31:0] p_want = 0;

    initial begin
        for (int i = 0; i < 16; i++) begin
            m_ram[i] = $urandom; m_dev[i] = $urandom; device[i] = m_dev[i];
            {u_memory.u_byte3.mem[i], u_memory.u_byte2.mem[i],
             u_memory.u_byte1.mem[i], u_memory.u_byte0.mem[i]} = m_ram[i];
        end
        repeat (3) @(posedge clk);
        #1 rst = 0;

        for (int n = 0; n < 40000; n++) begin
            logic [31:0] a, d;
            logic [3:0]  be;
            logic        rd, dev, idle;
            int          waits;
            idle = ($urandom_range(3) == 0);
            dev  = $urandom_range(1);
            rd   = $urandom_range(1);
            a    = {3'd0, dev, 22'd0, 4'($urandom), 2'($urandom)};
            d    = $urandom;
            be   = rd ? 4'd0 : 4'($urandom_range(15, 1));

            // no request while the one before waits; its end comes with ready = 1
            core_read = 0; core_byte_en = 0; core_addr = $urandom; core_wdata = $urandom;
            waits = 0;
            #1;
            while (p_busy && !core_ready) begin
                waits++;
                @(posedge clk); #1;
                #1;
            end
            if (p_busy && !p_dev) check("waits of a memory access", waits, 0);
            if (p_busy && p_read) check(p_dev ? "device load" : "memory load", core_rdata, p_want);

            // new request in the same cycle
            p_busy = !idle; p_read = rd; p_dev = dev;
            if (!idle) begin
                core_addr = a; core_wdata = d; core_byte_en = be; core_read = rd;
                p_want = dev ? m_dev[a[5:2]] : m_ram[a[5:2]];
                for (int k = 0; k < 4; k++) if (be[k]) begin
                    if (dev) m_dev[a[5:2]][8*k +: 8] = d[8*k +: 8];
                    else     m_ram[a[5:2]][8*k +: 8] = d[8*k +: 8];
                end
                if (dev) sent_dev++;
            end
            @(posedge clk); #1;
        end

        core_read = 0; core_byte_en = 0;
        repeat (20) @(posedge clk);
        #1;
        check("requests seen by the device", dev_count, sent_dev);
        for (int i = 0; i < 16; i++) begin
            check("memory word", {u_memory.u_byte3.mem[i], u_memory.u_byte2.mem[i],
                                  u_memory.u_byte1.mem[i], u_memory.u_byte0.mem[i]}, m_ram[i]);
            check("device word", device[i], m_dev[i]);
        end
        if (errors == 0) $display("PASS: %0d checks, 0 errors", checks);
        else             $display("FAIL: %0d errors in %0d checks", errors, checks);
        $finish;
    end
endmodule
