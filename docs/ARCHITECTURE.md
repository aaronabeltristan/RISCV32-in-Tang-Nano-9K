# Architecture

How the core changed from version to version. The current core in detail: [PIPELINE.md](PIPELINE.md).

| | 1. Single-cycle | 2. Four stages | 3. Five stages, first | 4. Five stages, 60 MHz | 5. E11 | 6. Current |
|---|---|---|---|---|---|---|
| Commit on `main` | `e71a057` | `8b4d353` | `1834cc1` | `f06f74e` | `bc7aa3a` | `e9bd5a9` and later |
| ISA | RV32I | RV32IM | RV32IM | RV32IM | RV32IM | RV32IM |
| Stages | 1 | IF ID EX MEM | IF ID EX MEM WB | Same | Same | Same |
| Core module | `rv32i_core` | `rv32_core` | `rv32_core` | `rv32_core` | `rv32_core` | `rv32_core` |
| Pipeline registers | - | `pr_if_id`, `pr_id_ex`, `pr_ex_mem` | + `pr_mem_wb` | Same | + second copy of the rs1 / rs2 numbers | Same; hold the final operands and the controls decoded in IF |
| Forwarding applied in | - | ID | ID | EX | EX | End of ID |
| Taken branch | 0 extra cycles | 2 | 2 | 3 | 3 | 3 |
| Load used next | 0 | 1 stall | 1 stall | 1 stall, shifts too | Same | LW 1, byte / halfword 2; shift, SLT, multiply, divide 1 |
| Multiply, cycles in EX | - | 1 | 1 | 2 | 2 | 2 |
| Divide, cycles in EX | - | 3 to 19, radix-4 | Same | 4 to 36, radix-2 | Same | 5 to 37, radix-2 |
| CPI, official tests | 1 | 1.10 | Not recorded | 1.150 | 1.150 | 1.158 |
| Timing | 17.40 MHz | 52.89 MHz | 51.52 MHz | +0.924 / +1.015 / +1.157 ns at 60 MHz | +1.469 / +2.211 / +2.890 ns at 60 MHz | +2.847 / +3.185 / +3.390 ns at 60 MHz, 2.000 ns uncertainty |

- **The M extension came before the fifth stage.** There is no 5-stage version with RV32I only. The last RV32I-only core has 4 stages: commit `051215e`.
- **Timing:** versions 1 to 4 were measured in a test design with memory around the core. Versions 5 and 6 are the core alone. Version 5 was measured with 0.794 ns uncertainty; with the 2.000 ns of version 6 it has -0.430 / +0.275 / +2.109 ns.

## Diagrams

| Version | Diagrams |
|---|---|
| Single-cycle, historical | [core](diagrams/single-cycle/rv32i_core_block_diagram.svg), [datapath](diagrams/single-cycle/datapath_diagram.svg), [control](diagrams/single-cycle/control_unit_diagram.svg) |
| 4-stage, historical | [core](diagrams/four-stage/rv32_core_block_diagram.svg), [every signal](diagrams/four-stage/rv32_core_pipeline_diagram.svg), [datapath](diagrams/four-stage/datapath_diagram.svg), [control](diagrams/four-stage/control_unit_diagram.svg), [divide](diagrams/four-stage/mdu_divide_diagram.svg) |
| 5-stage E11, historical | [core](diagrams/five-stage-e11/rv32_core_block_diagram.svg), [every signal](diagrams/five-stage-e11/rv32_core_pipeline_diagram.svg), [datapath](diagrams/five-stage-e11/datapath_diagram.svg) |
| 5-stage, current | [core](diagrams/five-stage/rv32_core_block_diagram.svg), [every signal](diagrams/five-stage/rv32_core_pipeline_diagram.svg), [what changed](diagrams/five-stage/forwarding_before_after.svg), [datapath](diagrams/five-stage/datapath_diagram.svg), [control](diagrams/five-stage/control_unit_diagram.svg), [load / store](diagrams/five-stage/lsu_diagram.svg), [multiply](diagrams/rv32im/mdu_multiply_diagram.svg), [divide](diagrams/rv32im/mdu_divide_diagram.svg) |
| Memory | [main_memory](diagrams/memory/main_memory_diagram.svg) |
| Interconnect | [data_interconnect](diagrams/bus/data_interconnect_diagram.svg) |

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
| ID | Decode, register file read, final operands with forwarding |
| EX | ALU, branch unit, load / store unit or multiply / divide unit; first half of a shift |
| MEM | Data memory answer, byte select of a load, second half of a shift, branch redirect |
| WB | Loaded data or other result, sign extension, register file write |

## Modules of the current core

```
rv32_core                core/rtl/rv32_core.sv
|-- IF
|   |-- program_counter  rtl/datapath/program_counter.sv
|   |-- pc_adder         rtl/datapath/pc_adder.sv        (PC + 4)
|   `-- mux2             rtl/datapath/mux2.sv            (PC mux)
|-- early_decode         rtl/control_unit/early_decode.sv (IF)
|-- pr_if_id             rtl/datapath/pr_if_id.sv
|-- operand_match        rtl/hazard/operand_match.sv      (compares in IF, flags for ID)
|-- ID
|   |-- control_unit     rtl/control_unit/control_unit.sv
|   |   |-- controller   rtl/control_unit/controller.sv
|   |   `-- uop_decoder  rtl/control_unit/uop_decoder.sv
|   |       |-- alu_decoder  rtl/control_unit/alu_decoder.sv
|   |       `-- alu_ctrl     rtl/control_unit/alu_ctrl.sv
|   |-- imm_generator    rtl/datapath/imm_generator.sv
|   |-- regfile          rtl/datapath/regfile.sv
|   `-- operand_mux x2   rtl/datapath/operand_mux.sv     (operands a, b)
|-- pr_id_ex             rtl/datapath/pr_id_ex.sv
|-- EX                   rtl/execution_units/
|   |-- alu              alu/alu.sv
|   |-- shifter_ex       alu/shifter.sv                  (first half)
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
|   `-- shifter_mem      rtl/execution_units/alu/shifter.sv (second half)
|-- pr_mem_wb            rtl/datapath/pr_mem_wb.sv
`-- hazard_unit          rtl/hazard/hazard_unit.sv
```

IF, ID, EX, MEM and WB are comments in `rv32_core`, not modules.

Outside the core, [memory.md](design/memory.md):

```
main_memory              memory/rtl/main_memory.sv
`-- dpbram x4            memory/rtl/dpbram.sv            (one per byte)
```
