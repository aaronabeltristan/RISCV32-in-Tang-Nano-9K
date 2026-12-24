# Interconnect

**Folder:** `bus/` | **Module:** `data_interconnect` | **Status:** Done in simulation and timing; runs on the FPGA at 60 MHz with one device

![data_interconnect](../diagrams/bus/data_interconnect_diagram.svg)

**Problem:** the memory looks only at address bits 12:2, so a store to 0x1000_0000 would also write word 0, the first instruction. And a slow device needs a way to let the core wait.

**Idea:** one module decides by address bit 28. The memory stays directly connected; the device port works from registers and has its own clock cycle.

## Timing of an access

| Cycle | Access to the memory | Access to a device |
|---|---|---|
| 0 | Request (EX) | Request (EX) |
| 1 | Answer (MEM) | `dev_valid` = 1, the core waits; the device answers in this cycle or later |
| 2 | | The core gets the answer, if the device was ready in cycle 1 |

## Ports

| Port | Dir | Width | Description |
|---|---|---|---|
| `clk`, `rst` | in | 1 | Clock; synchronous reset, active high |
| `core_*` | | | Data port of `rv32_core` (`dmem_*`) |
| `ram_*` | | | Data port of `main_memory`; `ram_rdata` also goes to `dmem_rdata_fast` |
| `dev_valid` | out | 1 | A request is there; stays 1, with the outputs below unchanged, until `dev_ready` = 1 |
| `dev_addr`, `dev_wdata` | out | 32 | Byte address, store data in its byte lanes |
| `dev_byte_en` | out | 4 | Write enable of each byte, 0000 = read |
| `dev_ready` | in | 1 | 1 = finished in this cycle |
| `dev_rdata` | in | 32 | Read word, valid with `dev_ready` |

## Cost and limits

**Price:** every device access waits at least one cycle. An access to the memory never waits, so a program without devices takes the same cycles as before.

A device port that never gets ready stops the core. With no device, tie `dev_ready` to 1 and `dev_rdata` to 0. Address bits 31:29 are not looked at.

The memory behind it: [memory.md](memory.md). The wait in the core: [PIPELINE.md](../PIPELINE.md#data-port-request-and-answer). Timing results: [TIMING.md](../TIMING.md#adding-the-interconnect).

Test: `.\tools\run_sim.ps1 data_interconnect_tb`, see [VERIFICATION.md](../VERIFICATION.md).
