`timescale 1ns/1ps

// =============================================================================
// Module : mux4
// File   : core/rtl/datapath/mux4.sv
// -----------------------------------------------------------------------------
// 4-input multiplexer, WIDTH bits.
//
// Parameters
//   WIDTH  data width (default 32)
//
// Ports
//   d0   in   WIDTH   selected when sel = 00
//   d1   in   WIDTH   selected when sel = 01
//   d2   in   WIDTH   selected when sel = 10
//   d3   in   WIDTH   selected when sel = 11
//   sel  in   2       select
//   y    out  WIDTH   output
// =============================================================================
module mux4 #(parameter int WIDTH = 32) (
    input  logic [WIDTH-1:0] d0,
    input  logic [WIDTH-1:0] d1,
    input  logic [WIDTH-1:0] d2,
    input  logic [WIDTH-1:0] d3,
    input  logic [1:0]       sel,
    output logic [WIDTH-1:0] y
);

    always_comb begin
        case (sel)
            2'b00:   y = d0;
            2'b01:   y = d1;
            2'b10:   y = d2;
            default: y = d3;
        endcase
    end

endmodule
