# Memory

**Folder:** `memory/` | **Status:** Done in simulation and timing; runs programs 7, 8 and 11 on the FPGA at 60 MHz, also with the interconnect and a device

![main_memory](../diagrams/memory/main_memory_diagram.svg)

| Module | Role |
|---|---|
| `dpbram` | Dual-port block RAM, one byte wide (`WIDTH`, `DEPTH`, `INIT_FILE`) |
| `main_memory` | Four `dpbram`, one per byte: 8 KB for instructions and data |

**Why one block RAM per byte:** a store writes 1, 2 or 4 bytes. With one block RAM per byte, `data_byte_en[k]` is simply its write enable.

**Why two ports:** in one cycle the core can fetch an instruction and load or store data.

## main_memory

| Port | Dir | Width | Connects to `rv32_core` | Description |
|---|---|---|---|---|
| `clk` | in | 1 | `clk` | Clock |
| `instr_en` | in | 1 | `instruction_en` | 1 = fetch, 0 = `instr_rdata` keeps its word |
| `instr_addr` | in | 32 | `instruction_addr` | Byte address |
| `instr_rdata` | out | 32 | `if_instruction` | Instruction, one cycle after the address |
| `data_byte_en` | in | 4 | `dmem_byte_en` | Write enable of each byte, 0000 = read |
| `data_addr` | in | 32 | `dmem_addr` | Byte address |
| `data_wdata` | in | 32 | `dmem_wdata` | Store data, already in its byte lanes |
| `data_rdata` | out | 32 | `dmem_rdata` | Word, one cycle after the address |

`dmem_read` is not needed: port B reads whenever it does not write. Without the [interconnect](bus.md), tie `dmem_ready` to 1 and connect `data_rdata` to both `dmem_rdata` and `dmem_rdata_fast`.

| Parameter | Default | Description |
|---|---|---|
| `WORDS` | 2048 | Number of 32-bit words, a power of two |
| `INIT0` .. `INIT3` | `""` | Hex files of byte 0 (bits 7:0) .. byte 3 (bits 31:24), one byte per line |

## Memory map

| Addresses | Size | Use |
|---|---|---|
| 0x0000-0x0FFF | 4 KB | Code and constants. The core starts at 0x0000 |
| 0x1000-0x1FFF | 4 KB | Data from 0x1000 up, stack from 0x2000 down |
| 0x1000_0000 and up | | Device port of the [interconnect](bus.md). Without it the memory repeats there |

**Why a fixed border at 0x1000:** the address of the first data word does not depend on the size of the program, so a program written by hand can use it directly. Price: code space that is not used is not available for data.

The map is a rule for programs, not hardware. A program sets `sp` to 0x2000 itself, and nothing stops a store into the code or a stack that grows into the data.

## Load a program

```powershell
.\tools\rv32_assembler.ps1 program\program11.S      # program11.hex, one word per line
.\tools\split_hex.ps1 program\program11.hex         # build\program11_byte0.hex .. byte3.hex
```

The four files are `INIT0` .. `INIT3`. Both scripts stop if the program is larger than 4 KB. Only code and constants in `.text` are loaded; a program writes the start values of its data itself.

## Behaviour

| Case | Result |
|---|---|
| Read | The word appears one cycle after the address |
| `instr_en` = 0 | The instruction output keeps its word; the core uses this during a stall |
| Store | Only the bytes with their enable at 1 change |
| Load right after a store to the same address | Gives the new value |
| Fetch of a word in the cycle it is written | Not defined; from the next cycle on the new word is read |
| Address above the size | The memory repeats: 0x2000 is 0x0000 again |
| Reset | Does not clear the memory |

## Limits

- **Nothing protects the code from a store**, and an address between 0x2000 and 0x0FFF_FFFF is not reported: the memory repeats.
- **Programs 2, 7, 8 and 10 and the official tests need separate memories.** Programs 2, 7 and 8 store at addresses where their own code is, program 10 is larger than 8 KB, and the data of the official tests is at 0x10000.
- **Placement:** the timing result depends on where the four block RAMs are placed, see [TIMING.md](../TIMING.md#adding-the-memory).

Size: 4 of the 26 block RAMs of the chip. Tests: `main_memory_tb` (the memory alone) and `core_memory_tb` (the core running program11 from it), see [VERIFICATION.md](../VERIFICATION.md).
