# Load/store unit

**Folder:** `core/rtl/execution_units/lsu/` | **Status:** Done for aligned accesses

![load / store](../diagrams/five-stage/lsu_diagram.svg)

| Module | Stage | Role |
|---|---|---|
| `lsu` | EX, MEM | Wrapper with two halves and no registers of its own |
| `pc_adder` (`u_addr_adder`) | EX | Address rs1 + imm |
| `store_unit` | EX | SB/SH/SW -> lane-placed write data and byte enables |
| `load_unit` | MEM | LB/LH/LW/LBU/LHU -> selected bytes and the extension bit; the extension itself is added in WB |

The two halves work in different stages: a store's request leaves EX; a load's data arrives in MEM. The load's size, sign and byte offset travel to MEM in `pr_ex_mem` (`lsu_op[2:0]`, `addr_lo`).

## lsu

| Port | Dir | Width | Description |
|---|---|---|---|
| `rst` | in | 1 | No read or write strobe during reset |
| `valid` | in | 1 | EX: load or store in EX (`unit` bit 2), and `ex_go`: no redirect in MEM and no memory wait |
| `op` | in | 4 | EX: `lsu_op` = `{store, unsigned, size[1:0]}`; `[2:0]` = funct3 |
| `rs1`, `rs2`, `imm` | in | 32 | EX: base (`ex_a`), store data (`ex_b`), offset (I or S) |
| `dmem_addr` | out | 32 | EX: byte address rs1 + imm |
| `dmem_wdata`, `dmem_byte_en` | out | 32, 4 | EX: store data in its lanes; lanes written (0000 = no store) |
| `dmem_read` | out | 1 | EX: read strobe, load in EX |
| `addr_lo` | out | 2 | EX: byte offset, to `pr_ex_mem` |
| `mem_op`, `mem_addr_lo` | in | 3, 2 | MEM: size / sign and byte offset of the load (from `pr_ex_mem`) |
| `dmem_rdata` | in | 32 | MEM: word read, one cycle after the request or after the wait |
| `load_data` | out | 32 | MEM: selected load value, bits above it 0 |
| `load_sign` | out | 1 | MEM: its extension bit; `pr_mem_wb` keeps it and WB fills the upper bits |

A store is complete when its request leaves EX. A load or store on the wrong path (in EX while a redirect is in MEM) has `valid` = 0, so it sends no request. The same while the access in MEM waits: the request leaves in the cycle in which that one finishes.

## store_unit

| store | funct3 | wdata | byte_en |
|---|---|---|---|
| 0 | - | store_data | 0000 |
| 1 | 000 SB | `{4{store_data[7:0]}}` | `0001 << addr_lo` |
| 1 | 001 SH | `{2{store_data[15:0]}}` | addr_lo[1] ? 1100 : 0011 |
| 1 | 010 SW | store_data | 1111 |
| 1 | other | store_data | 0000 |

The data is copied into every lane it could go to, and `byte_en` picks the lanes that are written. This replaces a lane shifter with wiring. Little-endian.

## load_unit

| funct3 | Load | Selected bits | Extension |
|---|---|---|---|
| 000 | LB | byte `addr_lo` | sign |
| 001 | LH | addr_lo[1] ? [31:16] : [15:0] | sign |
| 010 | LW | [31:0] | - |
| 100 | LBU | byte `addr_lo` | zero |
| 101 | LHU | addr_lo[1] ? [31:16] : [15:0] | zero |
| other | - | - | `'x` |

Example: byte 0xFD gives 0xFFFFFFFD with LB and 0x000000FD with LBU.

| Loaded value used by | LW | LB, LH, LBU, LHU |
|---|---|---|
| The next instruction | 1 stall | 2 stalls |
| The one after it | 0 | 1 stall |

LW can hand its word straight to the operand choice in ID, in the cycle it arrives. A byte or halfword still has to be selected and extended, so it is forwarded one cycle later, from `pr_mem_wb`.

## Not implemented

Misaligned accesses: halfwords ignore `addr[0]`, words ignore `addr[1:0]`, so a misaligned access silently uses the aligned location. The spec requires either support or an exception.
