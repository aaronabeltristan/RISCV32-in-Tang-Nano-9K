`timescale 1ns/1ps

// =============================================================================
// Module : operand_mux
// File   : core/rtl/datapath/operand_mux.sv
// -----------------------------------------------------------------------------
// Final operand of the next EX cycle, chosen at the end of ID. One instance for
// a, one for b. The result goes straight into pr_id_ex, so the EX units start
// from registers.
//
// At most one source is used; none = 0 (x0, or LUI for a).
//   s_arith   ex_arith   add / subtract result of the instruction now in EX
//   s_logic   ex_logic   and / or / xor result of the instruction now in EX
//   s_mem     mem_fwd    result of the instruction now in MEM (0 for a load)
//   s_load    load_w     word read by the LW now in MEM (set together with s_mem)
//   s_wb      wb_result  result of the instruction now in WB
//   s_rf      rf         register file
//   s_other   other      PC (a) or immediate (b)
// =============================================================================
module operand_mux (
    input  logic [31:0] ex_arith,
    input  logic [31:0] ex_logic,
    input  logic [31:0] mem_fwd,
    input  logic [31:0] load_w,
    input  logic [31:0] wb_result,
    input  logic [31:0] rf,
    input  logic [31:0] other,
    input  logic        s_arith,
    input  logic        s_logic,
    input  logic        s_mem,
    input  logic        s_load,
    input  logic        s_wb,
    input  logic        s_rf,
    input  logic        s_other,
    output logic [31:0] y
);
    // kept as written: the sum arrives last and must pass only the final step
    logic [31:0] near_res /* synthesis syn_keep=1 */;
    logic [31:0] far_res  /* synthesis syn_keep=1 */;
    logic        s_sum    /* synthesis syn_keep=1 */;

    assign s_sum    = s_arith;
    assign near_res = (mem_fwd & {32{s_mem}}) | (ex_logic  & {32{s_logic}});
    assign far_res  = (rf      & {32{s_rf}})  | (wb_result & {32{s_wb}}) | (other & {32{s_other}})
                    | (load_w  & {32{s_load}});

    assign y = (ex_arith & {32{s_sum}}) | near_res | far_res;

endmodule
