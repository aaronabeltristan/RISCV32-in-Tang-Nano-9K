# Performance programs

Eleven C programs run on `rv32_core` in simulation. The testbench counts every cycle and gives each lost cycle a cause. Results and what they mean: [docs/PERFORMANCE.md](../../../docs/PERFORMANCE.md).

## Run (from the project root)

```powershell
.\core\tests\performance\run_performance.ps1                  # all, one to a few minutes
.\core\tests\performance\run_performance.ps1 -Program crc32   # one program
```

The exact counts go to `build/performance_results.csv`.

| Path | Content |
|---|---|
| `programs.txt` | The programs that run |
| `hex/<name>.hex` | Code and data in one file, word 0 = address 0 |
| `rv32_performance_tb.sv`, `.f` | Testbench with a 128 KB memory (only for simulation), file list |
| `run_performance.ps1` | Compiles once, runs every program, prints the table |
| `src/` | Own programs, start code, linker script, and `build.sh`, which makes the hex files |

## How it counts

Counting starts after `ori x0, x0, 1` and stops after `ori x0, x0, 2`. Both write x0, so they do nothing in the program. Start-up and result check are not counted.

| Column in the csv | Counts |
|---|---|
| `instr` | Instructions that leave EX, without bubbles |
| `jumps` | Taken branches, JAL and JALR. Each costs 3 cycles |
| `word`, `sub`, `shift`, `slt`, `waitmul`, `waitdiv` | One cycle each: ID waits for the late result of LW, a byte or halfword load, a shift, SLT, a multiply, a divide |
| `mul`, `div` | Cycles in which a multiply or divide holds EX |
| `other` | What is left. It must be 0, otherwise the script reports a failure |

## Result rule

At the ECALL, x3 (gp) = 0 means that the program found its own result correct. **Dhrystone does not check its result**, so its PASS only means that it reached the end.

## Where the programs come from

| Program | Source |
|---|---|
| crc32, matmul, primes | Written for this test |
| dhrystone, median, multiply, qsort, rsort, towers, vvadd | riscv-tests benchmarks, commit 61d7d48 |
| coremark | eembc/coremark, commit 96a71e4, 2 iterations |

`multiply` multiplies in software, with shifts and adds. Compiled with clang 18, `-O2 -march=rv32im`. The runs are too short for an official CoreMark or Dhrystone score.
