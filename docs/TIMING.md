# Timing of the core at 60 MHz

**Result:** with 2.000 ns setup uncertainty, the core with the interconnect, 8 KB of block RAM and a small device has at least +2.4 ns of worst setup slack in every place & route run. In a harness whose device can wait it is at least +1.5 ns. 0 setup and 0 hold violations, TNS 0. Before the core could wait, it was +2.2 ns with the memory and +2.8 ns alone.

| Worst setup slack (ns) | p0r0 | p1r0 | p1r1 |
|---|---|---|---|
| E11 (`bc7aa3a`), core alone, no placement rules | -0.430 | +0.275 | +2.109 |
| Core alone (`2f995f6`) | +2.847 | +3.185 | +3.390 |
| Core + `main_memory`, 8 KB (`2f995f6`) | +2.295 | +2.298 | +2.573 |
| Core that can wait + `data_interconnect` + `main_memory`, in a harness | +1.573 | +1.683 | +1.917 |
| **The same with a device that answers at once** (ran on the FPGA) | **+2.402** | **+2.555** | **+2.767** |

p0r0 = place 0 / route 0, p1r0 = 1 / 0, p1r1 = 1 / 1.

| | Core alone (`2f995f6`) | Core + memory (`2f995f6`) | With interconnect, harness |
|---|---|---|---|
| Fmax, uncertainty included (MHz) | 72.363 / 74.176 / 75.322 | 69.582 / 69.597 / 70.952 | 66.254 / 66.737 / 67.799 |
| Worst hold slack (ns) | +0.536 | +0.708 | +0.561 |
| Logic, harness included | 2,178 (1,709 LUT, 277 ALU, 32 RAM16) | 2,217 (1,748 LUT, 277 ALU, 32 RAM16) | 2,230 (1,761 LUT, 277 ALU, 32 RAM16) |
| Registers | 981 | 950 | 989 |
| DSP / block RAM | 1 MULT36X36 / 0 | 1 MULT36X36 / 4 | 1 MULT36X36 / 4 |

The harness around the core differs between them, so their sizes cannot be subtracted.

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

The five stages and the 3-cycle branch penalty are unchanged. The cost in cycles is in [PIPELINE.md](PIPELINE.md#hazard-unit), the steps with their numbers in [DEVELOPMENT_HISTORY.md](DEVELOPMENT_HISTORY.md#stage-6-forwarding-at-the-end-of-id).

## Adding the memory

A block RAM gives its data about 3.5 ns after the clock edge, a register after 0.5 ns. With the memory connected, the paths behind it became the longest: load data to the operands and to `pr_mem_wb`, and the instruction to the register number compares.

| Step (core + 8 KB, 2.000 ns uncertainty) | p0r0 | p1r0 | p1r1 |
|---|---|---|---|
| 1. Before | +1.632 | +1.893 | +2.146 |
| 2. Loaded data gets its own register in `pr_mem_wb`; the sign extension is added in WB | +1.264 | +2.421 | +2.988 |
| 3. Block RAMs placed near the logic that uses them | **+2.295** | **+2.298** | **+2.573** |

**Why step 2 helps:** the loaded word no longer passes the select between load and other results, and the sign bit no longer drives 24 bits, before the register. No cycle is added.

**Why step 3 matters:** most of the delay is wire. With the same four sites, exchanging bytes 0 and 3 changed the weakest run from +2.295 to +0.119 ns.

Tried and rejected: byte select moved to WB, a second base register for the address, other orders in `operand_mux`. They made other paths longer. Not forwarding LW from MEM also reached +2.0 ns, but costs a stall.

## Adding the interconnect

`dmem_ready` can stop every stage, and the address now decides between memory and device. Both touch paths that had nothing to spare.

| Step (2.000 ns uncertainty, best placement of each) | p0r0 | p1r0 | p1r1 |
|---|---|---|---|
| 1. `dmem_ready` and the read select from logic | +0.963 | +1.363 | +1.828 |
| 2. The answer of the device goes through a register | +0.699 | +1.558 | +1.608 |
| 3. The memory word goes to forwarding directly (`dmem_rdata_fast`) | **+1.573** | **+1.683** | **+1.917** |

**Why step 3 helps:** one select in front of the memory word was enough to make it the longest path. A load that waited takes the way through WB instead, at most one more stall.

**Price:** an access to a device waits at least one cycle. An access to the memory costs nothing extra.

Tried and rejected: clearing the memory output instead of blocking it (Gowin builds that from logic, not from the reset of the block RAM), and a separate calculation of address bit 28. Both gave violations. Selecting the device by bit 16 instead of 28 gave +2.281 / +1.616 / +2.659 in its best placement, but no clear gain over all placements.

**With a real device:** the harness drives the device port from a pin, so nothing can be simplified. A register with six outputs that answers at once needs less, and the same placement gives **+2.402 / +2.555 / +2.767 ns** (2,141 logic, 805 registers, 4 block RAMs). Six placements were tried; all met timing, two have more than +2.0 ns in all three runs.

**The goal with the interconnect is +1.5 ns.** A device that can wait brings the wait logic back, and every device that is added moves the placement again.

## Longest paths before the interconnect

Measured with commit `2f995f6`.

| Build | Run | Slack | Path |
|---|---|---|---|
| Core alone | p0r0 | +2.847 | `rs1` number -> register file -> operand choice -> `ex_a` |
| Core alone | p1r0 | +3.185 | `ex_b` -> first half of a shift -> `pr_ex_mem` |
| Core alone | p1r1 | +3.390 | "rs2 is used" flag -> operand choice -> `ex_b` |
| With memory | p0r0, p1r0 | +2.295, +2.298 | `ex_b` -> compare -> branch decision -> `pr_ex_mem` |
| With memory | p1r1 | +2.573 | Loaded byte 3 -> operand choice -> `ex_a` |

## Limits

- **The results need the placement rules, and hold for exactly this RTL.** Other placements of the same circuit give other numbers: the core alone in a narrower window (columns 10-37) has only +1.589 / +1.909 / +2.424 ns, and of the 13 placements tried for this RTL with the memory, 2 reached +2.0 ns in all three runs. All 13 met timing. With the interconnect, 8 placements were tried; all met timing, one has more than +1.5 ns in all three runs.
- Any RTL change, and anything connected to the core, needs new runs. Expect the placement to be searched again.
- Only one small device is included; a larger system needs new runs.
- Programs 7, 8 and 11 pass on the FPGA (see [VERIFICATION.md](VERIFICATION.md#on-the-fpga)), on one board and with one placement. A clean report is not the last check: see [mdu.md](design/mdu.md#multiply).

## Repeat the measurement

The Gowin project is not in the repository. Conditions: GW1NR-LV9QN88PC6/I5, Gowin V1.9.12.04, the core alone with every input driven from a register and every output captured in one, no path exceptions. Slow 1.14 V 85 C model for setup, fast 1.26 V 0 C for hold.

**Clock**, with the PLL set to 27 MHz x 20 / 9:

```tcl
create_clock -name sys_clk -period 37.037 -waveform {0 18.518} [get_ports {sys_clk}]
create_generated_clock -name clk_sys -source [get_ports {sys_clk}] -master_clock sys_clk -multiply_by 20 -divide_by 9 [get_pins {u_pll/CLKOUT}]
set_clock_uncertainty -setup 2.000 -from [get_clocks {clk_sys}] -to [get_clocks {clk_sys}]
```

**Placement rules**, in the `.cst` file. The first part keeps the logic inside rows 5-22, columns 8-41. For the version with the interconnect it is columns 8-40: write `C[41:46]` instead of `C[42:46]`:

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

With the memory, a third part fixes the four block RAMs (`u_memory` is the instance name of `main_memory`):

```
INS_LOC "u_memory/u_byte0/mem_mem_0_0_s" BSRAM_R10[5];
INS_LOC "u_memory/u_byte1/mem_mem_0_0_s" BSRAM_R10[7];
INS_LOC "u_memory/u_byte2/mem_mem_0_0_s" BSRAM_R10[6];
INS_LOC "u_memory/u_byte3/mem_mem_0_0_s" BSRAM_R10[8];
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
