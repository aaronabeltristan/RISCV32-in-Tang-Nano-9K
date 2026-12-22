# Shared encodings

Defined as `localparam`s or bit positions in more than one file; they must stay identical.

| Signal | Width | Encoding | Defined in |
|---|---|---|---|
| `a_sel` | 2 | 00 = 0, 01 = rs1, 10 = PC, 11 unused | controller, rv32_core (operand a in ID) |
| `alu_src` | 1 | 0 = rs2, 1 = imm | controller, rv32_core (operand b in ID) |
| `imm_src` | 3 | 000 I, 001 S, 010 B, 011 J, 100 U | controller, imm_generator |
| `unit` | 5 | one-hot: bit 0 alu, 1 blu, 2 lsu, 3 mdu, 4 reserved | uop_decoder, rv32_core |
| `alu_kind` | 2 | 00 ADD, 01 branch compare, 10 decode funct3, 11 unused | uop_decoder, alu_decoder |
| ALU operation code | 4 | 0000 ADD, 0001 SUB, 0010 AND, 0011 OR, 0100 XOR, 0101 SLT, 0110 SLTU, 0111 SLL, 1000 SRL, 1001 SRA | alu_decoder, alu_ctrl |
| `alu_op` | 10 | [0] ARITH, [1] unused, [2] CMP, [3] SLL, [4] SR, [5] SUB, [7:6] logic: 00 none, 01 AND, 10 OR, 11 XOR, [8] unsigned (also BLTU / BGEU), [9] SRA | alu_ctrl, alu |
| `blu_op` | 4 | 0000 none, 0001 JAL, 0010 BEQ, 0011 BNE, 0100 BLT / BLTU, 0101 BGE / BGEU, 1001 JALR | uop_decoder, branch_logic, blu (bit 3) |
| `lsu_op` | 4 | {store, unsigned, size[1:0]} | uop_decoder, lsu, rv32_core (load detection) |
| `result_src` | 2 | 00 ALU, 01 load data, 10 PC + 4, 11 MDU | controller, rv32_core (result mux in MEM) |
| `id_fwd_a`, `id_fwd_b` | 2 | 00 none, 01 1 ahead, 10 2 ahead | hazard_unit, rv32_core |
| `fwd_a`, `fwd_b` | 2 | 00 field, 01 `pr_ex_mem` alu_res, 10 `pr_ex_mem` mdu_res, 11 `pr_mem_wb` result | rv32_core (ID select, EX mux), pr_id_ex |

Unused select value `11` gives `'x` in every `mux3` (don't care).
