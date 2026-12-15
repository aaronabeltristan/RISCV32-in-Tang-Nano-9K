`timescale 1ns/1ps

// =============================================================================
// Module : mux2
// File   : core/rtl/datapath/mux2.sv
// -----------------------------------------------------------------------------
// 2-input multiplexer, WIDTH bits.
//
// Parameters
//   WIDTH  data width (default 32)
//
// Ports
//   d0   in   WIDTH   selected when sel = 0
//   d1   in   WIDTH   selected when sel = 1
//   sel  in   1       select
//   y    out  WIDTH   output
// =============================================================================
module mux2 #(parameter int WIDTH = 32) (
    input  logic [WIDTH-1:0] d0,
    input  logic [WIDTH-1:0] d1,
    input  logic             sel,
    output logic [WIDTH-1:0] y
);

    assign y = sel ? d1 : d0;

endmodule
