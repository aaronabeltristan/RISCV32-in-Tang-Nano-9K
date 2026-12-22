# Architecture

How the core changed from version to version. The current core in detail: [PIPELINE.md](PIPELINE.md).

| | 1. Single-cycle | 2. Four stages | 3. Five stages, first | 4. Five stages, 60 MHz | 5. Current (E11) |
|---|---|---|---|---|---|
| Commit on `main` | `e71a057` | `8b4d353` | `1834cc1` | `f06f74e` | `bc7aa3a` |
| ISA | RV32I | RV32IM | RV32IM | RV32IM | RV32IM |
| Stages | 1 | IF ID EX MEM | IF ID EX MEM WB | Same | Same |
| Core module | `rv32i_core` | `rv32_core` | `rv32_core` | `rv32_core` | `rv32_core` |
| Pipeline registers | - | `pr_if_id`, `pr_id_ex`, `pr_ex_mem` | + `pr_mem_wb` | Same | + second copy of the rs1 / rs2 numbers |
| Forwarding applied in | - | ID | ID | EX | EX |
| Taken branch | 0 extra cycles | 2 | 2 | 3 | 3 |
| Load used next | 0 | 1 stall | 1 stall | 1 stall, shifts too | Same |
| Multiply, cycles in EX | - | 1 | 1 | 2 | 2 |
| Divide, cycles in EX | - | 3 to 19, radix-4 | Same | 4 to 36, radix-2 | Same |
| CPI, official tests | 1 | 1.10 | Not recorded | 1.150 | 1.150 |
| Timing | 17.40 MHz | 52.89 MHz | 51.52 MHz | +0.924 / +1.015 / +1.157 ns at 60 MHz | +1.469 / +2.211 / +2.890 ns at 60 MHz |

- **The M extension came before the fifth stage.** There is no 5-stage version with RV32I only. The last RV32I-only core has 4 stages: commit `051215e`.
- **Timing:** versions 1 to 4 were measured in a test design with memory around the core. Version 5 is the core alone; compare it with its own baseline, +0.194 / +0.056 / +0.913 ns.

## Diagrams

| Version | Diagrams |
|---|---|
| Single-cycle, historical | [core](diagrams/single-cycle/rv32i_core_block_diagram.svg), [datapath](diagrams/single-cycle/datapath_diagram.svg), [control](diagrams/single-cycle/control_unit_diagram.svg) |
| 4-stage, historical | [core](diagrams/four-stage/rv32_core_block_diagram.svg), [every signal](diagrams/four-stage/rv32_core_pipeline_diagram.svg), [datapath](diagrams/four-stage/datapath_diagram.svg), [control](diagrams/four-stage/control_unit_diagram.svg), [divide](diagrams/four-stage/mdu_divide_diagram.svg) |
| 5-stage, current | [core](diagrams/five-stage/rv32_core_block_diagram.svg), [every signal](diagrams/five-stage/rv32_core_pipeline_diagram.svg), [datapath](diagrams/five-stage/datapath_diagram.svg), [control](diagrams/five-stage/control_unit_diagram.svg), [load / store](diagrams/five-stage/lsu_diagram.svg), [multiply](diagrams/rv32im/mdu_multiply_diagram.svg), [divide](diagrams/rv32im/mdu_divide_diagram.svg) |

The historical diagrams describe their own version.

### Single-cycle

![Single-cycle core](diagrams/single-cycle/rv32i_core_block_diagram.svg)

### Four stages

![4-stage core](diagrams/four-stage/rv32_core_block_diagram.svg)

### Five stages, current

![5-stage core](diagrams/five-stage/rv32_core_block_diagram.svg)

## Pipeline of the current core

| Stage | Work |
|---|---|
| IF | PC, PC + 4 or redirect target; the instruction memory reads the next PC |
| ID | Decode once, register file read with the WB bypass, operand choice, forwarding selects |
| EX | Forwarding, then ALU, branch unit, load / store unit or multiply / divide unit |
| MEM | Data memory answer, shifter, result select, branch redirect |
| WB | Register file write |

## Modules of the current core

```
rv32_core                core/rtl/rv32_core.sv
|-- IF
|   |-- program_counter  rtl/datapath/program_counter.sv
|   |-- pc_adder         rtl/datapath/pc_adder.sv        (PC + 4)
|   `-- mux2             rtl/datapath/mux2.sv            (PC mux)
|-- pr_if_id             rtl/datapath/pr_if_id.sv
|-- ID
|   |-- control_unit     rtl/control_unit/control_unit.sv
|   |   |-- controller   rtl/control_unit/controller.sv
|   |   `-- uop_decoder  rtl/control_unit/uop_decoder.sv
|   |       |-- alu_decoder  rtl/control_unit/alu_decoder.sv
|   |       `-- alu_ctrl     rtl/control_unit/alu_ctrl.sv
|   |-- imm_generator    rtl/datapath/imm_generator.sv
|   |-- regfile          rtl/datapath/regfile.sv         (+ WB bypass)
|   `-- mux3, mux2       operand a, operand b
|-- pr_id_ex             rtl/datapath/pr_id_ex.sv
|-- EX                   rtl/execution_units/
|   |-- mux4 x2          forwarding F1, F2
|   |-- alu              alu/alu.sv
|   |-- blu              blu/blu.sv
|   |   |-- branch_comparator  blu/branch_comparator.sv
|   |   |-- branch_logic       blu/branch_logic.sv
|   |   |-- pc_adder x3        (PC + imm, PC + 4, rs1 + imm)
|   |   `-- jalr_mask          blu/jalr_mask.sv
|   |-- lsu              lsu/lsu.sv                      (EX and MEM halves)
|   |   |-- pc_adder           (rs1 + imm)
|   |   |-- store_unit         lsu/store_unit.sv
|   |   `-- load_unit          lsu/load_unit.sv           (used in MEM)
|   `-- mdu              mdu/mdu.sv                      (multiply / divide)
|       `-- divider            mdu/divider.sv
|-- pr_ex_mem            rtl/datapath/pr_ex_mem.sv
|-- MEM
|   |-- shifter          alu/shifter.sv  (shift instructions)
|   `-- mux4             rtl/datapath/mux4.sv            (result mux)
|-- pr_mem_wb            rtl/datapath/pr_mem_wb.sv
`-- hazard_unit          rtl/hazard/hazard_unit.sv
```

IF, ID, EX, MEM and WB are comments in `rv32_core`, not modules.
