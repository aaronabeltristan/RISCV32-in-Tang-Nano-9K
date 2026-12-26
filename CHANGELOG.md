# Changelog

What each step gave and why: [docs/DEVELOPMENT_HISTORY.md](docs/DEVELOPMENT_HISTORY.md).

## 2026-12-26: where the cycles go

- New `core/tests/performance`: 11 C programs and a testbench that gives every lost cycle a cause. Result: taken jumps are the largest loss in 7 of them, then results that arrive late. See [docs/PERFORMANCE.md](docs/PERFORMANCE.md). No change in the logic.

## 2026-12-26: official multiply and divide tests

- The 8 official `rv32um` tests are added to `core/tests/official`: 48 / 48 pass in simulation. No change in the logic.

## 2026-12-26: single-cycle simulator

- New [single-cycle RISC-V 32 simulator](https://aaronabeltristan.github.io/RISCV32-in-Tang-Nano-9K/single-cycle/) (`docs/single-cycle`), with a link at the top of the guide. It shows the first version of the processor: only the core and its two memories. The current core is not simulated there.

## 2026-12-25: guide to the whole repository

- New [guide](https://aaronabeltristan.github.io/RISCV32-in-Tang-Nano-9K/GUIDE.html) (`docs/GUIDE.html`): all 35 modules, their connections, cycle tables from simulation, control signals, encodings, tests, and what to check after a change. Published with GitHub Pages from `docs/`.
- The diagrams of the current core use full names (Arithmetic Logic Unit), with the module name in small print.
- Comments and documents corrected; no change in the logic:
  - JAL, FENCE and SYSTEM count as reading rs1, so they can wait without need.
  - The match flags of a bubble never cost a stall.
  - A flush clears 21 flip-flops in `pr_id_ex`, not 23.
  - `imm_src` comes from `early_decode`, and the ALU operation code goes to `alu_ctrl`.
  - Reset loads `RESET_ADDR` into the PC, not always 0.
  - A result field in `pr_ex_mem` can have any value for a bubble.
  - A memory wait holds the pipeline registers too.

## 2026-12-25: `operand_match` is now `operand_comparator`

- Renamed: file, module and instance. No change in the logic, same cycle counts.
- New section and diagram in [docs/PIPELINE.md](docs/PIPELINE.md#register-number-compare-operand_comparator): why the register numbers are compared in IF, and what ID does with the flags.

## 2026-12-25: clearer signal names and diagrams

Names that looked alike but meant different things. No change in the logic, same cycle counts.

| Old | New | Meaning |
|---|---|---|
| `rs1_ex`, `rs1_mem`, `rs1_wb` (and `rs2_*`) | `match_rs1_ex`, ... | An older instruction writes the register that ID reads |
| `rs1_use`, `rs2_use` | `reads_rs1`, `reads_rs2` | ID reads this register |
| `a_ex`, `a_mem`, `a_wb`, `a_rf` (and `b_*`) | `sel_a_ex`, ... | Where the operand is taken from |
| `a_sel` (controller) | `a_src` | Kind of operand a, like `alu_src` for b |
| `dvd_q`, `dvr_q`, `dvd_norm` (divider) | `dividend_q`, `divisor_q`, `dividend_norm` | |
| `mag_q` (mdu) | `mag_done_q` | Flag; `mag1_q` and `mag2_q` are the values |

- The operands themselves keep their names: `id_a`, `id_b`, `ex_a`, `ex_b`.
- Diagrams use the new names and full words. The core overview now shows the match flags going through `hazard_unit`; before, the arrow went straight to `operand_mux`.

## 2026-12-24: folder for the interconnect

- `data_interconnect` and its testbench moved from `memory/` to `bus/`, its description to [docs/design/bus.md](docs/design/bus.md). No change in the logic. `run_sim.ps1` also finds testbenches in `bus/sim`.

## 2026-12-24: the data port can wait

- New core input `dmem_ready`: while a load or store is not finished, every stage holds. New input `dmem_rdata_fast`: the word of a memory that never waits, for forwarding. With one memory: tie the first to 1 and connect the second like `dmem_rdata`.
- New `data_interconnect`: addresses with bit 28 = 1 go to a device port, all others to the memory. A store to a device no longer writes the memory.
- Programs that use only the memory take the same cycles as before.
- Worst setup slack with interconnect, memory and a small device: +2.402 / +2.555 / +2.767 ns; in a harness whose device can wait: +1.573 / +1.683 / +1.917 ns.
- Runs on the FPGA: a device test and programs 7, 8 and 11. Details: [docs/VERIFICATION.md](docs/VERIFICATION.md#on-the-fpga).
- New `data_ready_tb` and `data_interconnect_tb`.

## 2026-12-24: first run on the FPGA

- The current core with the 8 KB `main_memory` runs `program11` on the Tang Nano 9K at 60 MHz; a program with a wrong check is reported as failed.
- Programs 7 and 8 (109 and 129 checks) pass there too, with their data moved to 0x1000: all 45 instructions the core executes have run on the chip.
- Details: [docs/VERIFICATION.md](docs/VERIFICATION.md#on-the-fpga).

## 2026-12-24: memory map

- Code at 0x0000-0x0FFF, data from 0x1000 up, stack from 0x2000 down. A rule for programs; no RTL change.
- New `tools/split_hex.ps1`: writes the four byte files that `main_memory` loads.
- New `program11` and `core_memory_tb`: the core runs with code, data and stack in one `main_memory`.

## 2026-12-24: documents for the memory

- New page [docs/design/memory.md](docs/design/memory.md) with a diagram.
- Load / store and control diagrams, pipeline and module lists corrected: the sign extension is in WB.

## 2026-12-24: shared memory

- New `memory/`: `dpbram` (dual-port block RAM) and `main_memory` (8 KB for code and data, one byte per block RAM), with a testbench.
- `pr_mem_wb` keeps loaded data apart from the other results, and the sign extension is added in WB. Same cycle counts.
- Worst setup slack at 60 MHz, 2.000 ns uncertainty: core alone +2.847 / +3.185 / +3.390 ns, core + memory +2.295 / +2.298 / +2.573 ns. Placement rules in [docs/TIMING.md](docs/TIMING.md#repeat-the-measurement).
- `run_sim.ps1` also finds testbenches in `memory/sim`.

## 2026-12-24: one job per file

- `pr_if_id` split: `early_decode` (operand kinds, immediate format, late flag) and `operand_match` (register number matches) are modules of their own; `pr_if_id` only holds registers. The circuit is the same: proven equivalent to the old module, same cycle counts.
- Core alone, same rules: worst setup slack +2.297 / +2.712 / +3.492 ns in three runs.
- `PIPELINE.md`: the every-signal diagram shows the two new modules and all inputs of the compares.

## 2026-12-23 (later): forwarding at the end of ID

- The operands are final before EX: forwarding moved from the start of EX to the end of ID (`operand_mux`).
- Core alone at 60 MHz with 2.000 ns uncertainty: worst setup slack +2.615 / +2.907 / +3.307 ns in three runs (before: -0.430 / +0.275 / +2.109). It needs the placement rules in [docs/TIMING.md](docs/TIMING.md#repeat-the-measurement).
- Cost: 1 stall when the next instruction uses an SLT, multiply or divide result; 1 more for byte and halfword loads; 1 more cycle per divide. Official tests: 15,970 -> 16,084 cycles, CPI 1.150 -> 1.158.
- One adder / subtractor for sums and compares; shifts start in EX and finish in MEM.
- `mux3` and `mux4` removed. `mdu_div_tb` and `mdu_mul_tb` expect the new divide time; `mdu_div_tb` also tests dividends around powers of two.

## 2026-12-23: timing margin

- Core alone at 60 MHz with 0.794 ns uncertainty: worst setup slack +1.469 / +2.211 / +2.890 ns in three runs (before: +0.194 / +0.056 / +0.913). No instruction takes a different number of cycles.
- `divider`: every start loads the data registers the same way; the early-case tests decide only state and `done`.
- `alu`: new output `lt`, shared by SLT / SLTU and the branches. `blu_op` is 4 bits.
- `mdu`: negates written as `(x ^ m) - m`.
- `pr_if_id`: second copy of the rs1 / rs2 numbers for the hazard compares.
- New testbenches `divider_equiv_tb` and `branch_tb`.

## 2026-12-22: 60 MHz

- Multiply in 2 cycles with registered operands. Divide: negate in its own cycle, radix-2 divider; 4, 12, 20, 28 or 36 cycles in EX.
- Shifts run in MEM; a shift result used by the next instruction costs 1 stall.
- Forwarding in EX from registers only, separate execution units, micro-op decoder, redirect from MEM (3 cycles).
- New `mdu_mul_tb`, `mdu_div_tb` and `program10` (code above 4 KB); `program7` has 109 checks.

## 2026-12-21: fifth stage, M extension

- WB stage with a bypass to ID.
- MUL, MULH, MULHSU, MULHU in one DSP block; DIV, DIVU, REM, REMU in a restoring divider that skips leading zeros. `program8`: 129 checks.
- Modules renamed from `rv32i_...` to `rv32_...`.

## 2026-12-19: 4-stage pipeline

- IF, ID, EX, MEM with forwarding, a load-use stall and a 2-cycle branch penalty. Register file kept in distributed RAM.

## 2026-12-16: single-cycle core

- RV32I, 40 / 40 official tests. ECALL and EBREAK do nothing, FENCE is a no-operation.
