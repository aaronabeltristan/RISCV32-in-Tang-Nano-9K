# RISC-V 32 core for the Tang Nano 9K

A 32-bit RISC-V processor core in SystemVerilog, written to learn CPU design by growing one core from a single cycle to a 5-stage pipeline and closing its timing on a small FPGA, the Sipeed Tang Nano 9K (Gowin GW1NR-LV9QN88PC6/I5).

![core](docs/diagrams/five-stage/rv32_core_block_diagram.svg)

| Item | Current core |
|---|---|
| Instructions | RV32I (ECALL and EBREAK do not trap, FENCE is a no-operation) and all 8 of RV32M |
| Pipeline | IF, ID, EX, MEM, WB; in order, one instruction per cycle at best |
| CPI | 1.158 on the 40 official rv32ui tests; 1.20 to 1.62 on ten C programs, 5.46 on one that divides all the time ([performance](docs/PERFORMANCE.md)) |
| Interface | One instruction port, one data port; an answer takes one cycle, or longer when `dmem_ready` = 0 |
| Timing, with interconnect and 8 KB of block RAM | 60 MHz with at least +2.4 ns of slack in all three place & route runs, at 2.000 ns uncertainty |
| On the FPGA | All 45 instructions it executes tested at 60 MHz, with the interconnect, the 8 KB block RAM and a device |
| Size, with interconnect, memory and a small test device | 2,141 logic, 805 registers, 1 DSP multiplier, 4 block RAMs |

## How it works

| Part | Behaviour |
|---|---|
| Forwarding | At the end of ID, so EX always starts with its final operands from registers |
| Add, subtract or logic result used by the next instruction | No stall |
| Shift, SLT, multiply, divide or LW result used by the next instruction | 1 stall |
| Byte or halfword load | 2 stalls, or 1 with one instruction in between |
| Taken branch, JAL, JALR | Decided in EX, redirect from MEM: 3 cycles |
| Multiply | DSP block, 2 cycles in EX |
| Divide | Radix-2, skips leading zero bytes: 5, 13, 21, 29 or 37 cycles in EX |

**Guide with figures, module by module: [open it in the browser](https://aaronabeltristan.github.io/RISCV32-in-Tang-Nano-9K/GUIDE.html).**

Details: [pipeline and hazards](docs/PIPELINE.md), [multiply and divide](docs/design/mdu.md), [all documents](docs/README.md).

## Development

| Stage | Design | Fmax or slack | CPI | Commit |
|---|---|---|---|---|
| 1 | Single-cycle RV32I | 17.40 MHz | 1 | `e71a057` |
| 2 | 4 stages; the M extension was added here | 52.89 MHz | 1.10 | `8b4d353` |
| 3 | 5 stages, first version | 51.52 MHz | - | `1834cc1` |
| 4 | 5 stages, RV32IM at 60 MHz | +0.924 ns at 60 MHz | 1.150 | `f06f74e` |
| 5 | Standalone core, timing work E1 to E13, E11 kept | +1.469 ns at 60 MHz | 1.150 | `bc7aa3a` |
| 6 | Forwarding moved to the end of ID | +2.615 ns at 60 MHz, stricter uncertainty | 1.158 | `e9bd5a9` |
| 7 | **Current:** shared memory `main_memory`, loaded data in its own register | +2.847 ns alone, +2.295 ns with the memory | 1.158 | `2f995f6` |

Stages 1 to 4 were measured in a test design with memory around the core, stages 5 to 7 are the core alone: do not compare the two groups directly. Slack is the weakest of three runs, with 0.794 ns uncertainty up to stage 5 and 2.000 ns from stage 6 on. With 2.000 ns, stage 5 has -0.430 ns. More: [architecture](docs/ARCHITECTURE.md), [history](docs/DEVELOPMENT_HISTORY.md).

## Simulate

From the repository root, with Icarus Verilog 12 or 14 on the PATH:

```powershell
.\tools\run_sim.ps1 alu_tb                  # one testbench from core/sim or memory/sim
.\tools\run_sim.ps1 rv32_core_tb            # a program on the core
.\core\tests\official\run_official.ps1     # 48 official RISC-V tests
.\core\tests\performance\run_performance.ps1  # 11 C programs, where the cycles go
.\tools\check_core.ps1                      # core/rtl compiles on its own
```

What is tested: [verification](docs/VERIFICATION.md).

## Synthesis and timing

| Place / route option | 0 / 0 | 1 / 0 | 1 / 1 |
|---|---|---|---|
| **Core + `data_interconnect` + 8 KB `main_memory` + test device**, worst setup slack at 60 MHz, 2.000 ns uncertainty | **+2.402 ns** | **+2.555 ns** | **+2.767 ns** |
| The same in a harness whose device can wait | +1.573 ns | +1.683 ns | +1.917 ns |
| Before the interconnect (`2f995f6`): core + memory | +2.295 ns | +2.298 ns | +2.573 ns |
| Before the interconnect: core alone | +2.847 ns | +3.185 ns | +3.390 ns |

Source: the RTL of this repository, for the last two rows of commit `2f995f6`, Gowin V1.9.12.04. The core alone was measured between registers. **All results need the placement rules in [TIMING.md](docs/TIMING.md#repeat-the-measurement)**. The Gowin project is not part of this repository. They are valid for exactly that RTL: see the [limits](docs/TIMING.md#limits).

## Folders

| Folder | Contains |
|---|---|
| [`core/`](core/README.md) | RTL, testbenches, official tests |
| [`memory/`](docs/design/memory.md) | `dpbram`, `main_memory` and their testbenches |
| [`bus/`](docs/design/bus.md) | `data_interconnect` and its testbench |
| [`docs/`](docs/README.md) | Documents and diagrams |
| `program/` | Assembly programs for `rv32_core_tb` and `core_memory_tb` |
| `tools/` | Scripts: simulate, assemble, split a program for the memory, read timing reports |

Changes: [CHANGELOG.md](CHANGELOG.md).
