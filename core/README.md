# core

Top module `rv32_core`: RV32I and M, 5 stages. One instruction port and one data port; no memories.

| Folder | Contains |
|---|---|
| `rtl/rv32_core.sv` | The five stages wired together |
| `rtl/control_unit/` | Decoders |
| `rtl/datapath/` | PC, pipeline registers, register file, immediates, operand choice with forwarding |
| `rtl/execution_units/` | `alu`, `blu` (branches), `lsu` (loads, stores), `mdu` (multiply, divide) |
| `rtl/hazard/` | Register number matches, forwarding selects, stalls, flushes |
| `sim/` | Unit testbenches and the core program test; memory models for them in `sim/memory/` |
| `tests/official/` | The official rv32ui and rv32um tests |
| `tests/performance/` | C programs that show where cycles are lost |

The RTL needs nothing outside `core/rtl` (`tools/check_core.ps1` checks it). Documents: [docs/](../docs/README.md).
