`timescale 1ns/1ps

module load_unit (
    input logic [2:0] funct3,
    input logic [1:0] addr_lo,
    input logic [31:0] rdata,

    output logic [31:0] load_data
);
    always_comb begin
        load_data = 'x;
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