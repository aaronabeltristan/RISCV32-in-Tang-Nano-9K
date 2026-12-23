# Pipeline of the current core

**Folders:** `core/rtl/`, `core/rtl/hazard/` | **Modules:** `rv32_core`, `hazard_unit` | **Status:** Done: 5-stage RV32IM pipeline (IF, ID, EX, MEM, WB). Simulations pass; the standalone core meets 60 MHz with 2.000 ns setup uncertainty in all three place & route runs (+2.847 / +3.185 / +3.390 ns)

![rv32_core overview](diagrams/five-stage/rv32_core_block_diagram.svg)

The processor itself: control, datapath and hazard unit, but no memories. The instruction port connects to the instruction memory; the data port sends one request per cycle in EX and expects the read data exactly one cycle later. There is no ready or wait input. [memory.md](design/memory.md) describes a memory that fits. Every signal between the stages is shown in the detailed diagram; the operand path alone is in the [datapath diagram](diagrams/five-stage/datapath_diagram.svg).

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
| IF | `u_pc`, `u_if_pc_plus4`, `u_pc_mux`, `u_early_decode` | PC register (holds on a stall), PC + 4, PC mux (PC + 4, or the redirect target from `pr_ex_mem`), then the reset select (`RESET_ADDR` during reset). Its output is the fetch address and the next PC. `early_decode`: operand kinds, immediate format, "late result" flag |
| pr_if_id | `u_pr_if_id` | Instruction, PC, the controls from `early_decode`, register file addresses |
| IF -> ID | `u_operand_match` | Compares the register numbers in IF and keeps the match flags for ID |
| ID | `u_control`, `u_imm_gen`, `u_regfile`, `u_id_a_mux`, `u_id_b_mux` | Decode (controls + micro-op); immediate; register read; final operands a (0 / rs1 / PC) and b (rs2 / imm), forwarding included |
| pr_id_ex | `u_pr_id_ex` | Instruction, PC, imm, final operands a / b, micro-op (`unit`, `alu_op`, `blu_op`, `lsu_op`, `mdu_op`), `reg_write`, `result_src` |
| EX | `u_alu`, `u_blu`, `u_lsu`, `u_mdu`, `u_shifter_ex` | The four execution units side by side (see below) and the first half of a shift. The data request leaves here |
| pr_ex_mem | `u_pr_ex_mem` | Instruction, ALU result, link (PC + 4; bit 0 holds the SLT result), MDU result, half-done shift, load size / sign and byte offset, redirect (`taken`, `target`), `reg_write`. The ALU, link, MDU and shift fields are 0 when their instruction is not in MEM |
| MEM | `u_lsu` (MEM half), `u_shifter_mem` | Load lane select and extension bit; second half of a shift; the other results are joined by an OR, because the unused ones are 0; a redirect drives the PC mux |
| pr_mem_wb | `u_pr_mem_wb` | Loaded data and its extension bits, result of everything else (each 0 when not used), `rd`, `reg_write` |
| WB | `u_regfile` write port | Loaded data or the other result, joined by an OR, and the extension bits; register file write; the same value goes to the operand muxes in ID |
| all | `u_hazard_unit` | Operand sources, late-result stall, multiply / divide hold, flushes |

The 32-bit instruction travels through `pr_if_id`, `pr_id_ex` and `pr_ex_mem`: EX and MEM take `rd` (`[11:7]`) from their own copy.

### Execution units (EX)

All four get the operands from `pr_id_ex`; the one-hot `unit` from `pr_id_ex` says which one owns the instruction ([datapath.md](design/datapath.md), [lsu.md](design/lsu.md), [mdu.md](design/mdu.md)).

| Unit | Computes | Result |
|---|---|---|
| `alu` | Arithmetic, logic, compares, LUI / AUIPC. Shifts are done next to it: shift by 8s and 2s in EX, by 1 in MEM | `alu_res` in `pr_ex_mem`; add / subtract and logic also straight to ID; the parts of the less-than to the blu |
| `blu` | Branch decision (`taken`: own equality compare, less-than from the alu subtraction), target (PC + imm, or (rs1 + imm) & ~1 for JALR), link PC + 4 | `taken`, `target`, `pc_plus4` in `pr_ex_mem` |
| `lsu` | EX: address rs1 + imm, store lanes, data request. MEM: load lane select and extension bit | Data request; `load_data`, `load_sign` in MEM |
| `mdu` | Multiply (2 cycles: operands registered in the first) and divide (5, or 13 / 21 / 29 / 37 cycles) | `mdu_res` in `pr_ex_mem` |

## Hazard unit

| Hazard | Detection | Action |
|---|---|---|
| Data | An older instruction writes a register the instruction in ID reads | Forward at the end of ID from EX (1 ahead), MEM (2 ahead) or WB (3 ahead). The nearest producer wins; x0 is never forwarded |
| Late result | The nearest producer is not ready yet (table below) | Hold PC and pr_if_id, bubble into pr_id_ex, until it is |
| Multiply / divide hold | Multiply in its setup cycle, or divide in EX not finished (`ex_busy` from the mdu) | PC, pr_if_id and pr_id_ex hold; a bubble enters pr_ex_mem every held cycle (multiply: 1 cycle) |
| Control | `mem_taken`: a taken branch, JAL or JALR, decided in EX and registered in `pr_ex_mem` | Flush pr_if_id, pr_id_ex and pr_ex_mem: 3-cycle penalty. The redirect wins over a stall. The wrong-path instruction in EX gets no data request and no divide start |

Stall cycles when an instruction uses the result of an older one:

| Producer | Directly behind | One instruction in between |
|---|---|---|
| Add, subtract, logic, LUI, AUIPC | 0 | 0 |
| Shift, SLT, multiply, divide, LW | 1 | 0 |
| LB, LH, LBU, LHU | 2 | 1 |

The register numbers are compared one stage early, in IF, by `operand_match`, so `hazard_unit` only combines flags. During a stall the older instructions move on, and `operand_match` moves the flags along with them. An operand that is not a register never causes a stall.

| Port | Dir | Width | Description |
|---|---|---|---|
| `rs1_ex`, `rs1_mem`, `rs1_wb` | in | 1 | Operand a of ID is a register written by the instruction in EX / MEM / WB (same for `rs2_*` and operand b) |
| `rs1_use`, `rs2_use` | in | 1 | The operand is a register other than x0 |
| `ex_late` | in | 1 | The result of the instruction in EX cannot be used yet |
| `mem_late` | in | 1 | Byte or halfword load in MEM |
| `ex_busy` | in | 1 | A multiply in its setup cycle, or a divide in EX not finished |
| `mem_taken` | in | 1 | Redirect in MEM |
| `a_ex`, `a_mem`, `a_wb`, `a_rf` | out | 1 | Source of operand a, at most one is 1 (same for `b_*`) |
| `stall_pc`, `stall_if_id` | out | 1 | Late result or multiply / divide hold (not during a redirect) |
| `stall_id_ex` | out | 1 | Multiply / divide hold |
| `flush_if_id` | out | 1 | Redirect |
| `flush_id_ex` | out | 1 | Redirect, or late result (not during a hold) |
| `flush_ex_mem` | out | 1 | Redirect, or multiply / divide hold (one bubble per held cycle) |

## Forwarding (end of ID)

`operand_mux` (one for a, one for b) gives the value that EX will use in the next cycle:

| Source | Used when the nearest producer is |
|---|---|
| ALU sum or logic result | In EX (1 ahead) |
| Result in MEM, or the word read by LW | In MEM (2 ahead) |
| `pr_mem_wb` result | In WB (3 ahead) |
| Register file | Further ahead, or there is none |
| PC (a) or immediate (b) | The operand is not a register |
| None: 0 | x0, or LUI (a) |

**Why in ID:** before, this choice was the first thing in EX, in front of every adder, compare and address. Now EX starts with its calculation. In ID the choice ends the cycle, and the add result, which arrives last, passes only the final step.

![Before and after](diagrams/five-stage/forwarding_before_after.svg)

The link value (PC + 4) of JAL / JALR is never forwarded: when JAL / JALR reaches MEM, the instructions in IF, ID and EX are flushed, so the first instruction that reads `rd` is at least 4 behind.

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

The core has 200 port bits and the package 71 user pins, so for timing it was placed in a wrapper that drives every input from a register and captures every output in one. Results and conditions, also with the memory: [TIMING.md](TIMING.md).

## Design notes

- **Decode before EX:** `controller` gives the write-back controls, `uop_decoder` the micro-op (which unit, and its operation); `early_decode` gives the operand kinds and the immediate format one stage earlier. They travel with the instruction, so no decoder sits in EX ([control_unit.md](design/control_unit.md)).
- **Redirect from MEM:** the branch decision is registered in `pr_ex_mem` before it reaches the PC mux, so fetch starts from a register. Cost: one more flushed instruction (3-cycle penalty).
- **Fetch and stall:** the instruction memory reads `instruction_addr` on the edge that loads the PC (rising-edge fetch). During a stall the PC holds and `instruction_en` = 0, so the memory output keeps the word of the held PC.
- **Reset:** reset is the last select on the fetch address, so a reset that arrives while a redirect is in MEM still fetches `RESET_ADDR` (a 1-cycle reset is enough; `rv32_core_tb` tests it). Pipeline registers reset to bubbles; `reg_write` and the lsu strobes are also gated with `~rst`.
- **Read strobe:** `dmem_addr` changes every cycle; `dmem_read` marks real loads, so a device with read side effects can tell a real read from a passing address.
- **Held operands:** during a multiply or divide `pr_id_ex` holds the operands. The mdu reads them only in its setup cycle.
