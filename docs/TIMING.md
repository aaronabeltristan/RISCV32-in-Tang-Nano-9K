# Timing of the core at 60 MHz

**Result:** at least +1.0 ns of worst setup slack in each of the three place & route configurations, 0 setup and 0 hold violations, TNS 0. Design: experiment E11, RTL commit `bc7aa3a`. Start point: `bb334a7`.

Conditions, the same before and after: GW1NR-LV9QN88PC6/I5, Gowin V1.9.12.04, `clk_sys` 60.000 MHz (16.667 ns), setup uncertainty 0.794 ns, no path exceptions, harness `rv32_core_timing_top`, same project options. Slow 1.14 V 85 C model for setup, fast 1.26 V 0 C for hold.

## Baseline and final

| | Baseline p0r0 | p1r0 | p1r1 | Final p0r0 | p1r0 | p1r1 |
|---|---|---|---|---|---|---|
| Worst setup slack (ns) | +0.194 | +0.056 | +0.913 | **+1.469** | **+2.211** | **+2.890** |
| Fmax (MHz, uncertainty included) | 60.707 | 60.203 | 63.478 | 65.800 | 69.177 | 72.588 |
| TNS (ns) | 0 | 0 | 0 | 0 | 0 | 0 |
| Setup violations | 0 | 0 | 0 | 0 | 0 | 0 |
| Hold violations | 0 | 0 | 0 | 0 | 0 | 0 |
| Worst hold slack (ns) | +0.708 | +0.568 | +0.577 | +0.568 | +0.539 | +0.539 |

p0r0 = place 0 / route 0, p1r0 = 1 / 0, p1r1 = 1 / 1. p1r0 and p1r1 share one placement, so the three runs are two independent placements.

| Resources (harness, place & route) | Baseline | Final |
|---|---|---|
| Logic | 2,322 (1,791 LUT, 339 ALU, 32 RAM16) | 2,354 (1,753 LUT, 409 ALU, 32 RAM16) |
| Registers | 895 | 901 |
| Latches | 0 | 0 |
| DSP / BSRAM | 1 MULT36X36 / 0 | 1 MULT36X36 / 0 |

## Critical paths of the final design

| Run | Slack | Path |
|---|---|---|
| p0r0 | +1.469 | divider iteration: `first_q` -> `r` or 0 -> subtraction -> borrow select -> `r[8]` |
| p1r0 | +2.211 | load-use stall: `ex_instruction[7]` (`rd`) -> register number compare -> hold -> `pr_if_id` enable |
| p1r1 | +2.890 | divide result: `rem_q` -> select -> negate -> `mem_mdu_res[27]` |

SLT follows at +2.045 / +2.479 / +2.951 ns, the branch decision at +2.42 / +2.49 / +3.42 ns.

## Optimisation history

| Exp. | Change (cumulative) | p0r0 | p1r0 | p1r1 | Decision |
|---|---|---|---|---|---|
| - | Baseline | +0.194 | +0.056 | +0.913 | - |
| E1 | ALU / blu subtraction shared, first form | -0.144 | +1.119 | +1.564 | Reverted |
| E2-E6 | Measurements and studies, no RTL change adopted | - | - | - | - |
| E7 | Divider start: the start decision drives only `state`, `done` | -0.167 | +0.596 | +1.138 | Keep as a step |
| E8 | + one less-than for SLT and branches, 4-bit `blu_op`, plain add / subtract | +0.774 | -0.170 | +1.460 | Keep as a step |
| E9 | + mdu negates as `(x ^ m) - m` (carry chain) | +0.515 | +2.090 | +2.639 | Keep as a step |
| E10 | E9 + one right shifter in MEM, flat load unit | +0.131 | +0.679 | +1.538 | Reverted |
| **E11** | E9 + second copy of the rs1 / rs2 numbers for the compares | **+1.469** | **+2.211** | **+2.890** | **Final** |
| E12 | E11 + second copy of the forwarding selects | +1.026 | +1.358 | +1.786 | Reverted (passes, less margin) |
| E13 | E12 + register number compares as XOR / OR | +0.604 | +0.080 | +1.289 | Reverted |

The table is the summary. The patches, reports and logs of each experiment are not in the repository.

## Architecture

The five stages and all interfaces are unchanged, and so is the cycle count of every instruction.

**Divider:** still the radix-2 restoring divider with the byte skip (4, 12, 20, 28 or 36 cycles in EX). The limit was not the iteration but the start: the 32-bit compare of dividend and divisor selected the next value of every data register. Now every start loads them the same way, and the compare decides only `state` and `done`. The dividend is loaded into `r` (it is the remainder of the early cases), and `first_q` makes the first iteration use 0 instead. Other radices: radix-4 had been used earlier and failed (-2.040 ns in one run, see [mdu.md](design/mdu.md)); non-restoring was not built, because the target was met without it.

## Verification

Icarus 12.0 and 14.0 on the development PC, all pass on both:

- 10 unit testbenches, including two new ones: `divider_equiv_tb` (new and previous divider side by side every cycle, reset during a divide, back to back; 207,545 checks) and `branch_tb` (1,984,752 checks).
- `rv32_core_tb` TEST 1, 2, 3, 6, 7, 8, 10; official rv32ui tests 40 / 40.
- Core test traces and official cycle counts are equal to the baseline (compared in a second environment with builds of the same Icarus commits).
- Fault checks: a wrong `first_q` is caught by `divider_equiv_tb`; an rs2 copy that loads during a stall is caught by core tests 7 and 8.
- Test change: `alu_tb` declares the new `lt` signal. No expected value was changed.

Netlist: no latches; the 10 register-number copies are present; the negates use carry cells.

## Limitations

- **The margin depends on the placement.** E13 differs from E11 by a few compares and select registers and is up to 2.1 ns worse. Part of the E9 and E11 gain comes from a better placement. Any RTL change needs new runs.
- The result is for the standalone core in its harness, which has no memories. In a test design with block RAM (same tool and constraints, 2026-12-23) the same core reached only +0.027 / -0.952 / +1.042 ns in the three runs: the 1/0 run failed. The worst paths there were in EX, from the forwarding selects, and most of the delay was routing. **The margin of the core alone does not predict the margin of a design that uses it.**
- This core has not run on the FPGA.
- Timing is from static analysis. The official suite used is rv32ui; the M extension is covered by `mdu_mul_tb`, `mdu_div_tb` and TEST 8.

## Repeat the measurement

The Gowin project is not in the repository. What a new project needs:

- The core alone, with every input driven from a register and every output captured in one.
- These constraints, with the PLL set to 27 MHz x 20 / 9:

```tcl
create_clock -name sys_clk -period 37.037 -waveform {0 18.518} [get_ports {sys_clk}]
create_generated_clock -name clk_sys -source [get_ports {sys_clk}] -master_clock sys_clk -multiply_by 20 -divide_by 9 [get_pins {u_pll/CLKOUT}]
set_clock_uncertainty -setup 0.794 -from [get_clocks {clk_sys}] -to [get_clocks {clk_sys}]
```

- One synthesis, then three place & route runs with place / route options 0/0, 1/0 and 1/1. All three must have 0 setup and 0 hold violations.
