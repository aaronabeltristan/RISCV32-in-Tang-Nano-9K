`timescale 1ns/1ps

// =============================================================================
// Module : regfile
// File   : core/rtl/datapath/regfile.sv
// -----------------------------------------------------------------------------
// 32 x 32-bit general-purpose registers x0..x31.
// Two asynchronous read ports (ID), one write port written on the rising
// edge (from WB).
//
// Ports
//   clk        in   1   clock
//   reg_write  in   1   write enable (wb_rf_write from pr_mem_wb)
//   rs1, rs2   in   5   read addresses
//   rd         in   5   write address
//   wdata      in  32   write data
//   rdata1     out 32   x[rs1]
//   rdata2     out 32   x[rs2]
//   raw1, raw2 out 32   the same without the x0 check; rv32_core uses these,
//                       operand_mux gives 0 for x0
//
// Notes
//   - x0: writes are blocked and reads return 0.
//   - Reading the register being written in the same cycle returns the old
//     value; operand_mux supplies the new value in that case.
//   - syn_ramstyle = "distributed_ram" keeps the array in LUT RAM with an
//     asynchronous read. Without it the array was mapped to block RAM, whose
//     read is synchronous, which does not match this RTL.
//     No reset loop (it would need 1,024 flip-flops).
// =============================================================================
module regfile (
    input logic clk,
    input logic reg_write,
    input logic [4:0] rs1,
    input logic [4:0] rs2,
    input logic [4:0] rd,
    input logic [31:0] wdata,

    output logic [31:0] rdata1,
    output logic [31:0] rdata2,
    output logic [31:0] raw1,       // as stored: not defined for x0
    output logic [31:0] raw2
);

    logic [31:0] gpr [0:31] /* synthesis syn_ramstyle = "distributed_ram" */;

    always_ff @(posedge clk) begin
        if (reg_write & (rd != 5'd0)) gpr[rd] <= wdata;    // writes to x0 are ignored
    end

    assign raw1   = gpr[rs1];
    assign raw2   = gpr[rs2];
    assign rdata1 = (rs1 != 5'd0) ? gpr[rs1] : 32'd0;    // x0 always reads 0 (asynchronous read)
    assign rdata2 = (rs2 != 5'd0) ? gpr[rs2] : 32'd0;    // x0 always reads 0 (asynchronous read)
    
endmodule