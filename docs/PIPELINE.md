# Pipeline of the current core

**Folders:** `core/rtl/`, `core/rtl/hazard/` | **Modules:** `rv32_core`, `hazard_unit` | **Status:** Done: 5-stage RV32IM pipeline (IF, ID, EX, MEM, WB). Simulations pass; the standalone core meets 60 MHz with 0.794 ns setup uncertainty in all three place & route runs (+1.469 / +2.211 / +2.890 ns)

![rv32_core overview](diagrams/five-stage/rv32_core_block_diagram.svg)

The processor itself: control, datapath and hazard unit, but no memories. The instruction port connects to the instruction memory; the data port sends one request per cycle in EX and expects the read data exactly one cycle later. There is no ready or wait input. Every signal is shown in the detailed diagram:

![rv32_core detail](diagrams/five-stage/rv32_core_pipeline_diagram.svg)

## Ports

| Port | Dir | Width | Description |
|---|---|---|---|
| `clk` | in | 1 | Clock |
| `rst` | in | 1 | Synchronous reset, active high (PC -> `RESET_ADDR`, pipeline registers -> bubbles) |
| `if_instruction` | in | 32 | Instruction at `pc_current` (IF) |
| `pc_current` | out | 32 | PC of the instruction in IF (debug) |
| `instruction_addr` | out | 32 | Next fetch address: the redirect target on a redirect, else PC + 4; `RESET_ADDR` during reset |
| `instruction_en` | out | 1 | Instruction memory read enable: 0 during a stall, so the memory keeps the word of the held PC |
| `dmem_addr` | out | 32 | Data byte address, rs1 + imm from the lsu adder (EX) |
| `dmem_wdata` | out | 32 | Store data, placed in its byte lanes (EX) |
| `dmem_byte_en` | out | 4 | Byte-lane write enables; 0000 = no store (EX) |
| `dmem_read` | out | 1 | Read strobe: 1 for a load in EX (0 during reset) |
| `dmem_rdata` | in | 32 | Read word, one cycle after the request (used in MEM) |

Parameter `RESET_ADDR` (default 0): address of the first instruction.

## Stages

| Stage | Instances | Work |
|---|---|---|
| IF | `u_pc`, `u_if_pc_plus4`, `u_pc_mux` | PC register (holds on a stall), PC + 4, PC mux (PC + 4, or the redirect target from `pr_ex_mem`), then the reset select (`RESET_ADDR` during reset). Its output is the fetch address and the next PC |
| pr_if_id | `u_pr_if_id` | Instruction and PC; a second copy of the rs1 / rs2 numbers (`id_rs1_cmp`, `id_rs2_cmp`) for `hazard_unit` and the WB bypass compares |
| ID | `u_control`, `u_imm_gen`, `u_regfile`, WB bypass, `u_id_a_mux`, `u_id_b_mux` | Decode once (controls + micro-op); immediate; register read with the WB bypass; operand a (0 / rs1 / PC) and b (rs2 / imm); forwarding selects for EX |
| pr_id_ex | `u_pr_id_ex` | Instruction, PC, imm, operands a / b, forwarding selects, micro-op (`unit`, `alu_op`, `blu_op`, `lsu_op`, `mdu_op`), `reg_write`, `result_src` |
| EX | `u_ex_fwd_a`, `u_ex_fwd_b`, `u_alu`, `u_blu`, `u_lsu`, `u_mdu` | Forwarding F1 / F2, then the four execution units side by side (see below). The data request leaves here |
| pr_ex_mem | `u_pr_ex_mem` | Instruction, ALU result, link (PC + 4), MDU result, load size / sign and byte offset, redirect (`taken`, `target`), shift operands (`sh_a`, `sh_amt`, `sh_op`, `is_shift`), `reg_write`, `result_src` |
| MEM | `u_lsu` (MEM half), `u_shifter`, `u_result_mux` | Load lane select and extension on the word from the data memory; the shifter (shift instructions), whose result replaces the ALU result at input d0; result mux `mux4` (ALU or shift / load / PC + 4 / MDU); a redirect drives the PC mux |
| pr_mem_wb | `u_pr_mem_wb` | Result, `rd`, `reg_write` |
| WB | `u_regfile` write port | Register file write; the same value reaches ID through the WB bypass |
| all | `u_hazard_unit` | Forwarding selects, late-result stall (load or shift), multiply / divide hold, flushes |

The 32-bit instruction travels through `pr_if_id`, `pr_id_ex` and `pr_ex_mem`: EX and MEM take `rd` (`[11:7]`) from their own copy.

### Execution units (EX)

All four get the forwarded operands; the one-hot `unit` from `pr_id_ex` says which one owns the instruction ([datapath.md](design/datapath.md), [lsu.md](design/lsu.md), [mdu.md](design/mdu.md)).

| Unit | Computes | Result |
|---|---|---|
| `alu` | Arithmetic, logic, compares, LUI / AUIPC. Shifts only have their operands captured here; the shifter runs in MEM | `alu_res` in `pr_ex_mem`; `lt` (less-than) to the blu; for a shift, `sh_a` / `sh_amt` / `sh_op` |
| `blu` | Branch decision (`taken`: own equality compare, less-than from the alu), target (PC + imm, or (rs1 + imm) & ~1 for JALR), link PC + 4 | `taken`, `target`, `pc_plus4` in `pr_ex_mem` |
| `lsu` | EX: address rs1 + imm, store lanes, data request. MEM: load lane select and extension | Data request; `load_data` in MEM |
| `mdu` | Multiply (2 cycles: operands registered in the first) and divide (4, or 12 / 20 / 28 / 36 cycles) | `mdu_res` in `pr_ex_mem` |

## Hazard unit

| Hazard | Detection | Action |
|---|---|---|
| Data | An instruction 1 or 2 ahead writes a register the instruction in ID reads | Forward in EX: from `pr_ex_mem` (1 ahead: `alu_res` or `mdu_res`) or `pr_mem_wb` (2 ahead: any result, including load data). 3 ahead: WB bypass in ID. The nearer producer wins; x0 is never forwarded |
| Late result (load-use) | Load or shift in EX (`ex_late`) whose `rd` (not x0) equals rs1 or rs2 of the instruction in ID | Stall 1 cycle: PC and pr_if_id hold, bubble into pr_id_ex. Next cycle the load or shift is 2 ahead and its result comes from `pr_mem_wb` |
| Multiply / divide hold | Multiply in its setup cycle, or divide in EX not finished (`ex_busy` from the mdu) | PC, pr_if_id and pr_id_ex hold; a bubble enters pr_ex_mem every held cycle (multiply: 1 cycle) |
| Control | `mem_taken`: a taken branch, JAL or JALR, decided in EX and registered in `pr_ex_mem` | Flush pr_if_id, pr_id_ex and pr_ex_mem: 3-cycle penalty. The redirect wins over a stall. The wrong-path instruction in EX gets no data request and no divide start |

Multiply and divide results are forwarded from `pr_ex_mem` like ALU results: no stall after them. A shift result is not in `pr_ex_mem` (the shifter runs in MEM), so a shift takes the late-result stall like a load. `hazard_unit` works on register numbers and controls only (no data).

| Port | Dir | Width | Description |
|---|---|---|---|
| `id_rs1`, `id_rs2` | in | 5 | Registers read in ID (the `id_rs1_cmp` / `id_rs2_cmp` copies from `pr_if_id`) |
| `ex_rd`, `ex_reg_write`, `ex_late` | in | 5, 1, 1 | Register written by the instruction in EX; it writes; it is a load or a shift |
| `ex_busy` | in | 1 | A multiply in its setup cycle, or a divide in EX not finished |
| `mem_rd`, `mem_reg_write` | in | 5, 1 | Register written by the instruction in MEM |
| `mem_taken` | in | 1 | Redirect in MEM |
| `id_fwd_a`, `id_fwd_b` | out | 2 | Producer of rs1 / rs2: 01 = 1 ahead, 10 = 2 ahead, 00 = none |
| `stall_pc`, `stall_if_id` | out | 1 | Load-use stall or divide hold (not during a redirect) |
| `stall_id_ex` | out | 1 | Multiply / divide hold |
| `flush_if_id` | out | 1 | Redirect |
| `flush_id_ex` | out | 1 | Redirect, or load-use (not during a divide hold) |
| `flush_ex_mem` | out | 1 | Redirect, or divide hold (one bubble per held cycle) |
| `stall_ex_mem` | out | 1 | Tied 0 |

## Forwarding (EX)

ID picks the operands and computes the forwarding selects; EX applies them with one 4:1 mux per operand. Every forwarding source is a register.

| Select | Source | When |
|---|---|---|
| 00 | The field from `pr_id_ex` (register file after the WB bypass, PC, 0 or imm) | No producer 1 or 2 ahead, or the operand is PC / 0 / imm |
| 01 | `pr_ex_mem` `alu_res` | ALU instruction 1 ahead |
| 10 | `pr_ex_mem` `mdu_res` | Multiply or divide 1 ahead |
| 11 | `pr_mem_wb` result | Any instruction 2 ahead, including a load |

Operand a is forwarded only when `a_sel` = rs1, operand b only when `alu_src` = rs2: LUI, AUIPC and immediates have bits in the rs1 / rs2 fields that can look like a register just written, and the operand must stay 0, PC or the immediate.

The link value (PC + 4) of JAL / JALR is never forwarded from `pr_ex_mem`: when JAL / JALR reaches MEM, the instructions in IF, ID and EX are flushed, so the first instruction that reads `rd` is at least 4 behind.

## Datapath per instruction class

| Class | a (ID) | b (ID) | Unit (EX) | Result (MEM) | Next PC |
|---|---|---|---|---|---|
| R-type | rs1 | rs2 | alu | ALU | PC + 4 |
| I-type ALU | rs1 | imm (I) | alu | ALU | PC + 4 |
| Load | rs1 | imm (I) | lsu: rs1 + imm -> `dmem_addr` | load data | PC + 4 |
| Store | rs1 | rs2 (store data) | lsu: rs1 + imm (S) -> `dmem_addr`, lanes from rs2 | - | PC + 4 |
| Branch | rs1 | rs2 | blu: compare | - | taken ? PC + imm (B) : PC + 4 |
| JAL | - | - | blu | PC + 4 | PC + imm (J) |
| JALR | rs1 | imm (I) | blu: rs1 + imm | PC + 4 | (rs1 + imm) & ~1 |
| LUI | 0 | imm (U) | alu: ADD | ALU | PC + 4 |
| AUIPC | PC | imm (U) | alu: ADD | ALU | PC + 4 |
| M (MUL*, DIV*, REM*) | rs1 | rs2 | mdu | MDU | PC + 4 |
| FENCE, ECALL, EBREAK | - | - | none | - | PC + 4 (no effect) |

The lsu and blu take the immediate from its own field in `pr_id_ex`, so loads and JALR can carry imm in b without losing it.

## Timing of the core alone

The core has 200 port bits and the package 71 user pins, so for timing it was placed in a wrapper that drives every input from a register and captures every output in one. Results and conditions: [TIMING.md](TIMING.md).

## Design notes

- **Decode once, in ID:** `controller` gives the operand and write-back controls, `uop_decoder` the micro-op (which unit, and its operation). They travel with the instruction, so no decoder sits in EX ([control_unit.md](design/control_unit.md)).
- **Redirect from MEM:** the branch decision is registered in `pr_ex_mem` before it reaches the PC mux, so fetch starts from a register. Cost: one more flushed instruction (3-cycle penalty).
- **Fetch and stall:** the instruction memory reads `instruction_addr` on the edge that loads the PC (rising-edge fetch). During a stall the PC holds and `instruction_en` = 0, so the memory output keeps the word of the held PC.
- **Reset:** reset is the last select on the fetch address, so a reset that arrives while a redirect is in MEM still fetches `RESET_ADDR` (a 1-cycle reset is enough; `rv32_core_tb` tests it). Pipeline registers reset to bubbles; `reg_write` and the lsu strobes are also gated with `~rst`.
- **Read strobe:** `dmem_addr` changes every cycle; `dmem_read` marks real loads, so a device with read side effects can tell a real read from a passing address.
- **Held operands:** during a divide hold the forwarding sources move on, so a unit that holds EX must read its operands in its first EX cycle (the mdu does, in its setup cycle).
