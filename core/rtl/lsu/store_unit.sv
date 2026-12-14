`timescale 1ns/1ps

module store_unit (
    input logic mem_write,
    input logic [2:0] funct3,
    input logic [1:0] addr_lo,
    input logic [31:0] store_data,

    output logic [31:0] wdata,
    output logic [3:0] byte_en
);

    always_comb begin
        wdata = store_data;
        byte_en = 4'b0000;
        
        if (mem_write) begin
            case(funct3)
                3'b000: begin                                   // Store Byte
                    wdata = {4{store_data[7:0]}};
                    byte_en = 4'b0001 << addr_lo;
                end
                3'b001: begin
                    wdata = {2{store_data[15:0]}};              //Store Halfword
                    byte_en = addr_lo[1] ? 4'b1100 : 4'b0011;   // no misaligned access handled
                end
                3'b010: begin                                  // Store word
                    wdata = store_data; 
                    byte_en = 4'b1111;
                end 
                default: byte_en = 4'b0000;
            endcase
        end
    end
    
endmodule