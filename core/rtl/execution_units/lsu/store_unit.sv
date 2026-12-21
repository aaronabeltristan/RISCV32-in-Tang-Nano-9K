`timescale 1ns/1ps

// =============================================================================
// Module : store_unit
// File   : core/rtl/execution_units/lsu/store_unit.sv
// -----------------------------------------------------------------------------
// Turns SB/SH/SW into a 32-bit write: data in every lane it could go to,
// byte_en selects the lanes that are actually written.
//
// Ports
//   mem_write   in   1   store instruction
//   funct3      in   3   000 SB, 001 SH, 010 SW
//   addr_lo     in   2   addr[1:0], byte offset in the word
//   store_data  in  32   rs2
//   wdata       out 32   data to memory
//   byte_en     out  4   lane enables (bit n = bits [8n+7:8n])
//
//   funct3  wdata                 byte_en
//   SB      {4{store_data[7:0]}}   0001 << addr_lo
//   SH      {2{store_data[15:0]}}  addr_lo[1] ? 1100 : 0011
//   SW      store_data            1111
//   (no store or other funct3: byte_en = 0000)
// Little-endian. Replicating the data replaces a lane shifter.
// Used in EX: addr_lo comes from the lsu address adder (rs1 + imm).
// =============================================================================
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
                    wdata = {4{store_data[7:0]}};    // byte copied to all lanes; byte_en picks one
                    byte_en = 4'b0001 << addr_lo;    // one lane, chosen by the byte offset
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