# Official RISC-V tests (rv32ui)

Programs from riscv-tests (github.com/riscv-software-src/riscv-tests, commit 61d7d48),
compiled for rv32_core's Harvard memories.

| Path | Content |
|---|---|
| `hex/<name>.imem.hex` | Code, loaded into instruction memory (word 0 = address 0x0000) |
| `hex/<name>.dmem.hex` | Data, loaded into data memory (word 0 = address 0x10000, decoded as addr[9:2]) |
| `dump/<name>.dump` | Disassembly; search `<test_N>` to find a failing case |
| `tests.txt` | The 40 tests that run on this core |
| `tools/link.ld` | Linker script used: code at 0x0000, data at 0x10000 |
| `tools/tohex.py` | Splits each ELF into the two hex files |
| `rv32_official_tb.sv` | Testbench: loads one test, stops at the first ECALL, checks x3 (gp) |
| `rv32_official_tb.f` | File list |
| `run_official.ps1` | Compiles once, runs every test, prints the summary |

## Run (from the project root)

```
.\core\tests\official\run_official.ps1                  # all 40 tests
.\core\tests\official\run_official.ps1 -Test add        # one test
.\core\tests\official\run_official.ps1 -Test add -Waves # one test with GTKWave
```

## Result rule

At the first ECALL, x3 (gp) = 1 means pass; gp = 2n + 1 means test case n failed.

## Not included (3 of 43)

| Test | Reason |
|---|---|
| fence_i | Self-modifying code; impossible with separate instruction and data memories |
| ld_st | 1,036 words; does not fit the 1,024-word instruction memory |
| ma_data | Misaligned accesses; not supported by this core |

## How the hex files were built

```
clang --target=riscv32 -march=rv32i -mabi=ilp32 -mno-relax -nostdlib -nostartfiles \
      -fuse-ld=lld -I env/p -I isa/macros/scalar -T tools/link.ld isa/rv32ui/<name>.S -o <name>.elf
llvm-objcopy -O binary -j .text.init -j .text <name>.elf  -> imem
llvm-objcopy -O binary -j .data <name>.elf                -> dmem
```
