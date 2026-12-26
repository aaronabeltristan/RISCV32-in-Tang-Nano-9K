# Performance: where the cycles go

Measured in simulation on 2026-12-26 with `core/tests/performance`. The memory always answers after one cycle, as `main_memory` does. Nothing here was measured on the FPGA.

## Result

An ideal run needs one cycle per instruction (CPI 1). The columns show how much of the run time is lost, in percent of all cycles.

| Program | Cycles | CPI | Jumps | Waiting for late results | Multiply | Divide |
|---|---|---|---|---|---|---|
| coremark | 1,187,682 | 1.606 | **20.9** | 15.2 | 1.6 | 0 |
| dhrystone | 460,518 | 1.580 | **31.3** | 5.3 | 0.1 | 0 |
| qsort | 228,326 | 1.451 | **28.2** | 2.9 | 0 | 0 |
| rsort | 238,680 | 1.366 | 7.1 | **19.7** | 0 | 0 |
| median | 6,637 | 1.576 | **36.5** | 0.0 | 0 | 0 |
| towers | 4,713 | 1.203 | **14.2** | 2.7 | 0 | 0 |
| vvadd | 3,604 | 1.497 | **24.9** | 8.3 | 0 | 0 |
| multiply | 43,404 | 1.619 | **23.5** | 14.7 | 0 | 0 |
| matmul | 20,167 | 1.494 | 3.8 | 9.0 | **20.3** | 0 |
| crc32 | 58,370 | 1.295 | 5.3 | **17.5** | 0 | 0 |
| primes | 413,975 | 5.455 | 9.7 | 6.1 | 2.8 | **63.1** |

- **Jumps** (taken branches, JAL, JALR) are the largest loss in 7 of 11 programs. Each costs 3 cycles.
- **Late results** come next. In coremark: byte and halfword loads 5.3 %, shifts 4.5 %, LW 3.7 %, multiply 1.6 %, SLT 0.2 %.
- **Divide** matters only in a program that divides all the time.
- The official tests give CPI 1.158 (rv32ui). Real programs have more loops, so they lose more.

## Why the numbers can be trusted

| Check | Result |
|---|---|
| Every lost cycle has a cause | `other` = 0 in all 11 programs |
| The programs compute the right result | 10 of 11 check themselves; dhrystone does not |
| Every counted instruction compared with a separate RV32IM model (not in this repository) | Same instructions in the same order, all 11 programs |

These are not official CoreMark or Dhrystone scores: the runs are too short.

## A better compiler setting

The core does not change here, only the option `-mtune=sifive-7-series` is added. Clang then writes other code: for example, it repeats a loop body several times, so there are fewer jumps back (coremark: 57,537 instead of 82,910).

| Program | Cycles before | Cycles after | Speedup |
|---|---|---|---|
| coremark | 1,187,682 | 978,452 | 1.21 |
| dhrystone | 460,518 | 366,018 | 1.26 |
| qsort | 228,326 | 212,616 | 1.07 |
| rsort | 238,680 | 213,657 | 1.12 |
| median | 6,637 | 7,034 | **0.94, slower** |
| towers | 4,713 | 4,901 | **0.96, slower** |
| vvadd | 3,604 | 1,364 | 2.64 |
| multiply | 43,404 | 22,235 | 1.95 |
| matmul | 20,167 | 18,569 | 1.09 |
| crc32 | 58,370 | 47,601 | 1.23 |
| primes | 413,975 | 384,751 | 1.08 |

Price: larger programs. Coremark grows from 11 KB to 26 KB, crc32 from 0.6 KB to 2.2 KB. That matters with 8 KB of memory.

## What a change of the core could give (estimates)

**None of this is built.** The instruction lists of the runs were replayed in a small cycle model. For the core as it is, the model gives exactly the measured cycles in all 11 programs. The clock is assumed to stay the same, which only synthesis can show.

| Change | coremark | dhrystone | qsort | Average of 11 |
|---|---|---|---|---|
| Remember the target of taken jumps, 16 entries | 1.19 | 1.24 | 1.16 | **1.15** |
| The same, 64 entries | 1.20 | 1.35 | 1.17 | 1.16 |
| JAL and backward branches already jump in ID | 1.09 | 1.19 | 1.03 | 1.07 |
| Shift result ready in EX | 1.05 | 1.00 | 1.01 | 1.05 |
| Multiply in 1 cycle | 1.02 | 1.00 | 1.00 | 1.02 |
| Byte and halfword loads with 1 stall | 1.03 | 1.03 | 1.00 | 1.01 |

The average is the geometric mean. The model lets the predictor learn from a jump before the next instruction is fetched. Real hardware learns a few cycles later, so very short loops may gain a little less.

Two of these were in earlier versions and cost clock speed: [shifts in EX](DEVELOPMENT_HISTORY.md) and the 1-cycle multiply, which failed on the FPGA at 60 MHz.
