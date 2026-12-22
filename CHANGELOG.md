# Changelog

What each step gave and why: [docs/DEVELOPMENT_HISTORY.md](docs/DEVELOPMENT_HISTORY.md).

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
