`timescale 1ns/1ps

// =============================================================================
// Module : lsu
// File   : core/rtl/execution_units/lsu/lsu.sv
// -----------------------------------------------------------------------------
// Load / store unit. Two halves, no registers of its own:
//   EX   address adder rs1 + imm, store_unit; the data request leaves here
//        (the data memory captures it at the rising edge)
//   MEM  load_unit on the word that comes back one cycle later
//
// Ports
//   rst           in   1   synchronous reset: no read or write strobe during reset
//   -- EX half --
//   valid         in   1   unit bit: load or store in EX (from pr_id_ex;
//                          0 for a bubble)
//   op            in   4   lsu_op {store, unsigned, size[1:0]}; [2:0] = funct3
//   rs1           in  32   base address (operand a)
//   rs2           in  32   store data (operand b)
//   imm           in  32   offset (I or S format)
//   dmem_addr     out 32   byte address rs1 + imm
//   dmem_wdata    out 32   store data, already in its byte lanes
//   dmem_byte_en  out  4   lanes written; 0000 = no store (there is no
//                          separate write strobe: a store is byte_en != 0000)
//   dmem_read     out  1   read strobe: load in EX
//   addr_lo       out  2   byte offset of the address, to pr_ex_mem for the
//                          load in MEM
//   -- MEM half --
//   mem_op        in   3   {unsigned, size[1:0]} of the load (pr_ex_mem)
//   mem_addr_lo   in   2   byte offset of the load (pr_ex_mem, from addr_lo)
//   dmem_rdata    in  32   word read, one cycle after the request
//   load_data     out 32   selected load value, extension bits still 0 (to pr_mem_wb)
//   load_sign     out  1   its extension bit
// =============================================================================
module lsu (
    input  logic        rst,

    // EX half
    input  logic        valid,
    input  logic [3:0]  op,
    input  logic [31:0] rs1,
    input  logic [31:0] rs2,
    input  logic [31:0] imm,
    output logic [31:0] dmem_addr,
    output logic [31:0] dmem_wdata,
    output logic [3:0]  dmem_byte_en,
    output logic        dmem_read,
    output logic [1:0]  addr_lo,

    // MEM half
    input  logic [2:0]  mem_op,
    input  logic [1:0]  mem_addr_lo,
    input  logic [31:0] dmem_rdata,
    output logic [31:0] load_data,
    output logic        load_sign
);

    // ---------- EX ----------
    pc_adder u_addr_adder (        // data address rs1 + imm
        .A   (rs1),
        .B   (imm),
        .out (dmem_addr)
    );

    // op[3] = store; op[2:0] = funct3 (size, unsigned)
    logic is_store, is_load;
    assign is_store = valid &  op[3];
    assign is_load  = valid & ~op[3];

    store_unit u_store_unit (
        .mem_write  (is_store & ~rst),     // no stores during reset
        .funct3     (op[2:0]),
        .addr_lo    (dmem_addr[1:0]),
        .store_data (rs2),
        .wdata      (dmem_wdata),
        .byte_en    (dmem_byte_en)
    );

    assign dmem_read = is_load & ~rst;     // no reads during reset
    assign addr_lo   = dmem_addr[1:0];     // to pr_ex_mem for the load

    // ---------- MEM ----------
    load_unit u_load_unit (
        .funct3    (mem_op),
        .addr_lo   (mem_addr_lo),
        .rdata     (dmem_rdata),
        .load_data (load_data),
        .sign      (load_sign)
    );

endmodule
