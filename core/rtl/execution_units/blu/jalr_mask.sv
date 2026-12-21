`timescale 1ns/1ps

// =============================================================================
// Module : jalr_mask
// File   : core/rtl/execution_units/blu/jalr_mask.sv
// -----------------------------------------------------------------------------
// JALR target: clears bit 0 of rs1 + imm, as the RISC-V spec requires.
//
// Ports
//   addr    in  32   rs1 + imm (blu JALR adder)
//   target  out 32   {addr[31:1], 0}
//
// No hardware: bits 31:1 are wires and bit 0 is a constant 0.
// =============================================================================
module jalr_mask (
    input  logic [31:0] addr,
    output logic [31:0] target
);

    assign target = {addr[31:1], 1'b0};

endmodule
