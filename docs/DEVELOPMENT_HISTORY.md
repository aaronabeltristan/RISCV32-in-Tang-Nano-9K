# Development history

From the first module to the current core, with what each step gave. Numbers before stage 5 were measured in a test design with memory around the core.

| Date (2026) | Step | Commit |
|---|---|---|
| 15 Dec | Register file, ALU, immediates, load / store unit | `448495f` |
| 16 Dec | Single-cycle core, official tests 40 / 40 | `12eea3b` |
| 17 Dec | **Stage 1:** single-cycle core, fetch on the rising edge | `e71a057` |
| 19 Dec | 4-stage pipeline, RV32I | `051215e` |
| 21 Dec | **Stage 2:** M extension, still 4 stages | `8b4d353` |
| 21 Dec | **Stage 3:** fifth stage (WB) | `1834cc1` |
| 22 Dec | Forwarding in EX, execution units, micro-op decoder | `06035ee` |
| 22 Dec | **Stage 4:** 60 MHz | `f06f74e` |
| 23 Dec | **Stage 5:** timing closure, E11 | `bc7aa3a` |
| 23 Dec | **Stage 6:** forwarding at the end of ID | `e9bd5a9` |
| 24 Dec | **Stage 7:** shared memory | `2f995f6` |

## Use an older version

```powershell
git worktree add ..\RISCV32-single-cycle e71a057
cd ..\RISCV32-single-cycle
.\tools\run_sim.ps1 rv32i_core_tb           # from 8b4d353 on: rv32_core_tb
.\core\tests\official\run_official.ps1
```

Test results of each version: [VERIFICATION.md](VERIFICATION.md#older-versions).

## Stage 1: single cycle

Block RAM reads only on a clock edge. The first version read on the falling edge with address = PC, leaving the datapath half a cycle: 8.74 MHz after place & route, below 12 MHz. Reading on the rising edge with the **next PC** as address gives the full cycle: 17.40 MHz. The pipeline keeps this fetch scheme and adds a hold (the current PC is re-read during a stall).

## Stage 2: four stages

**Pipelining.** The pipeline was built one register at a time, measuring Fmax after each step. The main lessons:

| Step | Effect | Lesson |
|---|---|---|
| Decode in ID, controls carried in pr_id_ex | 17.50 -> 19.18 MHz | Carrying the instruction and decoding in EX keeps the decoder on the EX path |
| pr_ex_mem with synchronous data memory | -> 26.59 MHz | The load path (address -> RAM -> load unit) left EX |
| Register file forced to distributed RAM | 31.17 -> 35.59 MHz | Gowin had silently turned the async-read register file into block RAM and retimed it into EX |
| ALU operand select moved into ID, ordered by arrival time | 38.43 -> 45.22 MHz | The forwarding loop is the limit; the latest signal (EX result) must pass the fewest levels |
| Max Fanout 24 / 8 | No gain | The long routes were distance between blocks, not fanout |
| Forward only registered results | Rejected | About a third of instructions use EX forwarding; the stalls would cancel the clock gain |

**Reaching 50 MHz (v2.1).** No RTL change was needed for the core; the clock and the constraint did the work.

| Step | Effect | Lesson |
|---|---|---|
| PLL 12 -> 40.5 MHz, then 50.14 MHz | Fmax 45.22 -> 50.20 -> 54.33 MHz, same RTL | Gowin place & route is timing-driven: against 12 MHz (83 ns) every path passed with 60 ns to spare, so it did not optimise them. 45.22 MHz was a loose result, not the design's limit |
| Two more flip-flops outside the core | 54.33 -> 47.33 MHz, failed 50.14 | No new path failed. A netlist change gives the placer a new starting point and the core landed worse: Fmax is a range (about 47-54 MHz), not one number |
| Over-constraint: `clk_sys` 100 MHz in the `.sdc` | 47.33 -> **52.76 MHz** (60 MHz gave 49.88) | Initially pushed the placer hardest on core paths, at the cost of global negative slack. Later replaced in v2.2 with an honest clock + targeted `set_max_delay` (see below) |

**M extension (v2.2).** Key design iterations across the multiplier, divider, and core integration:

| Step | Effect | Lesson |
|---|---|---|
| Multiplier: Booth + Wallace tree in LUTs vs DSP block | 29.53 MHz and 3,720 LUT vs above 158 MHz and one DSP | The FPGA's hard multiplier beats a LUT multiplier by far |
| Divider: 3 x divisor registered at start, three subtractions with borrow instead of compare + subtract | 54.02 -> 65.59 MHz (before core integration), 90 fewer carry cells | Take adders off the per-iteration path when their inputs do not change |
| Divider in the core, started in the first EX cycle | **41.92 MHz**, fails 50.14 | The start path (negate -> leading-zero count -> shift) began at pr_id_ex across the chip, and the extra area slowed the core's own paths by about 4 ns (routing) |
| Setup cycle for the divide + one MDU result register | **52.31 MHz** (later **52.89 MHz** after SDC cleanup) | Register the operands next to a big block before using them; one cycle per divide is cheap, divides are rare |

**Timing constraints.** The 100 MHz over-constraint pulled v2.1 across 50 MHz, but it measured every path against 10 ns, so the report could not be read directly. v2.2 changed it to the real clock plus one `set_max_delay` on the branch -> fetch address path, with no RTL change:

| Constraint (same v2.2 RTL) | Actual Fmax | Failing setup endpoints |
|---|---|---:|
| `clk_sys` 100 MHz over-constraint | 52.308 MHz | 1,298 (against 10 ns) |
| 50.143 MHz only | 49.203 MHz | 1 of 2,869 |
| **50.143 MHz + `set_max_delay 19.300`** | **52.889 MHz** | **0 of 2,869** |

The 5-stage core no longer needs the `set_max_delay` (it named registers that no longer exist and is commented out in the `.sdc`).

## Stage 3: five stages

The pipeline was rebuilt step by step, with a place & route run after each step:

| Step | Fmax | Lesson |
|---|---|---|
| WB stage (`pr_mem_wb`), register file written in WB with a bypass to ID | 51.52 MHz | First step: a registered result that forwarding can start from (Fmax dipped from 52.89 MHz) |
| Forwarding moved to EX: ID picks operands a / b, EX forwards from registers only | 53.26 MHz | Every forwarding source starts at a flip-flop; the `set_max_delay` was no longer needed |
| Execution units (alu, blu, lsu, mdu); redirect as `taken` + `target` with a 2:1 PC mux | 54.83 MHz | Each unit owns its adders; the PC mux select is a single bit |
| Micro-op decoder (`uop_decoder`, one-hot unit and branch operation) | 47.29 MHz, failed | The one-hot branch operation did not shorten the path from the branch compare to the fetch address |
| Redirect registered in `pr_ex_mem`, taken from MEM (3-cycle penalty); instruction memory read enable for stalls | 60.64 MHz | Starting the fetch address from a register removed the compare from the fetch path; one more flushed instruction per taken branch |
| Reset made the last select on the fetch address (fix for a 1-cycle reset during a redirect) | 57.15 MHz | A correctness fix; the Fmax change is within placement variation |
| mdu magnitude written as xor + carry-in | 57.66 MHz | No real change |
| Divider: byte-aligned skip instead of a leading-zero search and 32-bit shift | **57.0-60.9 MHz** over three runs | The divider start path left the 25 worst paths; judge a change over several place & route runs |

## Stage 4: 60 MHz

Target: 60 MHz with 0.794 ns of setup uncertainty (63 MHz), passing in all three place & route option sets. Each step removed logic from a failing path group; the worst slack per run (0/0, 1/0, 1/1):

| Step | Worst slack | Cost | Lesson |
|---|---|---|---|
| Start (2-cycle multiply, shifts in EX) | -3.175 / -2.197 / -0.929 ns | - | The ALU result select, the divide negate and the radix-4 divider all failed; most path delay was wire |
| Ceiling test (shifts and negate removed, not functional) | -0.596 / +0.294 / +0.873 ns | - | Measured what removing them could give before writing them |
| Divide negate in its own cycle | -1.809 / -2.279 / -1.026 ns | +1 cycle per divide | The divide setup group left the 25 worst in every run |
| Radix-2 divider | -0.854 / -1.739 / -0.682 ns | Divides up to 36 cycles | One carry chain instead of three: -129 logic; the divider group left the 25 worst |
| Shifts in MEM (late result) | -0.913 / -0.254 / +0.952 ns | +55 stalls, CPI 1.150 | The ALU result paths left the 25 worst; ID select and stall paths remained |
| `syn_maxfan` removed from the forwarding selects | **+0.924 / +1.015 / +1.157 ns** | None | The copied select registers (and their copied ID logic) had been spreading placement |

Lessons: compare over all three option sets, not one run; a register copy or `syn_keep` meant to help placement can make it worse; and a clean report is not the last check (a 1-cycle multiply passed the report and failed on the FPGA).

## Stage 5: standalone core

From here the core was built without anything around it, so its timing could be studied alone.

Worst setup slack of the standalone core at 60 MHz with 0.794 ns uncertainty, three place & route configurations:

| Step | p0r0 | p1r0 | p1r1 | Decision |
|---|---|---|---|---|
| Baseline | +0.194 | +0.056 | +0.913 | - |
| E1 shared compare, first form | -0.144 | +1.119 | +1.564 | Reverted |
| E2 to E6 studies: paths, comparator, forwarding, divider | - | - | - | No RTL change |
| E7 divider start | -0.167 | +0.596 | +1.138 | Step |
| E8 one compare for SLT and branches | +0.774 | -0.170 | +1.460 | Step |
| E9 negates on the carry chain | +0.515 | +2.090 | +2.639 | Step |
| E10 one shifter | +0.131 | +0.679 | +1.538 | Reverted |
| **E11 second copy of the register numbers** | **+1.469** | **+2.211** | **+2.890** | **Kept** |
| E12 split forwarding selects | +1.026 | +1.358 | +1.786 | Reverted |
| E13 other compare form | +0.604 | +0.080 | +1.289 | Reverted |

What each change was: [TIMING.md](TIMING.md#earlier-timing-work-e1-to-e13).

## Stage 6: forwarding at the end of ID

**Goal:** a core with at least +2.0 ns to spare in all three runs, now with 2.000 ns uncertainty, so there is room for what gets connected to it later.

**Problem:** every calculation in EX first had to pass the forwarding mux. E11 did not reach the goal, and fixing single paths did not help, because they all shared that start.

**Idea:** choose the final operand one stage earlier. EX then starts directly with its calculation.

![Before and after](diagrams/five-stage/forwarding_before_after.svg)

| Step (core alone, 2.000 ns uncertainty) | p0r0 | p1r0 | p1r1 |
|---|---|---|---|
| 1. Start: E11 | -0.430 | +0.275 | +2.109 |
| 2. Forwarding moved to the end of ID, shift split over EX and MEM | +1.627 | +1.723 | +2.765 |
| 3. Shorter leftovers: one adder for sums and compares, more decoding in IF, divide in smaller steps | +1.463 | +2.171 | +3.061 |
| 4. Compare finished in one step, logic kept close together by placement rules | **+2.615** | **+2.907** | **+3.307** |

**Price:** a result that is not ready at the end of EX now costs a stall when the next instruction uses it. The official tests take 0.7 % more cycles.

Lessons:

- When many paths share one slow part, move that part instead of trimming the paths one by one. Five single fixes were tried first and all were rejected.
- Most of the remaining delay was wire. The core fills about a quarter of the chip, but the tool spread it over almost all columns. Without the placement rules the final core has +1.341 / +1.742 / +1.784 ns.
- A stricter clock constraint did not make the tool find a better result.

**Follow-up (24 Dec):** the decode and the compares done in IF first sat inside `pr_if_id`, which hid them behind the name of a register. They are now `early_decode` and `operand_match` (today `operand_comparator`). The circuit is the same; the slack is +2.297 / +2.712 / +3.492 ns, because the tool places it differently.

## Stage 7: shared memory

**Goal:** the core with its memory at +2.0 ns in all three runs, not only the core alone.

**Problem:** a block RAM answers about 3 ns later than a register, so everything behind it has less time.

**Idea:** register the loaded data directly, finish it in WB, and place the block RAMs next to the logic that waits for them.

**Result:** +2.295 / +2.298 / +2.573 ns with 8 KB of memory, and no extra cycle. The steps are in [TIMING.md](TIMING.md#adding-the-memory).

Lesson: moving work to another stage only helps if that stage has time to spare. The first attempts moved too much into WB and were worse than doing nothing.

## Stage 8: a data port that can wait

**Goal:** connect devices that are slower than the memory, without changing the core for each of them.

**Problem:** the core expected every answer after exactly one cycle, and the memory looks only at the low address bits, so a store to a device would also have written the memory.

**Idea:** `dmem_ready` = 0 freezes every stage, so no forwarding or stall rule changes. `data_interconnect` picks memory or device by one address bit.

**Result:** programs that use only the memory take the same cycles. With a small device the slack is +2.4 ns, as good as before; with a device that can wait it is +1.5 ns. All programs pass on the FPGA. The steps are in [TIMING.md](TIMING.md#adding-the-interconnect).

Lesson: on the longest path even one gate counts. The memory word had to reach the operand choice with nothing in between.
