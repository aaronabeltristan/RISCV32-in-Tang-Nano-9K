# Verification

**Folders:** `core/sim/`, `memory/sim/`, `bus/sim/`, `core/tests/official/`, `program/` | **Status:** all testbenches, core programs and the 40 official rv32ui tests pass with Icarus 12.0 and 14.0; the 8 official rv32um tests pass with 14.0. On the FPGA, programs 7, 8 and 11 pass at 60 MHz

## Unit testbenches

| Testbench | Module | Method | Result |
|---|---|---|---|
| `alu_tb.sv` | alu (through alu_ctrl) + shifter | Random and corner-case operands; for a shift the result of both shifter halves together is checked, for the rest the ALU result and `zero` | PASS |
| `imm_generator_tb.sv` | imm_generator | All five formats | PASS, 5,017 checks |
| `regfile_tb.sv` | regfile | Writes, reads, x0 | PASS |
| `store_unit_tb.sv` | store_unit | Every size, offset, many values | PASS, ~25,640 checks |
| `load_unit_tb.sv` | load_unit | Every load type and offset; the extension is added in the testbench as in WB | PASS, ~10,029 checks |
| `mdu_div_tb.sv` | mdu, divider | DIV / DIVU / REM / REMU, back to back: 15 dividends across the byte boundaries x 11 divisors x 4 operations, plus 4,000 random signed pairs; result and exact cycle count in EX (5, 13, 21, 29 or 37) against a reference model; dividends around +/- powers of two; rs1 / rs2 change during the hold | PASS, 13,160 checks |
| `mdu_mul_tb.sv` | mdu | MUL / MULH / MULHSU / MULHU back to back: every pair of 12 edge values x 4 operations, then 6,000 random multiplies and divides mixed; result against a 64-bit reference, exactly 2 cycles in EX (divides: 5 to 37), rs1 / rs2 changed after the setup cycle | PASS, 13,152 checks |
| `divider_equiv_tb.sv` | divider | Side by side with the previous divider (`divider_ref.sv`): `busy`, `done`, quotient, remainder compared every cycle; early cases, byte boundaries, random pairs, back to back, reset during a divide | PASS, 207,545 checks |
| `branch_tb.sv` | uop_decoder, alu, blu | `taken`, target select and SLT / SLTU for every branch, jump and other instruction against a reference | PASS, 1,984,752 checks |

Run: `.\tools\run_sim.ps1 <name>_tb`.

**Memory:** `main_memory_tb` compares both ports with a model: byte writes, reads, hold of the instruction word. PASS, 104,098 checks; two faults put in on purpose are found. Run: `.\tools\run_sim.ps1 main_memory_tb`.

**Core with the memory:** 30 random programs with code and data in one `main_memory` gave the same results as the Python model.

`core_memory_tb` runs `program11` with code, data and stack in one `main_memory`. The program has 17 checks: loads from the code region, the border at 0x1000, byte and halfword stores, every data word, a recursive function on the stack, and the code unchanged at the end. The testbench also checks every cycle that fetches, stores and loads stay in their region of the [memory map](design/memory.md#memory-map). PASS, 23,030 checks, 18,875 cycles; six faults put in on purpose are found. Run:

```powershell
.\tools\split_hex.ps1 program\program11.hex
.\tools\run_sim.ps1 core_memory_tb
```

The other programs still run with the two separate memory models of `core/sim/memory/`.

**Waiting for the data port:** `data_ready_tb` runs program 7 and program 8 on two cores side by side. The memory of the first always answers at once; the second waits 0, 1, 0 to 3 or 0 to 40 cycles, and is also reset in the middle of a wait. Every register write and every request must be the same, no request may come while one waits, and without waits the cycle count must be equal. PASS, 15,755 checks; 12 faults put in on purpose are found. Run: `.\tools\run_sim.ps1 data_ready_tb`. The same test passed with 60 random programs that are not in the repository.

**Interconnect:** `data_interconnect_tb` sends random loads and stores to the memory and to a device that waits 0 to 6 cycles. PASS, 59,882 checks; 5 faults put in on purpose are found. Run: `.\tools\run_sim.ps1 data_interconnect_tb`. Core, interconnect and memory together gave the same results for programs 7, 8, 11 and 60 random programs, with the data in the memory and with all data behind the device port.

**Extra check of the current core:** 60 random RV32IM programs gave the same results as an independent Python model of the instruction set. The model and the programs are not in the repository.

**Changed test:** the divide takes one more cycle now, so the two mdu testbenches expect one more. No other expected value changed.

## Core programs (`core/sim/rv32_core_tb.sv`)

| TEST | Program | Covers | Result |
|---|---|---|---|
| 1 | `program1.hex` (7 words) | ADD, ADDI, x0 stays 0 | PASS, 8 checks |
| 2 | `program2.hex` (32 words) | All R/I-type ALU ops, all load/store sizes, ADDI vs SUB | PASS, 30 checks |
| 3 | `program3.hex` (45 words) | Loop, 6 branches taken and 6 not taken, JAL/JALR, LUI, AUIPC, odd JALR target | PASS, 17 checks |
| 6 | `program6.hex` | Wrong-path instructions after a taken branch must not write (written for the first pipeline register) | PASS |
| 7 | `program7.hex` (source `program7.S`) | Self-checking core test, 109 checks (see below) | PASS |
| 8 | `program8.hex` (689 words, source `program8.S`) | Self-checking M-extension test, 129 checks (see below) | PASS |
| 10 | `program10.hex` (7,972 words, source `program10.S`) | Instruction memory above 4 KB: straight-line fetch across 0x1000, AUIPC above 4 KB, JAL down below 4 KB and back, JAL to code past 8 KB, 16 KB and at 0x7C88, JALR to a computed address, a loop above 4 KB. Needs `IMEM_WORDS` = 8192 | PASS at 8192 words (6 checks) |

**Memory size in the testbenches:** `rv32_core_tb` and `rv32_official_tb` each have an `IMEM_WORDS` localparam (default 1024) that sizes the instruction memory and its index (`PC[IMEM_AW+1:2]`). TEST 10 needs `IMEM_WORDS` = 8192 in `rv32_core_tb` and reports an error with a smaller memory; assemble it with `.\tools\rv32_assembler.ps1 program\program10.S -ImemWords 8192`.

The traces print, every cycle, the IF PC, the instruction in EX, `mem_taken`, byte enables and stall, the instruction in MEM, and the register write in WB (`rd`, result). The end-of-program PC check accepts 0xB0..0xBC, because the fetch keeps cycling through the end loop and its three flushed followers.

Two checks run in every core test:
- **Redirect invariant:** while `mem_taken` = 1 there is no data request (store or load strobe) and no stall.
- **1-cycle reset during a redirect** (`RST_PULSE = 1`): after the program has started, the testbench waits until a redirect is in MEM, applies reset for one clock edge, and checks that the PC is `RESET_ADDR` and the fetched instruction is word 0. The program then runs again from the start.

### program7: self-checking core test

Each check puts its number in x31, computes a value and branches to `fail` on a wrong result. Pass: x30 = 1, x31 = 109, x28 = 0 (no wrong-path instruction ran), 0x600DC0DE at 0x3FC. Fail: x29 = number of the failing check. The testbench runs it for 1,000 cycles.

| Checks | Covers |
|---|---|
| 1-3 | Branch sanity (everything else relies on beq / bne) |
| 4-27 | Every R-type and I-type ALU operation at edge values (overflow, shift by 0/31/33, signed vs unsigned) |
| 28-30 | LUI, AUIPC, x0 stays 0 |
| 31-38 | Forwarding: 1 ahead, 2 ahead, from the register file, nearer over further, both operands, into a branch |
| 39-45 | JAL / JALR link and target (offset, odd target, rd = rs1), wrong-path branches flushed, backward loop |
| 46-55 | All six branches, taken and not taken, signed / unsigned boundaries |
| 56-61 | Every load and store size and lane, sign and zero extension |
| 62-75 | Load-use on rs1, rs2, both, store data, store address, load address, branch, JALR; load data from MEM; load into x0; EX over a load in MEM |
| 76-78 | Link value read by the very next instruction at a JAL / JALR target |
| 79-83 | Immediate bits that look like a register just written (addi, lui, auipc, lw): no false forwarding |
| 84-92 | Shifts (finished in MEM): SLL by register 0; SLLI / SRLI / SRAI by 31; SRAI / SRLI of a negative value by 4; SRA by register 0; register amounts 32 and -1 (only bits [4:0] count) |
| 93-104 | Shift result read by the next instruction as rs1, rs2, both, store data, store address, load address, branch operand, JALR base; 2 and 3 ahead; shift into shift back to back; shift into x0 |
| 105-107 | Three wrong-path shifts behind a taken branch (must not write); shift -> load address -> use of the load (two stalls); load -> shift of the loaded value |
| 108-109 | Wrong-path counter, x0 |

**Does it catch bugs?** Tested on an earlier version of the core. Injected one at a time into a cycle-accurate copy of the RTL, each of these faults made program7 fail: no load-use stall, no bubble, PC not held, MEM forwarding winning over EX, no EX or no MEM forwarding, missing flushes, forwarding x0, JALR keeping bit 0, SLT / SLTU swapped, SRA as SRL, SUB as ADD, XOR as OR, forwarding not masked by `a_src` or `alu_src`, the link value taken from the ALU instead of PC + 4. Checks 76-83 also catch their target faults on their own. Lesson from writing them: an expected value built with `li` can carry the same bug as the instruction under test (same bit pattern), so those expected values are built from `addi` + shift.

### program8: M-extension test

Same conventions as program7: x31 = check number, x30 = 1 and 0x600DC0DE at 0x3FC on pass, x29 = number of the failing check. Assembled with `.\tools\rv32_assembler.ps1 program\program8.S` (`-march=rv32im`). Expected values were computed from the RISC-V definitions (64-bit products; quotients rounded toward zero, remainder with the sign of rs1).

| Checks | Covers |
|---|---|
| 1-36 | MUL, MULH, MULHSU, MULHU on 9 operand pairs (signed and unsigned edges: 0x80000000, 0xFFFFFFFF, 0x7FFFFFFF, mixed signs, 0) |
| 37-92 | DIV, DIVU, REM, REMU on 14 operand pairs: mixed signs, x / 0, -2^31 / -1, -2^31 / 1, dividend smaller than divisor, 0 / x, the longest divide |
| 93-107 | Multiply hazards: result used by the next instruction as rs1, rs2, both, branch, store data, store address; MUL into MUL; MEM forwarding and register file; operands forwarded into the multiply; load-use into a MUL; rd = x0; rd = rs1; wrong-path MULs; MUL then MULH |
| 108-128 | Divide hazards and hold: result used next as rs1, rs2, branch, store data; operands from EX and MEM; load-use into a DIV; MUL -> DIV and DIV -> MUL; DIV -> DIV; DIV then REM; rd = x0; rd = rs1; early cases (x / 0, \|rs1\| < \|rs2\|) and the longest divide used right away; a value written by the instruction ahead of the DIV (in MEM during the hold) and a load ahead of it, read after it; JAL right after a DIV; wrong-path DIVs; a DIV in a loop |
| 129 | x0 |

## Official tests (`core/tests/official/`)

riscv-tests rv32ui and rv32um (riscv-software-src/riscv-tests, commit 61d7d48), compiled with code at 0x0000 and data at 0x10000.

| Result | Tests |
|---|---|
| **40 / 40 PASS** (rv32ui) | add addi and andi auipc beq bge bgeu blt bltu bne fence jal jalr lb lbu lh lhu lui lw or ori sb sh simple sll slli slt slti sltiu sltu sra srai srl srli st_ld sub sw xor xori |
| **8 / 8 PASS** (rv32um) | mul mulh mulhsu mulhu div divu rem remu |
| Excluded | fence_i (needs self-modifying code), ld_st (1,036 words, too big), ma_data (misaligned access) |

Each test stops when its first ECALL reaches MEM and then reads x3 (gp): 1 means pass, 2n + 1 means case n failed. At that point the instruction right ahead of the ECALL is still in WB; the tests write gp at least three instructions before the ECALL, so the value read is final. The testbench prints, per test, the cycles, the retired instructions and the lost cycles: `PASS add  (n cycles, m instr, r redirect, l load-use, h hold)`. Retired = one per instruction that leaves EX for MEM; bubbles, a multiply / divide still running, wrong-path instructions, the two reset NOPs and anything after the ECALL are not counted; the ECALL is. Redirect counts `mem_taken` (3 cycles each), load-use counts late-result bubbles (1 cycle each), hold counts multiply / divide hold cycles. `run_official.ps1` adds them up over all 48 tests; the table separates the two groups.

| Core | Cycles | Instructions | CPI | Redirects (x 3) | Load-use | Hold | Other |
|---|---|---|---|---|---|---|---|
| **Current** (`e9bd5a9` and later) | **16,084** | 13,885 | **1.158** | 645 (1,935) | 186 | 0 | 78 |
| Current, the 8 rv32um tests | 3,496 | 2,509 | 1.393 | 92 (276) | 17 | 678 | 16 |
| v2.3 (`f06f74e`, shifts in MEM), and the same with E11 | 15,970 | 13,885 | 1.150 | 645 (1,935) | 70 | 0 | 80 |
| 5 stages before v2.3 (shifts in EX) | 15,915 | 13,885 | 1.146 | 645 (1,935) | 15 | 0 | 80 |
| v2.2 (4-stage) | 15,270 | 13,885 | 1.10 | - | - | - | - |

Every row but the second counts the 40 rv32ui tests. In every rv32ui test, cycles = instructions + 3 x redirects + load-use + 2 (pipeline fill and end), with no other cycles. One exception in the current core: `auipc` is 2 cycles below that sum. The current core has more late-result stalls because SLT results and byte / halfword loads arrive later than in E11. The rv32ui tests contain no multiply or divide. In the rv32um tests the sum also has the hold cycles.

**Do the rv32um tests notice a broken unit?** Two faults were put into a copy of the divider. Without the sign step of the quotient, `div` and `rem` fail. With 31 instead of 32 steps, `div`, `divu` and `remu` fail.

Run: `.\core\tests\official\run_official.ps1`. Details: `core/tests/official/README.md`.

**Fetch check:** `rv32_core_tb` and the official testbench compare the instruction with the memory word at `pc_current` every cycle. A mismatch (fetch wired to the wrong PC, missing reset mux) stops the run at the first wrong cycle.

## On the FPGA

2026-12-24, Tang Nano 9K, 60 MHz. Two versions ran, each as a test design that is not part of this repository.

**Current version:** `rv32_core`, `data_interconnect`, the 8 KB `main_memory` and one device at 0x1000_0000: a register that drives the six LEDs and can be read back.

| Program | Expected | Seen |
|---|---|---|
| Device test, 10 checks, then a moving light | Moving light | Moving light: PASS |
| The same with one expected value made wrong on purpose | LEDs stay on the number of the failing check, 8 | 8: PASS |
| `program7`, 109 checks | All LEDs on | All on: PASS |
| `program8`, 129 checks | All LEDs on | All on: PASS |
| `program11`, 17 checks | All LEDs on | All on: PASS |

The device test covers: stores and loads of the register, byte stores, a load used by the next instruction, two stores in a row, a divide and a multiply right behind a device load, an address with a negative offset, and that neither the code nor the data memory changes when the device is written.

The bitstreams came from the 1 / 1 place & route run: +2.767 ns worst setup slack at 2.000 ns uncertainty, 0 violations. The other two runs gave +2.402 and +2.555 ns.

**Version before the interconnect** (RTL of commit `3ddf0c1`): programs 7, 8 and 11 passed too, and a program with a wrong check was reported as failed. +2.537 ns in the 1 / 1 run used, +1.655 and +1.472 ns in the others.

Programs 7 and 8 ran as copies with their data at 0x1000 instead of 0x200; all copies show the result on the LEDs. In each version the logic was the same for all programs, only the memory contents changed.

**What it shows:** every instruction the core executes, 45 in total (37 of RV32I and all 8 of RV32M), works on the chip, with code, data and stack in one memory and a device behind the interconnect. The checks also cover forwarding, stalls and wrong-path instructions. **What it does not show:** a device that waits longer than the one cycle every device access takes (tested in simulation only), FENCE, ECALL and EBREAK (no operation in this core), the official tests, which ran in simulation only, and other boards or temperatures.

## Not verified yet

| Area | Reason |
|---|---|
| ECALL / EBREAK traps | Not implemented |
| Official tests on the FPGA | Run in simulation only |
| A device that needs more than one wait cycle, on the FPGA | None connected yet; tested in simulation |
| Misaligned accesses | Not supported |

## Older versions

Each commit was exported to an empty folder on 2026-12-23 and its own core testbench (every TEST number listed) and official tests were run unchanged on Icarus 12.0 and 14.0; all passed on both.

| Version | Commit | Core programs | Official tests |
|---|---|---|---|
| Single-cycle RV32I | `e71a057` | TEST 1, 2, 3 | 40 / 40 |
| 4 stages, RV32I | `051215e` | TEST 1, 2, 3, 6, 7 | 40 / 40 |
| 4 stages, RV32IM | `8b4d353` | TEST 1, 2, 3, 6, 7, 8 | 40 / 40 |
| 5 stages, first | `1834cc1` | TEST 1, 2, 3, 6, 7, 8 | 40 / 40 |
| 5 stages, 60 MHz | `f06f74e` | TEST 1, 2, 3, 6, 7, 8 | 40 / 40 |
| Before the timing work | `bb334a7` | TEST 1, 2, 3, 6, 7, 8, 10 | 40 / 40 |
| E11 | `bc7aa3a` | TEST 1, 2, 3, 6, 7, 8, 10 | 40 / 40 |

On the FPGA, in a test design: the 4-stage RV32IM core passed the 129 multiply / divide checks at 50.14 MHz, and the 5-stage core of stage 4 at 60 MHz. A 5-stage build with a 1-cycle multiply **failed** them at 60 MHz although its timing report was clean, so a clean report is not the last check.
