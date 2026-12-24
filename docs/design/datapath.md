# Datapath

**Folder:** `core/rtl/datapath/` (execution units in `core/rtl/execution_units/`) | **Status:** Done

![datapath detail](../diagrams/five-stage/datapath_diagram.svg)

The diagram shows the parts the core diagram draws as single blocks: the final operand choice in ID and what each unit in EX gets. The load / store unit and the multiply / divide unit have their own pages: [lsu.md](lsu.md), [mdu.md](mdu.md).

| Module | Folder | Type | Role | Stage |
|---|---|---|---|---|
| `program_counter` | `datapath/` | 32 FF | PC of the instruction in IF; holds on a stall | IF |
| `pc_adder` | `datapath/` | combinational | 32-bit adder: PC + 4, PC + imm, rs1 + imm | IF, EX |
| `mux2` | `datapath/` | combinational | 2-input mux, `WIDTH` parameter (PC mux) | IF |
| `operand_mux` | `datapath/` | combinational | Final operand a or b, forwarding included | ID |
| `pr_if_id`, `pr_id_ex`, `pr_ex_mem`, `pr_mem_wb` | `datapath/` | FF | Pipeline registers | between stages |
| `imm_generator` | `datapath/` | combinational | 32-bit immediate | ID |
| `regfile` | `datapath/` | 32 x 32 distributed RAM | x0-x31 | read ID, write WB |
| `alu` | `execution_units/alu/` | combinational | Arithmetic, logic, compares (no shifts) | EX |
| `shifter_ex`, `shifter_mem` | `execution_units/alu/` | combinational | SLL / SRL / SRA in two halves | EX, MEM |
| `blu` | `execution_units/blu/` | combinational | Branch decision, targets, link value | EX |
| `branch_comparator`, `branch_logic`, `jalr_mask` | `execution_units/blu/` | combinational | Inside the blu | EX |
| `lsu`, `store_unit`, `load_unit` | `execution_units/lsu/` | combinational | Data request (EX), load data and extension bit (MEM), see [lsu.md](lsu.md) | EX, MEM |
| `mdu`, `divider` | `execution_units/mdu/` | DSP + logic + FF | Multiply / divide (M extension), see [mdu.md](mdu.md) | EX |

## program_counter

| Port | Dir | Width | Description |
|---|---|---|---|
| `clk`, `rst` | in | 1 | Clock, synchronous reset (active high) |
| `stall` | in | 1 | 1 = hold the PC (late result, multiply / divide hold or memory wait) |
| `pc_next` | in | 32 | Fetch address from rv32_core (PC mux, then the reset select) |
| `pc_curr` | out | 32 | Current PC |

Rising edge: `rst` -> `RESET_ADDR` (default 0), else if not `stall` -> `pc_next`. No alignment check.

## pc_adder

`out = A + B` (32 bits, carry discarded).

| Instance | Stage | Computes | Used for |
|---|---|---|---|
| `u_if_pc_plus4` (core) | IF | PC + 4 | Next sequential PC |
| `u_blu/u_pc_plusimm` | EX | PC + imm | Branch and JAL target |
| `u_blu/u_pc_plus4` | EX | PC + 4 | JAL / JALR link value |
| `u_blu/u_jalr_adder` | EX | rs1 + imm | JALR target (before the bit-0 mask) |
| `u_lsu/u_addr_adder` | EX | rs1 + imm | Load / store address and byte offset |

## Pipeline registers

All four are synchronous; `rst` loads a bubble, else `pipeline_flush` loads a bubble, else if not `pipeline_stall` they load. Reset and flush win over stall. In `pr_if_id` and `pr_id_ex` a flush clears only the fields that cause an effect (opcode bits; in `pr_id_ex` also `unit`, `blu_op`, `reg_write`, `result_src` and the forwarding flags); their data fields keep loading, since a bubble never uses them. While the memory waits, all four hold. `pr_ex_mem` clears the instruction, the register write with its flag, `load_sub`, `mem_access` and `taken`; its result fields are 0 for every instruction that does not use them. `pr_mem_wb` clears everything.

| Register | Carries | Flush from | Stall from |
|---|---|---|---|
| `pr_if_id` | instruction, PC, own rs1 / rs2 numbers for the register file; from `early_decode`: operand kinds, immediate format, late flag | redirect | late result, multiply / divide hold, memory wait |
| `pr_id_ex` | instruction, PC, imm, final operands a / b, `unit`, `alu_op`, `blu_op`, `lsu_op`, `mdu_op`, `reg_write`, `result_src`, forwarding flags | redirect, or late result (not during a hold) | multiply / divide hold, memory wait |
| `pr_ex_mem` | instruction, `alu_res`, link (PC + 4; bit 0 = SLT result), `mdu_res`, half-done shift, load size / sign and byte offset, `taken`, `target`, `reg_write` | redirect, or multiply / divide hold (one bubble per held cycle) | memory wait |
| `pr_mem_wb` | loaded data and its extension bits, result of everything else, `rd`, `reg_write` | tied 0 | memory wait |

The data memory request (address, store data, strobes) is not in `pr_ex_mem`: it leaves directly from EX and is captured by the data memory at the same edge.

## Operand choice and forwarding (end of ID)

One `operand_mux` for a and one for b. At most one source is used; with none the operand is 0.

| Select | Source | Operand a | Operand b |
|---|---|---|---|
| `s_arith`, `s_logic` | alu, instruction in EX | rs1, producer 1 ahead | rs2, producer 1 ahead |
| `s_mem`, `s_load` | result in MEM, or the LW word | rs1, 2 ahead | rs2, 2 ahead |
| `s_wb` | `pr_mem_wb` result | rs1, 3 ahead | rs2, 3 ahead |
| `s_rf` | register file | rs1, no producer in the pipeline | rs2, same |
| `s_other` | PC / immediate | PC (AUIPC) | immediate |

The selects come from `hazard_unit`; `s_other` comes from `early_decode`. The add result arrives last, so it has its own input to the final OR. The output goes straight into `pr_id_ex`, and every EX unit uses it from there.

## mux2

`sel` 0 / 1 gives d0 / d1.

## imm_generator

| imm_src | Format | Immediate | Range | Used by |
|---|---|---|---|---|
| 000 | I | `{{20{i[31]}}, i[31:20]}` | -2048 ... 2047 | ALU immediates, loads, JALR |
| 001 | S | `{{20{i[31]}}, i[31:25], i[11:7]}` | -2048 ... 2047 | Stores |
| 010 | B | `{{20{i[31]}}, i[7], i[30:25], i[11:8], 0}` | -4096 ... 4094 | Branches |
| 011 | J | `{{12{i[31]}}, i[19:12], i[20], i[30:21], 0}` | +/-1 MiB | JAL |
| 100 | U | `{i[31:12], 12'd0}` | upper 20 bits | LUI, AUIPC |

The sign bit is always `instr[31]`; B and J targets are even, so bit 0 is implied.

## regfile

| Port | Dir | Width | Description |
|---|---|---|---|
| `clk` | in | 1 | Clock |
| `reg_write` | in | 1 | Write enable (from `pr_mem_wb`, WB) |
| `rs1`, `rs2` | in | 5 | Read addresses (ID) |
| `rd` | in | 5 | Write address (WB) |
| `wdata` | in | 32 | Write data (WB result) |
| `rdata1`, `rdata2` | out | 32 | Asynchronous reads, 0 for x0 |
| `raw1`, `raw2` | out | 32 | The same without the x0 check; the core uses these, because `operand_mux` gives 0 for x0 |

- Write on the rising edge when `reg_write = 1` and `rd != 0`; reads return 0 for x0.
- Reading the register WB writes in the same cycle returns the old value; `operand_mux` supplies the new value.
- **`syn_ramstyle = "distributed_ram"`:** keeps the array in LUT RAM (32 RAM16) with an asynchronous read. Without it the array was mapped to block RAM, whose read is synchronous, which does not match the RTL. No reset loop.

## alu

| Port | Dir | Width | Description |
|---|---|---|---|
| `A`, `B` | in | 32 | Operands from `pr_id_ex` |
| `alu_ctl` | in | 10 | `alu_op` from `pr_id_ex` ([control_unit.md](control_unit.md#alu_ctrl)) |
| `out` | out | 32 | Result (`alu_res` in `pr_ex_mem`) |
| `zero` | out | 1 | `out == 0` (unused) |
| `lt` | out | 1 | A < B, unsigned when `alu_ctl[8]` = 1, else signed |
| `borrow`, `lt_same`, `lt_sign` | out | 1 | The parts of `lt`: `lt = (borrow & lt_same) \| lt_sign`. The borrow is ready last, so SLT and the branches finish with it in one step |
| `sum`, `logic_out` | out | 32 | Add / subtract and logic results, for forwarding |

All groups are computed in parallel; each one is 0 unless it is selected, and the result is their OR. Shifts are not computed here: for a shift (`alu_ctl[3]` or `[4]`) no group is selected and the result is 0; the shifter produces the value (see below):

| Group | alu_ctl | Computes | Instructions |
|---|---|---|---|
| arith | [0], SUB = [5] | `SUB ? A - B : A + B`: one adder / subtractor | ADD, ADDI, SUB, LUI, AUIPC |
| logic | [7:6] | 00 none, 01 `A & B`, 10 `A \| B`, 11 `A ^ B` | AND(I), OR(I), XOR(I) |
| cmp | [2], UNSIGNED = [8] | Less-than from the same subtraction: the borrow, or for a signed compare with different signs the sign of A. The branches use the same parts | SLT(I), SLTU(I) |

An unused `alu_op` selects no group (result 0). RISC-V has no carry, overflow or negative flags.

## shifter

SLL / SRL / SRA and the immediate forms, in two halves with one right shifter. A left shift is a right shift of the bit-reversed value, reversed back at the end.

| Half | Stage | Work |
|---|---|---|
| `shifter_ex` | EX | Reverse for SLL, shift by 0 / 8 / 16 / 24, then by 0 / 2 / 4 / 6; `fill` = sign bit for SRA |
| `shifter_mem` | MEM | Shift by 0 or 1, reverse back for SLL |

The value between the halves is registered in `pr_ex_mem` and is 0 for every other instruction, so MEM can OR the shift result with the others. An instruction right behind a shift that uses its result waits one cycle.

## blu

Branch unit (EX), combinational. `op` is `blu_op`; it is 0 for every other instruction and for a bubble, so `taken` is 0 then.

| Port | Dir | Width | Description |
|---|---|---|---|
| `op` | in | 4 | 0000 none, 0001 JAL, 0010 BEQ, 0011 BNE, 0100 BLT / BLTU, 0101 BGE / BGEU, 1001 JALR |
| `borrow`, `lt_same`, `lt_sign` | in | 1 | rs1 < rs2 in three parts, signed or unsigned, from the ALU (same operands) |
| `rs1`, `rs2` | in | 32 | Operands from `pr_id_ex` |
| `pc`, `imm` | in | 32 | PC and immediate of the instruction in EX |
| `taken` | out | 1 | Redirect: branch taken, JAL or JALR (registered in `pr_ex_mem`) |
| `target` | out | 32 | `(rs1 + imm) & ~1` for JALR, else PC + imm |
| `link` | out | 32 | PC + 4: rd value of JAL / JALR |

| Part | Role |
|---|---|
| `branch_comparator` | rs1 != rs2 in two halves: `ne_lo` (bits 15:0), `ne_hi` (bits 31:16) |
| `branch_logic` | `op[2]` picks less-than or equality / jump, `op[0]` inverts the condition: `taken`. Everything but the borrow is prepared first |
| `u_pc_plusimm`, `u_pc_plus4`, `u_jalr_adder` | PC + imm, PC + 4, rs1 + imm |
| `jalr_mask` | Clears bit 0 of rs1 + imm (the spec requires it); wires only |
| target mux | `op[3]` (JALR) ? JALR target : PC + imm |
