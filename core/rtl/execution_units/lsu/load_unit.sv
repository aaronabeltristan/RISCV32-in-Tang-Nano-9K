`timescale 1ns/1ps

// =============================================================================
// Module : load_unit
// File   : core/rtl/execution_units/lsu/load_unit.sv
// -----------------------------------------------------------------------------
// Picks the byte or halfword a load asked for from the memory word and
// extends it to 32 bits.
//
// Ports
//   funct3     in   3   000 LB, 001 LH, 010 LW, 100 LBU, 101 LHU
//   addr_lo    in   2   addr[1:0], byte offset
//   rdata      in  32   word from memory
//   load_data  out 32   value for rd
//
// LB/LH sign-extend (0xFD -> 0xFFFFFFFD), LBU/LHU zero-extend
// (0xFD -> 0x000000FD). Halfwords use addr_lo[1] only (aligned).
// Used in MEM on the word that arrives one cycle after the request.
// Computed every cycle; it reaches rd only when result_src = load.
// =============================================================================
module load_unit (
    input logic [2:0] funct3,
    input logic [1:0] addr_lo,
    input logic [31:0] rdata,

    output logic [31:0] load_data
);
    always_comb begin
        load_data = 'x;    // invalid funct3 shows as X in simulation
        case (funct3)
            // Load Byte
            3'b000: begin 
                case (addr_lo)
                    2'b00: load_data = {{24{rdata[7]}}, rdata[7:0]};
                    2'b01: load_data = {{24{rdata[15]}}, rdata[15:8]};
                    2'b10: load_data = {{24{rdata[23]}}, rdata[23:16]};
                    2'b11: load_data = {{24{rdata[31]}}, rdata[31:24]}; 
                    default: load_data = 'x;
                endcase
            end
            // Load Halfword
            3'b001: load_data = addr_lo[1] ? {{16{rdata[31]}}, rdata[31:16]} : {{16{rdata[15]}}, rdata[15:0]};
            // Load Word
            3'b010: load_data = rdata;
            // Load Byte Unsigned
            3'b100: begin 
                case (addr_lo)
                    2'b00: load_data = {{24{1'b0}}, rdata[7:0]};
                    2'b01: load_data = {{24{1'b0}}, rdata[15:8]};
                    2'b10: load_data = {{24{1'b0}}, rdata[23:16]};
                    2'b11: load_data = {{24{1'b0}}, rdata[31:24]}; 
                    default: load_data = 'x;
                endcase
            end
            // Load Halfword Unsigned
            3'b101: load_data = addr_lo[1] ? {{16{1'b0}}, rdata[31:16]} : {{16{1'b0}}, rdata[15:0]};
            default: load_data = 'x;
        endcase
    end
    
endmodule