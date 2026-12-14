`timescale 1ns/1ps

module regfile (
    input logic clk,
    input logic reg_write,
    input logic [4:0] rs1,
    input logic [4:0] rs2,
    input logic [4:0] rd,
    input logic [31:0] wdata,

    output logic [31:0] rdata1,
    output logic [31:0] rdata2
);

    logic [31:0] gpr [0:31];

    always_ff @(posedge clk) begin
        if (reg_write & (rd != 5'd0)) gpr[rd] <= wdata;
    end

    assign rdata1 = (rs1 != 5'd0) ? gpr[rs1] : 32'd0;
    assign rdata2 = (rs2 != 5'd0) ? gpr[rs2] : 32'd0;
    
endmodule