`timescale 1ns/1ps

// =============================================================================
// Module : data_interconnect
// File   : memory/rtl/data_interconnect.sv
// -----------------------------------------------------------------------------
// Sits between the data port of rv32_core and main_memory, and sends every request
// to the memory or to a second port, by address bit 28:
//   0x0000_0000 ..  memory: direct, never waits
//   0x1000_0000 ..  device port: from registers, may wait
// The instruction port of the core does not pass through here.
//
// Ports
//   clk             in   1   clock
//   rst             in   1   synchronous reset, active high
//   core_*                   data port of rv32_core (dmem_*)
//   ram_*                    data port of main_memory
//   dev_valid       out  1   1 = a request is on the device port; stays 1, with
//                            the other dev_ outputs unchanged, until dev_ready = 1
//   dev_addr        out 32   byte address
//   dev_byte_en     out  4   write enable of each byte, 0000 = read
//   dev_wdata       out 32   store data, already in its byte lanes
//   dev_ready       in   1   1 = finished in this cycle, 0 = wait
//   dev_rdata       in  32   read word, valid with dev_ready
//
// Device access, everything from registers:
//   cycle 0   the core makes the request
//   cycle 1   dev_valid = 1, the core waits; the device answers in this cycle or later
//   next      the core gets the answer
// So a device access waits at least one cycle, and one more for each cycle the
// device needs. An access to the memory never waits.
//
// A write counts in the cycle with dev_valid = 1 and dev_ready = 1. With no
// device, tie dev_ready to 1 and dev_rdata to 0; a device port that never gets
// ready stops the core. Address bits 31:29 are not looked at.
// =============================================================================
module data_interconnect (
    input  logic        clk,
    input  logic        rst,

    // core side
    input  logic [31:0] core_addr,
    input  logic [31:0] core_wdata,
    input  logic [3:0]  core_byte_en,
    input  logic        core_read,
    output logic        core_ready,
    output logic [31:0] core_rdata,

    // memory side
    output logic [31:0] ram_addr,
    output logic [31:0] ram_wdata,
    output logic [3:0]  ram_byte_en,
    input  logic [31:0] ram_rdata,

    // device side
    output logic        dev_valid,
    output logic [31:0] dev_addr,
    output logic [31:0] dev_wdata,
    output logic [3:0]  dev_byte_en,
    input  logic        dev_ready,
    input  logic [31:0] dev_rdata
);
    logic to_dev;
    assign to_dev = core_addr[28];

    // ---------- memory: a store to a device must not write it ----------
    assign ram_addr    = core_addr;
    assign ram_wdata   = core_wdata;
    assign ram_byte_en = core_byte_en & {4{~to_dev}};

    // ---------- device: request and answer are kept in registers ----------
    logic request;
    assign request = core_read | (core_byte_en != 4'b0000);

    // the core makes no request while dev_valid = 1, because it waits then
    always_ff @(posedge clk) begin
        if (rst)            dev_valid <= 1'b0;
        else if (dev_valid) dev_valid <= ~dev_ready;
        else                dev_valid <= request & to_dev;
    end

    always_ff @(posedge clk) begin
        if (!dev_valid) begin
            dev_addr    <= core_addr;
            dev_wdata   <= core_wdata;
            dev_byte_en <= core_byte_en;
        end
    end

    logic        answer;                // the answer of the device is in answer_data
    logic [31:0] answer_data;           // 0 when there is none

    always_ff @(posedge clk) begin
        if (rst || !dev_valid || !dev_ready) begin
            answer      <= 1'b0;
            answer_data <= 32'd0;
        end else begin
            answer      <= 1'b1;
            answer_data <= dev_rdata;
        end
    end

    // ---------- to the core ----------
    assign core_ready = ~dev_valid;
    assign core_rdata = (ram_rdata & {32{~answer}}) | answer_data;
endmodule
