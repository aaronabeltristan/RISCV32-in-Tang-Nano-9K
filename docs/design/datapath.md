# Datapath

**Folder:** `core/rtl/datapath/` (execution units in `core/rtl/execution_units/`) | **Status:** Done

![datapath detail](../diagrams/five-stage/datapath_diagram.svg)

The diagram shows the parts the core diagram draws as single blocks: operand choice in ID, forwarding in EX and the insides of the alu and blu. The load / store unit and the multiply / divide unit have their own pages: [lsu.md](lsu.md), [mdu.md](mdu.md).

| Module | Folder | Type | Role | Stage |
|---|---|---|---|---|
| `program_counter` | `datapath/` | 32 FF | PC of the instruction in IF; holds on a stall | IF |
| `pc_adder` | `datapath/` | combinational | 32-bit adder: PC + 4, PC + imm, rs1 + imm | IF, EX |
| `mux2` / `mux3` / `mux4` | `datapath/` | combinational | 2- / 3- / 4-input mux, `WIDTH` parameter | all |
| `pr_if_id`, `pr_id_ex`, `pr_ex_mem`, `pr_mem_wb` | `datapath/` | FF | Pipeline registers | between stages |
| `imm_generator` | `datapath/` | combinational | 32-bit immediate | ID |
| `regfile` | `datapath/` | 32 x 32 distributed RAM | x0-x31 | read ID, write WB |
| `alu` | `execution_units/alu/` | combinational | Arithmetic, logic, compares (no shifts) | EX |
| `shifter` | `execution_units/alu/` | combinational | SLL / SRL / SRA, on operands captured in `pr_ex_mem` | MEM |
| `blu` | `execution_units/blu/` | combinational | Branch decision, targets, link value | EX |
| `branch_comparator`, `branch_logic`, `jalr_mask` | `execution_units/blu/` | combinational | Inside the blu | EX |
| `lsu`, `store_unit`, `load_unit` | `execution_units/lsu/` | combinational | Data request (EX), load data (MEM), see [lsu.md](lsu.md) | EX, MEM |
| `mdu`, `divider` | `execution_units/mdu/` | DSP + logic + FF | Multiply / divide (M extension), see [mdu.md](mdu.md) | EX |

## program_counter

| Port | Dir | Width | Description |
|---|---|---|---|
| `clk`, `rst` | in | 1 | Clock, synchronous reset (active high) |
| `stall` | in | 1 | 1 = hold the PC (load-use stall or divide hold) |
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

All four are synchronous; `rst` loads a bubble, else `pipeline_flush` loads a bubble, else if not `pipeline_stall` they load. Reset and flush win over stall. In `pr_if_id` and `pr_id_ex` a flush clears only the fields that cause an effect (opcode bits; in `pr_id_ex` also `unit`, `blu_op`, `reg_write`, `result_src`); their data fields keep loading, since a bubble never uses them. `pr_ex_mem` and `pr_mem_wb` clear everything.

| Register | Carries | Flush from | Stall from |
|---|---|---|---|
| `pr_if_id` | instruction, PC, a second copy of the rs1 / rs2 numbers (`id_rs1_cmp`, `id_rs2_cmp`) for `hazard_unit` and the WB bypass compares; the instruction fields address the register file | redirect | load-use stall, divide hold |
| `pr_id_ex` | instruction, PC, imm, operands a / b, forwarding selects, `unit`, `alu_op`, `blu_op`, `lsu_op`, `mdu_op`, `reg_write`, `result_src` | redirect, or load-use (not during a divide hold) | divide hold |
| `pr_ex_mem` | instruction, `alu_res`, link (PC + 4), `mdu_res`, load size / sign and byte offset, `taken`, `target`, `reg_write`, `result_src` | redirect, or divide hold (one bubble per held cycle) | tied 0 |
| `pr_mem_wb` | result, `rd`, `reg_write` | tied 0 | tied 0 |

The data memory request (address, store data, strobes) is not in `pr_ex_mem`: it leaves directly from EX and is captured by the data memory at the same edge.

## Operand choice (ID) and forwarding (EX)

| Step | Where | Instance | Inputs | Select |
|---|---|---|---|---|
| WB bypass | ID | (assign) | register file output, or `wb_result` when WB writes the same register (not x0) | register numbers |
| Operand a | ID | `u_id_a_mux` (mux3) | 0 / rs1 / PC | `a_sel` |
| Operand b | ID | `u_id_b_mux` (mux2) | rs2 / imm | `alu_src` |
| F1 (a) | EX | `u_ex_fwd_a` (mux4) | a / `pr_ex_mem` `alu_res` / `pr_ex_mem` `mdu_res` / `pr_mem_wb` result | `fwd_a` from `pr_id_ex` |
| F2 (b) | EX | `u_ex_fwd_b` (mux4) | b / same three | `fwd_b` from `pr_id_ex` |

The forwarding selects are computed in ID from `hazard_unit`'s `id_fwd_a` / `id_fwd_b` and registered in `pr_id_ex`. They are 00 unless the operand is a register (`a_sel` = rs1, `alu_src` = rs2), so a forwarded value never replaces PC, 0 or an immediate. The F1 / F2 outputs feed all four execution units.

## mux2 / mux3 / mux4

| Module | Select | Output |
|---|---|---|
| `mux2` | 0 / 1 | d0 / d1 |
| `mux3` | 00 / 01 / 10 / 11 | d0 / d1 / d2 / `'x` (never selected) |
| `mux4` | 00 / 01 / 10 / 11 | d0 / d1 / d2 / d3 |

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
| `rdata1`, `rdata2` | out | 32 | Asynchronous reads |

- Write on the rising edge when `reg_write = 1` and `rd != 0`; reads return 0 for x0.
- Reading the register WB writes in the same cycle returns the old value; the WB bypass in the core supplies the new value.
- **`syn_ramstyle = "distributed_ram"`:** keeps the array in LUT RAM (32 RAM16) with an asynchronous read. Without it the array was mapped to block RAM, whose read is synchronous, which does not match the RTL. No reset loop.

## alu

| Port | Dir | Width | Description |
|---|---|---|---|
| `A`, `B` | in | 32 | Forwarded operands (F1 / F2) |
| `alu_ctl` | in | 10 | `alu_op` from `pr_id_ex` ([control_unit.md](control_unit.md#alu_ctrl)) |
| `out` | out | 32 | Result (`alu_res` in `pr_ex_mem`) |
| `zero` | out | 1 | `out == 0` (unused) |
| `lt` | out | 1 | A < B, unsigned when `alu_ctl[8]` = 1, else signed: SLT / SLTU and the blu |

All groups are computed in parallel; each one is 0 unless it is selected, and the result is their OR. Shifts are not computed here: for a shift (`alu_ctl[3]` or `[4]`) no group is selected and the result is 0; the shifter in MEM produces the value (see below):

| Group | alu_ctl | Computes | Instructions |
|---|---|---|---|
| arith | [0], SUB = [5] | `SUB ? A - B : A + B`: one adder / subtractor | ADD, ADDI, SUB, LUI, AUIPC |
| logic | [7:6] | 00 none, 01 `A & B`, 10 `A \| B`, 11 `A ^ B` | AND(I), OR(I), XOR(I) |
| cmp | [2], UNSIGNED = [8] | `lt` = borrow of `A - B` (unsigned less-than); for a signed compare the two sign bits are exchanged first. The branches use the same flag | SLT(I), SLTU(I) |

An unused `alu_op` selects no group (result 0). RISC-V has no carry, overflow or negative flags.

## shifter

SLL / SRL / SRA and the immediate forms, in MEM. At the end of EX, `pr_ex_mem` captures the operands: `sh_a` = F1 output, `sh_amt` = F2 output [4:0], `sh_op` = {`alu_ctl[3]` (sll), `alu_ctl[9]` (sra)}, `is_shift` = unit alu and (`alu_ctl[3]` or `[4]`). In MEM the shifter result replaces `alu_res` at result-mux input d0 (`mem_alu_sh = mem_is_shift ? shifter : mem_alu_res`); `result_src` stays 00.

| Port | Dir | Width | Description |
|---|---|---|---|
| `a` | in | 32 | Value to shift (`mem_sh_a`) |
| `shamt` | in | 5 | Shift amount (`mem_sh_amt`) |
| `op_sll`, `op_sra` | in | 1 | Shift left; arithmetic right shift (used when `op_sll` = 0) |
| `y` | out | 32 | `a << shamt`, or one 33-bit arithmetic right shift with fill bit `op_sra & a[31]` |

**Why in MEM:** the shifter and a 5-way result select were the deepest logic in the single-cycle EX loop (forwarding mux -> ALU -> `pr_ex_mem` -> forwarding mux). A shift result is therefore late like load data: an instruction right behind a shift that reads its rd stalls one cycle (`ex_late`, see [core.md](../PIPELINE.md)). On the official tests this costs 55 cycles of 15,970 (CPI 1.146 -> 1.150).

## blu

Branch unit (EX), combinational. `op` is `blu_op`; it is 0 for every other instruction and for a bubble, so `taken` is 0 then.

| Port | Dir | Width | Description |
|---|---|---|---|
| `op` | in | 4 | 0000 none, 0001 JAL, 0010 BEQ, 0011 BNE, 0100 BLT / BLTU, 0101 BGE / BGEU, 1001 JALR |
| `lt` | in | 1 | rs1 < rs2, signed or unsigned, from the ALU (same operands) |
| `rs1`, `rs2` | in | 32 | Forwarded operands (F1 / F2) |
| `pc`, `imm` | in | 32 | PC and immediate of the instruction in EX |
| `taken` | out | 1 | Redirect: branch taken, JAL or JALR (registered in `pr_ex_mem`) |
| `target` | out | 32 | `(rs1 + imm) & ~1` for JALR, else PC + imm |
| `link` | out | 32 | PC + 4: rd value of JAL / JALR |

| Part | Role |
|---|---|
| `branch_comparator` | rs1 != rs2 in two halves: `ne_lo` (bits 15:0), `ne_hi` (bits 31:16) |
| `branch_logic` | `op[2]` picks less-than or equality / jump, `op[0]` inverts the condition: `taken` |
| `u_pc_plusimm`, `u_pc_plus4`, `u_jalr_adder` | PC + imm, PC + 4, rs1 + imm |
| `jalr_mask` | Clears bit 0 of rs1 + imm (the spec requires it); wires only |
| target mux | `op[3]` (JALR) ? JALR target : PC + imm |
