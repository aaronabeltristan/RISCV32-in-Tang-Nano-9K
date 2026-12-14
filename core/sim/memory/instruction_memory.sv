`timescale 1ns/1ps

module instruction_memory #(parameter MEM_FILE="program/program1.hex") (
    input logic clk,
    input logic [31:0] address,
    output logic [31:0] instruction
);

    logic [31:0] memory [0:1023];
    logic [9:0] usable_address;

    assign usable_address = address[11:2];

    always_ff @(negedge clk) begin
        instruction <= memory[usable_address];
    end

    initial begin
        $readmemh(MEM_FILE, memory);
    end
    
endmodule