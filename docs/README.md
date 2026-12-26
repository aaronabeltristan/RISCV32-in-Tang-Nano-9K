# Documents

| Document | Contains |
|---|---|
| [Guide](https://aaronabeltristan.github.io/RISCV32-in-Tang-Nano-9K/GUIDE.html) | **Start here:** the whole repository explained, module by module, with figures. The file is `GUIDE.html`; GitHub itself shows it only as code |
| [Single-cycle simulator](https://aaronabeltristan.github.io/RISCV32-in-Tang-Nano-9K/single-cycle/) | The first version of the processor in the browser: one instruction per clock, step by step. Not the current 5-stage core |
| [ARCHITECTURE.md](ARCHITECTURE.md) | The versions compared, with diagrams; module tree of the current core |
| [PIPELINE.md](PIPELINE.md) | Current core: ports, stages, hazards, cost of each instruction |
| [design/datapath.md](design/datapath.md) | Pipeline registers, register file, ALU, branch unit |
| [design/control_unit.md](design/control_unit.md) | Decoders and micro-operations |
| [design/lsu.md](design/lsu.md) | Loads and stores |
| [design/mdu.md](design/mdu.md) | Multiply and divide |
| [design/memory.md](design/memory.md) | The 8 KB memory for instructions and data, and how to connect it |
| [design/bus.md](design/bus.md) | The interconnect between the core, the memory and a device |
| [design/encodings.md](design/encodings.md) | Encodings shared by several modules |
| [ISA_SUPPORT.md](ISA_SUPPORT.md) | Instructions supported and not supported |
| [VERIFICATION.md](VERIFICATION.md) | Testbenches, programs, official tests, results of older versions |
| [PERFORMANCE.md](PERFORMANCE.md) | Real programs: how many cycles are lost and why |
| [TIMING.md](TIMING.md) | Timing of the current core, alone and with the memory, and its limits |
| [DEVELOPMENT_HISTORY.md](DEVELOPMENT_HISTORY.md) | How the core got here, what each step gave, commits |

Diagrams (editable SVG) are in `diagrams/`: `five-stage/` and `rv32im/` show the current core, `memory/` the memory, `bus/` the interconnect; `single-cycle/`, `four-stage/` and `five-stage-e11/` are historical.
