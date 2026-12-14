`timescale 1ns/1ps

module pc_adder (
    input logic [31:0] pc,
    output logic [31:0] pc_plus4
);
    assign pc_plus4 = pc + 32'd4;
endmodule