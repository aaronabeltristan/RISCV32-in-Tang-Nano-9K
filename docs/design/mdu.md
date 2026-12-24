# Multiply / divide unit (M extension)

**Folder:** `core/rtl/execution_units/mdu/` | **Modules:** `mdu`, `divider` | **Status:** Done: all 8 M-extension instructions. Multiply: 2 cycles in EX (operands registered). Divide: 5, or 13 / 21 / 29 / 37 cycles in EX (setup, negate, radix-2 divider, sign). Simulation passes (`mdu_div_tb` 13,160 checks, `mdu_mul_tb` 13,152 checks, program8 129 checks). An earlier version passed the same 129 checks on the FPGA at 60 MHz (commit `f06f74e`)

The `mdu` is one of the four execution units in EX. It takes rs1 / rs2 from `pr_id_ex` and gives a 32-bit result, which is captured in `pr_ex_mem` (`mdu_res`) at the end of EX. The field is 0 for other instructions, so MEM ORs it with the other results and forwards it from there. `uop_decoder` marks every R-type instruction with instruction[25] = 1 as an mdu instruction (`unit` bit 3); `mdu_op` is its funct3.

| funct3 | Instruction | rs1 | rs2 | Result | Cycles in EX |
|---|---|---|---|---|---|
| 000 | MUL | either | either | product[31:0] | 2 |
| 001 | MULH | signed | signed | product[63:32] | 2 |
| 010 | MULHSU | signed | unsigned | product[63:32] | 2 |
| 011 | MULHU | unsigned | unsigned | product[63:32] | 2 |
| 100 | DIV | signed | signed | quotient | 5, 13, 21, 29 or 37 |
| 101 | DIVU | unsigned | unsigned | quotient | 5, 13, 21, 29 or 37 |
| 110 | REM | signed | signed | remainder (sign of rs1) | 5, 13, 21, 29 or 37 |
| 111 | REMU | unsigned | unsigned | remainder | 5, 13, 21, 29 or 37 |

An instruction right after a multiply or divide that uses its result waits one cycle.

## mdu

| Port | Dir | Width | Description |
|---|---|---|---|
| `clk`, `rst` | in | 1 | Clock, synchronous reset (active high) |
| `valid` | in | 1 | The instruction in EX is an mdu instruction (`unit` bit 3) |
| `go` | in | 1 | It may start: no redirect in MEM and no memory wait |
| `rs1`, `rs2` | in | 32 | Operands from `pr_id_ex` |
| `funct3` | in | 3 | `mdu_op` from `pr_id_ex` |
| `busy` | out | 1 | A multiply in its setup cycle, or a divide not finished: hold IF, ID and EX |
| `last` | out | 1 | Last busy cycle. The core keeps `ex_busy` in a register: set when an mdu instruction enters EX, cleared by `last` |
| `result` | out | 32 | Result of the instruction in EX (to `pr_ex_mem`) |

## Multiply

![mdu multiply path](../diagrams/rv32im/mdu_multiply_diagram.svg)

- Both operands are extended to 33 bits: a signed operand copies bit 31 into bit 32, an unsigned one gets 0. One 33 x 33 signed multiply then serves all four instructions (0xFFFFFFFF stays +4294967295 for an unsigned operand).
- `a_signed = (funct3[1:0] != 11)`, `b_signed = ~funct3[1]`.
- Two cycles in EX. Setup cycle (`busy` = 1): `a33` / `b33` are registered in `a33_q` / `b33_q`. Done cycle: `product = a33_q * b33_q`, and the low or high 32 bits are selected (`funct3[1:0] == 00` ? low : high); the result goes into `pr_ex_mem` at the end of the done cycle.
- `setup_q` (shared with the divide) is 1 once the setup cycle is done and clears at the end of the done cycle; for a multiply `busy = is_mul & ~setup_q`.
- The done cycle uses only `a33_q` / `b33_q`.
- One DSP block (MULT36X36). Gowin synthesis puts `a33_q` / `b33_q` into the DSP input registers: the netlist has `AREG = 1`, `BREG = 1` and no output or pipeline register (`OUT0_REG`, `OUT1_REG`, `PIPE_REG` = 0).

**Why two cycles:** with the 60 MHz clock and a 1-cycle multiply (forwarding -> DSP -> half select in one cycle), the multiply / divide program failed on the FPGA at check 006 (MULH), although the timing report of that build had 0 failing endpoints. The same 1-cycle design passed at 50.14 MHz. With the operands registered, it passed at 60 MHz (build before the ALU result-select change). The timing report does not show why the 1-cycle path failed: that finding is from the FPGA only.

## Divide

![mdu divide unit](../diagrams/rv32im/mdu_divide_diagram.svg)

The divide stays in EX while `busy = 1`; `pr_id_ex` holds it, so `valid` and `funct3` stay the same. The mdu reads rs1 and rs2 only in its first (setup) cycle; everything after that works from its own registers.

| Cycle in EX | What happens |
|---|---|
| 1 (setup) | rs1 / rs2 are registered in `mag1_q` / `mag2_q`, a negative signed operand inverted, with their signs (`rs1_neg_q`, `rs2_neg_q`) and the REM select (`rem_q`) |
| 2 (negate) | 1 is added to an inverted operand (two's complement: invert, add 1). The result sign goes into `neg_q`, the non-zero bytes of the dividend into `nz_q` |
| 3 (start) | The divider starts from `mag1_q` / `mag2_q` |
| 4 ... | The divider iterates, 1 quotient bit per cycle |
| done | The quotient (DIV) or remainder (REM) goes into `dres_q`, inverted when `neg_q` is 1 |
| last (sign) | 1 is added when `neg_q` is 1; the result is captured in `pr_ex_mem` and the divide moves to MEM |

Cycles in EX: 5 when rs2 = 0 or \|rs1\| < \|rs2\| (the divider's early cases); otherwise 5 + count, where count is 32, 24, 16 or 8 by the highest non-zero byte of \|rs1\|: 37, 29, 21 or 13 cycles.

**Result sign:** the remainder takes the sign of rs1; the quotient is negated when the signs differ, but not for a divide by zero. `neg_q` is computed in the negate cycle from registers.

| Special case (no trap) | DIV | DIVU | REM | REMU | How it comes out |
|---|---|---|---|---|---|
| x / 0 | -1 (all ones) | all ones | rs1 | rs1 | Divider early case: quotient all ones, remainder = \|rs1\|; quotient not negated, remainder gets the sign of rs1 |
| -2^31 / -1 | -2^31 | - | 0 | - | \|-2^31\| = 0x8000_0000 unsigned, / 1 = 0x8000_0000; signs equal, no negation |

## divider

Unsigned radix-2 restoring divider, one quotient bit per cycle, with a byte-aligned skip of the dividend's leading zero bytes.

| Port | Dir | Width | Description |
|---|---|---|---|
| `clk`, `rst` | in | 1 | Clock, synchronous reset (resets the control registers only) |
| `start` | in | 1 | Sampled in IDLE only; must be low in the done cycle |
| `dividend`, `divisor` | in | 32 | Read in the start cycle; the dividend must stay stable while `early` = 1 |
| `dividend_nz` | in | 3 | Bit k: byte k (3, 2, 1) of the dividend is not 0 |
| `quotient`, `remainder` | out | 32 | Valid from `done` until the next start |
| `early` | out | 1 | The last divide was an early case |
| `busy` | out | 1 | Iterating (unused by the mdu) |
| `done` | out | 1 | One cycle when the result is ready |

| Phase | Work |
|---|---|
| Start, early case | divisor = 0: quotient all ones, remainder = dividend. dividend < divisor: quotient 0, remainder = dividend. Done next cycle (latency 1): the outputs come from two flags (`zero_q`, `less_q`) and the dividend |
| Every start | Byte skip (table below) loads `dividend_q` and `count`; `divisor_q` = divisor; `r` = 0; `q` = 0. The early-case compares go only into the two flags |
| Each CALC cycle | next_r = {r, dividend_q[31]}; d1 = next_r - divisor_q, one bit wider than next_r (top bit = borrow). Borrow 0: bit 1, r = d1; borrow 1: bit 0, r = next_r. The bit is shifted into q; dividend_q shifts left 1 |

**Byte skip:**

| dividend[31:24] | [23:16] | [15:8] | Shift | `dividend_q` | count | Latency |
|---|---|---|---|---|---|---|
| not 0 | - | - | 0 | dividend | 32 | 33 |
| 0 | not 0 | - | 8 | dividend << 8 | 24 | 25 |
| 0 | 0 | not 0 | 16 | dividend << 16 | 16 | 17 |
| 0 | 0 | 0 | 24 | dividend << 24 | 8 | 9 |

A shift by whole bytes never moves the leading 1 out. Up to 7 leading zero bits inside the kept top byte are iterated over as 0 bits, so a divide can take up to 7 cycles more than with a skip by exact bits. Latency: 1 cycle for the early cases, otherwise 1 + count (9, 17, 25 or 33).

One subtraction per cycle, from registers: one carry chain and a 2:1 select per bit. (The earlier radix-4 version ran three subtractions side by side, against 1x, 2x and 3x the divisor, plus a 3 x divisor register; see Timing below.)

## In the pipeline

| Signal | From | Effect (hazard_unit, [core.md](../PIPELINE.md)) |
|---|---|---|
| `mdu_res` in `pr_ex_mem` | mdu | Forwarded from MEM to ID; 1 stall when the next instruction uses it |
| `ex_busy` | core, from mdu `last` | Hold PC, pr_if_id, pr_id_ex; bubble into pr_ex_mem every held cycle |
| `go` = `~mem_taken & ~mem_wait` | core | Nothing starts on the wrong path (in EX while a redirect is in MEM) or while the access in MEM waits |

## Timing and cost

| Item | Value |
|---|---|
| Current core alone: 60 MHz + 2.000 ns setup uncertainty, three place & route runs | Worst setup slack +2.847 / +3.185 / +3.390 ns. The worst path of each run is outside the mdu |
| E11 alone: 60 MHz + 0.794 ns | +1.469 / +2.211 / +2.890 ns. The divider iteration was the worst path in the first run |
| Divide setup with the negate in the first cycle (before the negate cycle) | forwarding -> 6-LUT magnitude ripple -> `mag*_q`: -1.894 / -1.487 / -0.236 ns against the same target |
| Radix-4 iteration (before radix-2) | `r` -> three carry chains -> select -> `r`: -2.040 ns in one run, 68% of it wire |
| Fmax with the registered multiply, radix-4, 60 MHz without uncertainty (one run) | 60.272 MHz, worst setup slack +0.075 ns |
| Fmax of the core with the 1-cycle multiply (after place & route, shifts still in EX) | 57.0-60.9 MHz over three place-and-route runs against the 50.143 MHz clock, 0 failing endpoints; no divider path among the 25 worst |
| Divider, start path | The byte skip replaced a leading-zero search and a 32-bit shift in the start cycle (the dividend -> `dividend_q` path went from 8 to 5-6 logic levels) |
| Multiply before core integration | DSP combinational with half select and two muxes: 117 MHz |

**Why the setup cycle:** the first version started the divider in the first EX cycle, with the negate, leading-zero count and shift all in front of it. That build reached only 41.92 MHz. Registering the magnitudes inside the mdu first fixed it for one more cycle per divide. Details: [DEVELOPMENT_HISTORY.md](../DEVELOPMENT_HISTORY.md).

**Why the negate cycle and radix-2 (60 MHz with margin):** against 60 MHz plus 0.794 ns of setup uncertainty (a 63 MHz margin), two divide paths failed. The negate (a 6-LUT ripple) sat right behind the forwarding mux in the setup cycle; moving it into its own cycle, from registers, removed that group from the 25 worst in all three place & route runs, for one cycle per divide. The radix-4 iteration (three carry chains and a 3-way select, spread over the chip) failed in one run on wiring; one subtraction per cycle removed it from the 25 worst and saved 129 logic cells and 33 registers, for up to 16 more cycles per divide. RV32I code is unaffected.

**Why the sign cycle (current core):** selecting quotient or remainder and negating it in one step was one of the long paths left. Now the value is selected and inverted into `dres_q`, and the 1 is added in the next cycle.
