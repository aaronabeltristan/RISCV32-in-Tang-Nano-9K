# Pipeline of the current core

**Folders:** `core/rtl/`, `core/rtl/hazard/` | **Modules:** `rv32_core`, `hazard_unit` | **Status:** Done: 5-stage RV32IM pipeline (IF, ID, EX, MEM, WB). Simulations pass; with the 8 KB memory and the interconnect it meets 60 MHz with 2.000 ns setup uncertainty in all three place & route runs, with +2.4 ns left with a device that answers at once and +1.5 ns with one that can wait ([TIMING.md](TIMING.md))

![rv32_core overview](diagrams/five-stage/rv32_core_block_diagram.svg)

The processor itself: control, datapath and hazard unit, but no memories. The instruction port connects to the instruction memory; the data port sends a request in EX and gets the answer in MEM, one cycle later or, with `dmem_ready` = 0, after a wait. [memory.md](design/memory.md) and [bus.md](design/bus.md) describe the memory and the interconnect that fit. Every signal between the stages is shown in the detailed diagram; the operand path alone is in the [datapath diagram](diagrams/five-stage/datapath_diagram.svg).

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
| `dmem_ready` | in | 1 | 1 = the load or store requested before is finished, 0 = wait. Looked at from the cycle after the request |
| `dmem_rdata` | in | 32 | Read word, valid when `dmem_ready` = 1 (used in MEM) |
| `dmem_rdata_fast` | in | 32 | The same word straight from the memory that never waits; used only for an access that did not wait |

Parameter `RESET_ADDR` (default 0): address of the first instruction.

### Data port: request and answer

| Cycle | Core | Memory or device |
|---|---|---|
| Request | EX: `dmem_read` = 1 or `dmem_byte_en` != 0, with address and data, for one cycle | Takes the request at the end of the cycle |
| Wait (0 or more) | MEM: every stage holds, no new request | `dmem_ready` = 0 |
| Finish | MEM: takes `dmem_rdata`; the next request can leave EX in this cycle | `dmem_ready` = 1 |

With one memory that always answers in the next cycle, tie `dmem_ready` to 1 and connect its word to both `dmem_rdata` and `dmem_rdata_fast`.

**Why two read inputs:** the word of a block RAM arrives late, and forwarding it to ID is one of the longest paths of the core. Even the select between memory and device in front of it was too much. So the memory word goes there directly, and a load that waited is forwarded one stage later, from WB.

## Stages

| Stage | Instances | Work |
|---|---|---|
| IF | `u_pc`, `u_if_pc_plus4`, `u_pc_mux`, `u_early_decode` | PC register (holds on a stall), PC + 4, PC mux (PC + 4, or the redirect target from `pr_ex_mem`), then the reset select (`RESET_ADDR` during reset). Its output is the fetch address and the next PC. `early_decode`: operand kinds, immediate format, "late result" flag |
| pr_if_id | `u_pr_if_id` | Instruction, PC, the controls from `early_decode`, register file addresses |
| IF -> ID | `u_operand_comparator` | Compares the register numbers in IF and keeps the match flags for ID |
| ID | `u_control`, `u_imm_gen`, `u_regfile`, `u_id_a_mux`, `u_id_b_mux` | Decode (controls + micro-op); immediate; register read; final operands a (0 / rs1 / PC) and b (rs2 / imm), forwarding included |
| pr_id_ex | `u_pr_id_ex` | Instruction, PC, imm, final operands a / b, micro-op (`unit`, `alu_op`, `blu_op`, `lsu_op`, `mdu_op`), `reg_write`, `result_src` |
| EX | `u_alu`, `u_blu`, `u_lsu`, `u_mdu`, `u_shifter_ex` | The four execution units side by side (see below) and the first half of a shift. The data request leaves here |
| pr_ex_mem | `u_pr_ex_mem` | Instruction, ALU result, link (PC + 4; bit 0 holds the SLT result), MDU result, half-done shift, load size / sign and byte offset, redirect (`taken`, `target`), `reg_write`. The ALU, link, MDU and shift fields are 0 when their instruction is not in MEM |
| MEM | `u_lsu` (MEM half), `u_shifter_mem` | Load lane select and extension bit; second half of a shift; the other results are joined by an OR, because the unused ones are 0; a redirect drives the PC mux |
| pr_mem_wb | `u_pr_mem_wb` | Loaded data and its extension bits, result of everything else (each 0 when not used), `rd`, `reg_write` |
| WB | `u_regfile` write port | Loaded data or the other result, joined by an OR, and the extension bits; register file write; the same value goes to the operand muxes in ID |
| all | `u_hazard_unit` | Operand sources, late-result stall, multiply / divide hold, memory wait, flushes |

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
| Memory wait | A load or store in MEM and `dmem_ready` = 0 (`mem_wait`) | Every stage holds, nothing is flushed. The instruction in EX makes no request and starts no multiply or divide |
| Control | `mem_taken`: a taken branch, JAL or JALR, decided in EX and registered in `pr_ex_mem` | Flush pr_if_id, pr_id_ex and pr_ex_mem: 3-cycle penalty. The redirect wins over a stall. The wrong-path instruction in EX gets no data request and no divide start |

Stall cycles when an instruction uses the result of an older one:

| Producer | Directly behind | One instruction in between |
|---|---|---|
| Add, subtract, logic, LUI, AUIPC | 0 | 0 |
| Shift, SLT, multiply, divide, LW | 1 | 0 |
| LB, LH, LBU, LHU | 2 | 1 |
| LW that had to wait | 2, after the wait | 1, after the wait |

`hazard_unit` compares no register numbers. It gets finished flags from [`operand_comparator`](#register-number-compare-operand_comparator). An operand that is not a register causes no stall, with one exception: JAL, FENCE and SYSTEM count as reading rs1. If their bits 19:15 happen to match a late producer, they wait without need. The result is not affected.

| Port | Dir | Width | Description |
|---|---|---|---|
| `match_rs1_ex`, `match_rs1_mem`, `match_rs1_wb` | in | 1 | Operand a of ID is a register written by the instruction in EX / MEM / WB (same for `rs2_*` and operand b) |
| `reads_rs1`, `reads_rs2` | in | 1 | The operand is a register other than x0 |
| `ex_late` | in | 1 | The result of the instruction in EX cannot be used yet |
| `mem_late` | in | 1 | Byte or halfword load in MEM, or LW that waited |
| `ex_busy` | in | 1 | A multiply in its setup cycle, or a divide in EX not finished |
| `mem_wait` | in | 1 | The load or store in MEM is not finished |
| `mem_taken` | in | 1 | Redirect in MEM |
| `sel_a_ex`, `sel_a_mem`, `sel_a_wb`, `sel_a_rf` | out | 1 | Source of operand a, at most one is 1 (same for `b_*`) |
| `stall_pc`, `stall_if_id` | out | 1 | Late result, multiply / divide hold or memory wait (not during a redirect) |
| `stall_id_ex` | out | 1 | Multiply / divide hold or memory wait |
| `stall_ex_mem`, `stall_mem_wb` | out | 1 | Memory wait |
| `flush_if_id` | out | 1 | Redirect |
| `flush_id_ex` | out | 1 | Redirect, or late result (not during a hold or a wait) |
| `flush_ex_mem` | out | 1 | Redirect, or multiply / divide hold (one bubble per held cycle, not during a wait) |

## Register number compare (`operand_comparator`)

![operand_comparator and hazard_unit](diagrams/five-stage/operand_comparator_diagram.svg)

**What it does:** it finds out whether an older instruction, still in the pipeline, writes a register that the new instruction reads. It compares register numbers, not the values in them.

**Where:** the numbers are compared once, in IF. The result is 8 flags of 1 bit, stored at the end of IF. **ID has no register number compare**: `hazard_unit` only combines the flags.

| Flag (a / b) | 1 = the register that ID reads |
|---|---|
| `match_rs1_ex` / `match_rs2_ex` | is written by the instruction in EX |
| `match_rs1_mem` / `match_rs2_mem` | is written by the instruction in MEM |
| `match_rs1_wb` / `match_rs2_wb` | is written by the instruction in WB |
| `reads_rs1` / `reads_rs2` | is a register other than x0 |

**Why early:** ID ends with choosing the operand, and that path is one of the longest. With the compare in front of it, it would be longer still. The results would be the same, so this is only for the clock speed. It was changed together with other steps, so its own share of the timing gain is not known.

**Why the compare looks one stage too young:** `match_rs1_ex` is compared with the instruction in ID, because one cycle later that instruction is in EX.

**What the flags do in each cycle:**

| Case | Flags |
|---|---|
| Normal | Load the new compares |
| The instruction in ID waits (stall) | Move along with the older instructions: EX, MEM, WB. While a multiply or divide stays in EX, its flag stays too |
| Memory wait | Hold, because nothing moves |
| Reset | 0 |

Only holding them during a stall would be wrong: the older instruction moves on, and the flag would point to the stage it has left.

**Example:** `lw x5, 0(x1)` followed by `add x6, x5, x3`, with a memory that does not wait:

| Cycle | `lw` | `add` | What happens |
|---|---|---|---|
| 1 | ID | IF | The compare finds x5 |
| 2 | EX | ID | `match_rs1_ex` = 1. The word is not loaded yet, so `hazard_unit` stalls `add` |
| 3 | MEM | ID | The flag has moved: `match_rs1_mem` = 1. `operand_mux` takes the loaded word |
| 4 | WB | EX | `add` calculates with the new x5 |

| | `operand_comparator` | `hazard_unit` |
|---|---|---|
| Question | Who writes the registers I read? | Which value do I take, or do I wait? |
| Stage | IF, flags ready in ID | ID |
| Built from | Compares and 8 registers | Logic only |

**Price:** 8 registers, and the rule for moving the flags during a stall. A flush does not clear the flags; this costs nothing, because it puts bubbles into EX and MEM at the same time, and a bubble is never a late producer.

## Forwarding (end of ID)

`operand_mux` (one for a, one for b) gives the value that EX will use in the next cycle:

| Source | Used when the nearest producer is |
|---|---|
| ALU sum or logic result | In EX (1 ahead) |
| Result in MEM, or the word of an LW that did not wait (`dmem_rdata_fast`) | In MEM (2 ahead) |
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
- **Read strobe:** `dmem_addr` changes every cycle; `dmem_read` marks real loads, so a device with read side effects can tell a real read from a passing address. Each request is there for exactly one cycle, also around a wait.
- **Held operands:** during a multiply or divide `pr_id_ex` holds the operands. The mdu reads them only in its setup cycle.
