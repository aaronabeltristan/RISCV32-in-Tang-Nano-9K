# RISC-V 32 core for the Tang Nano 9K

A 32-bit RISC-V processor core in SystemVerilog, written to learn CPU design by growing one core from a single cycle to a 5-stage pipeline and closing its timing on a small FPGA, the Sipeed Tang Nano 9K (Gowin GW1NR-LV9QN88PC6/I5).

![core](docs/diagrams/five-stage/rv32_core_block_diagram.svg)

| Item | Current core |
|---|---|
| Instructions | RV32I (ECALL and EBREAK do not trap, FENCE is a no-operation) and all 8 of RV32M |
| Pipeline | IF, ID, EX, MEM, WB; in order, one instruction per cycle at best |
| CPI | 1.150 on the 40 official rv32ui tests |
| Interface | One instruction port, one data port; read data must arrive exactly one cycle after the request |
| Timing, core alone | Meets 60 MHz in all three place & route runs |
| Size, with timing harness | 2,354 logic, 901 registers, 1 DSP multiplier |

## How it works

| Part | Behaviour |
|---|---|
| Forwarding | In EX, from `pr_ex_mem` and `pr_mem_wb` only, so every forwarded value starts at a register |
| Load or shift used by the next instruction | 1 stall |
| Taken branch, JAL, JALR | Decided in EX, redirect from MEM: 3 cycles |
| Multiply | DSP block, 2 cycles in EX |
| Divide | Radix-2, skips leading zero bytes: 4, 12, 20, 28 or 36 cycles in EX |

Details: [pipeline and hazards](docs/PIPELINE.md), [multiply and divide](docs/design/mdu.md), [all documents](docs/README.md).

## Development

| Stage | Design | Fmax or slack | CPI | Commit |
|---|---|---|---|---|
| 1 | Single-cycle RV32I | 17.40 MHz | 1 | `e71a057` |
| 2 | 4 stages; the M extension was added here | 52.89 MHz | 1.10 | `8b4d353` |
| 3 | 5 stages, first version | 51.52 MHz | - | `1834cc1` |
| 4 | 5 stages, RV32IM at 60 MHz | +0.924 ns at 60 MHz | 1.150 | `f06f74e` |
| 5 | Standalone core, timing work E1 to E13, E11 kept | +1.469 ns at 60 MHz | 1.150 | `bc7aa3a` |

Stages 1 to 4 were measured in a test design with memory around the core, stage 5 is the core alone: do not compare the two directly. Slack is the weakest of three runs, with 0.794 ns uncertainty. More: [architecture](docs/ARCHITECTURE.md), [history](docs/DEVELOPMENT_HISTORY.md).

## Simulate

From the repository root, with Icarus Verilog 12 or 14 on the PATH:

```powershell
.\tools\run_sim.ps1 alu_tb                  # one testbench from core/sim
.\tools\run_sim.ps1 rv32_core_tb            # a program on the core
.\core\tests\official\run_official.ps1     # 40 official RISC-V tests
.\tools\check_core.ps1                      # core/rtl compiles on its own
```

What is tested: [verification](docs/VERIFICATION.md).

## Synthesis and timing

| Place / route option | 0 / 0 | 1 / 0 | 1 / 1 |
|---|---|---|---|
| Worst setup slack at 60 MHz, 0.794 ns uncertainty | +1.469 ns | +2.211 ns | +2.890 ns |

Source: commit `bc7aa3a` (E11), Gowin V1.9.12.04; the RTL here has the same code. The core was measured between registers, without memories. The Gowin project is not part of this repository; the conditions are in [TIMING.md](docs/TIMING.md). **The result does not carry over to a design with block RAM:** see the [limits](docs/TIMING.md#limitations).

## Folders

| Folder | Contains |
|---|---|
| [`core/`](core/README.md) | RTL, testbenches, official tests |
| [`docs/`](docs/README.md) | Documents and diagrams |
| `program/` | Assembly programs for `rv32_core_tb` |
| `tools/` | Scripts: simulate, assemble, read timing reports |

Changes: [CHANGELOG.md](CHANGELOG.md).
