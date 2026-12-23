# Timing of the core at 60 MHz

**Result:** at least +2.6 ns of worst setup slack in each of the three place & route runs, with 2.000 ns setup uncertainty. 0 setup and 0 hold violations, TNS 0. RTL: commit `e9bd5a9`.

| | Before (E11, `bc7aa3a`) p0r0 | p1r0 | p1r1 | Now p0r0 | p1r0 | p1r1 |
|---|---|---|---|---|---|---|
| Worst setup slack (ns) | -0.430 | +0.275 | +2.109 | **+2.615** | **+2.907** | **+3.307** |
| Setup violations | 3 | 0 | 0 | 0 | 0 | 0 |
| Fmax, uncertainty included (MHz) | - | - | - | 71.167 | 72.677 | 74.854 |

p0r0 = place 0 / route 0, p1r0 = 1 / 0, p1r1 = 1 / 1. Worst hold slack now: +0.551 ns. "Before" is measured with the same 2.000 ns uncertainty, but without the placement rules below.

| Resources (harness included) | Before | Now |
|---|---|---|
| Logic | 2,354 | 2,166 (1,697 LUT, 277 ALU, 32 RAM16) |
| Registers | 901 | 947 |
| DSP / block RAM | 1 MULT36X36 / 0 | 1 MULT36X36 / 0 |

## What changed

![Before and after](diagrams/five-stage/forwarding_before_after.svg)

| Change | Why it helps |
|---|---|
| Forwarding at the end of ID instead of the start of EX | EX starts with its calculation, not with a mux |
| Register numbers and operand kinds decoded in IF | The operand choice in ID has its selects ready |
| One adder / subtractor for sums and compares | Less logic on the operands, shorter wires |
| Shift split: first half in EX, second half in MEM | Neither stage has a whole shifter |
| Unused results are 0 in `pr_ex_mem` | MEM needs an OR instead of a select |
| Divide: sign handling in smaller steps | One more cycle per divide, no long path |
| Placement rules | The core stays together, so wires stay short |

The five stages, the memory interface and the 3-cycle branch penalty are unchanged. The cost in cycles is in [PIPELINE.md](PIPELINE.md#hazard-unit), the steps with their numbers in [DEVELOPMENT_HISTORY.md](DEVELOPMENT_HISTORY.md#stage-6-forwarding-at-the-end-of-id).

## Longest paths now

| Run | Slack | Path |
|---|---|---|
| p0r0 | +2.615 | `ex_b` -> add -> operand choice in ID -> `ex_a` |
| p1r0 | +2.907 | `ex_a` -> first half of a shift -> `pr_ex_mem` |
| p1r1 | +3.307 | immediate format -> immediate -> operand choice -> `ex_b` |

## Limits

- **The result needs the placement rules.** Without them the same RTL has +1.341 / +1.742 / +1.784 ns. With the rules moved to other columns, 4 of 5 positions reached +2.0 ns in all three runs.
- **It is the core alone.** With one 8 KB block RAM connected for code and data, the same RTL has +1.535 / +1.684 / +2.429 ns: it meets timing, with less to spare. The block RAM gives its data late in the cycle.
- Any RTL change needs new runs.
- This core has not run on the FPGA. A clean report is not the last check: see [mdu.md](design/mdu.md#multiply).

## Repeat the measurement

The Gowin project is not in the repository. Conditions: GW1NR-LV9QN88PC6/I5, Gowin V1.9.12.04, the core alone with every input driven from a register and every output captured in one, no path exceptions. Slow 1.14 V 85 C model for setup, fast 1.26 V 0 C for hold.

**Clock**, with the PLL set to 27 MHz x 20 / 9:

```tcl
create_clock -name sys_clk -period 37.037 -waveform {0 18.518} [get_ports {sys_clk}]
create_generated_clock -name clk_sys -source [get_ports {sys_clk}] -master_clock sys_clk -multiply_by 20 -divide_by 9 [get_pins {u_pll/CLKOUT}]
set_clock_uncertainty -setup 2.000 -from [get_clocks {clk_sys}] -to [get_clocks {clk_sys}]
```

**Placement rules**, in the `.cst` file. The first part keeps the logic inside rows 5-22, columns 8-41:

```
LOC_RESERVE R[2:4]C[2:46];
LOC_RESERVE R[23:27]C[2:46];
LOC_RESERVE R[5:9]C[2:7];
LOC_RESERVE R[5:9]C[42:46];
LOC_RESERVE R[11:18]C[2:7];
LOC_RESERVE R[11:18]C[42:46];
LOC_RESERVE R[20:22]C[2:7];
LOC_RESERVE R[20:22]C[42:46];
```

The second part puts the 32 register file cells side by side, one line per cell. For k = 0 to 7 and p = 0, 1, with column = 16 + 2k + p (`u_core` is the instance name of the core):

```
INS_LOC "u_core/u_regfile/gpr_gpr_<p>_<k>_s"  R14C<column>;
INS_LOC "u_core/u_regfile/gpr_gpr_<p>_<k>_s0" R15C<column>;
```

Then one synthesis and three place & route runs with place / route options 0/0, 1/0 and 1/1. All three must have 0 setup and 0 hold violations.

## Earlier timing work (E1 to E13)

Measured with 0.794 ns uncertainty, so the numbers cannot be compared with the ones above.

| Exp. | Change (cumulative) | p0r0 | p1r0 | p1r1 | Decision |
|---|---|---|---|---|---|
| - | Baseline (`bb334a7`) | +0.194 | +0.056 | +0.913 | - |
| E1 | ALU / blu subtraction shared, first form | -0.144 | +1.119 | +1.564 | Reverted |
| E2-E6 | Measurements and studies, no RTL change adopted | - | - | - | - |
| E7 | Divider start: the start decision drives only `state`, `done` | -0.167 | +0.596 | +1.138 | Step |
| E8 | + one less-than for SLT and branches, 4-bit `blu_op` | +0.774 | -0.170 | +1.460 | Step |
| E9 | + mdu negates as `(x ^ m) - m` (carry chain) | +0.515 | +2.090 | +2.639 | Step |
| E10 | E9 + one right shifter in MEM, flat load unit | +0.131 | +0.679 | +1.538 | Reverted |
| **E11** | E9 + second copy of the rs1 / rs2 numbers for the compares | **+1.469** | **+2.211** | **+2.890** | **Kept** |
| E12 | E11 + second copy of the forwarding selects | +1.026 | +1.358 | +1.786 | Reverted |
| E13 | E12 + register number compares as XOR / OR | +0.604 | +0.080 | +1.289 | Reverted |
