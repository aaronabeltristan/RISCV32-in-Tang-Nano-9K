# Control unit

**Folder:** `core/rtl/control_unit/` | **Status:** Done for RV32IM

![control_unit](../diagrams/five-stage/control_unit_diagram.svg)

| Module | Type | Stage | Role |
|---|---|---|---|
| `control_unit` | wrapper | ID | Decodes one instruction into every control the pipeline needs |
| `controller` | combinational | ID | Opcode -> operand and write-back controls |
| `uop_decoder` | combinational | ID | Instruction -> micro-op: which execution unit runs it, and that unit's operation |
| `alu_decoder` | combinational | ID (inside `uop_decoder`) | `alu_kind` + funct fields -> 4-bit ALU operation code |
| `alu_ctrl` | combinational | ID (inside `uop_decoder`) | ALU operation code -> 10-bit `alu_op` (the ALU needs no further decoding) |

The controls are decoded in ID and travel to EX, MEM and WB in the pipeline registers. The branch decision (`branch_logic`) needs the comparator flags, which exist only in EX, so it sits in the blu ([datapath.md](datapath.md#blu)).

## control_unit

| Port | Dir | Width | Description | Used in |
|---|---|---|---|---|
| `instruction` | in | 32 | Instruction in ID | ID |
| `reg_write` | out | 1 | Write rd | WB |
| `imm_src` | out | 3 | Immediate format: 000 I, 001 S, 010 B, 011 J, 100 U | not used, see below |
| `alu_src` | out | 1 | Operand b: 0 rs2, 1 imm | not used |
| `a_src` | out | 2 | Operand a: 00 zero, 01 rs1, 10 PC | not used |
| `result_src` | out | 2 | 00 ALU, 01 load, 10 PC + 4, 11 MDU | EX: only 10 is used, to keep the link value; the other results are chosen by `unit` |
| `unit` | out | 5 | One-hot execution unit: bit 0 alu, 1 blu, 2 lsu, 3 mdu, 4 reserved (always 0); 00000 = none | EX |
| `alu_op` | out | 10 | Decoded ALU control | EX |
| `blu_op` | out | 4 | Branch / jump operation (see [uop_decoder](#uop_decoder)) | EX |
| `lsu_op` | out | 4 | `{store, unsigned, size[1:0]}`; `[2:0]` = funct3 | EX, MEM |
| `mdu_op` | out | 3 | funct3 of the M instruction | EX |

**Early decode:** `early_decode` (IF) decodes the immediate format and the operand kinds from the same opcodes one stage earlier, so they are ready when ID starts. The core uses those; the three outputs above stay for reference and must agree with them.

Fields used: `opcode = [6:0]`, `funct3 = [14:12]`, `funct7[5] = [30]`, `funct7[0] = [25]` (M extension).

## controller

Decodes the opcode, plus instruction[25] for R-type (M extension).

| Opcode | Value | reg_write | imm_src | alu_src (b) | a_src (a) | result_src |
|---|---|---|---|---|---|---|
| R | 0110011 | 1 | - | rs2 | rs1 | ALU |
| R, M (instruction[25] = 1) | 0110011 | 1 | - | rs2 | rs1 | MDU |
| I-ALU | 0010011 | 1 | I | imm | rs1 | ALU |
| LOAD | 0000011 | 1 | I | imm | rs1 | load |
| STORE | 0100011 | 0 | S | rs2 | rs1 | - |
| BRANCH | 1100011 | 0 | B | rs2 | rs1 | - |
| JAL | 1101111 | 1 | J | - | - | PC + 4 |
| JALR | 1100111 | 1 | I | imm | rs1 | PC + 4 |
| LUI | 0110111 | 1 | U | imm | zero | ALU |
| AUIPC | 0010111 | 1 | U | imm | PC | ALU |
| other | FENCE, SYSTEM, invalid | 0 | I | rs2 | zero | ALU |

- Every output gets a default before the `case`: no latches, and unknown opcodes do nothing.
- STORE puts rs2 in b (store data). LOAD and JALR put imm in b; the lsu and blu adders take imm from its own field.
- BRANCH and JAL set `imm_src` for the blu's PC + imm adder.
- funct3 / funct7 validity is not checked.

## uop_decoder

| Opcode | unit | blu_op | alu_kind |
|---|---|---|---|
| R (instruction[25] = 0), I-ALU | alu | 0 | funct |
| R (instruction[25] = 1) | mdu | 0 | funct (ALU result unused) |
| LUI, AUIPC | alu | 0 | ADD |
| LOAD, STORE | lsu | 0 | ADD (ALU result unused) |
| BRANCH | blu | by funct3 | branch (ALU result unused, its subtraction is used) |
| JAL | blu | 0001 | ADD (unused) |
| JALR | blu | 1001 | ADD (unused) |
| FENCE, SYSTEM, invalid | none | 0 | ADD |

| blu_op | 0000 | 0001 | 0010 | 0011 | 0100 | 0101 | 1001 |
|---|---|---|---|---|---|---|---|
| Operation | none | JAL | BEQ | BNE | BLT, BLTU | BGE, BGEU | JALR |

- `blu_op` bit 2 picks less-than, bit 1 equality, bit 0 inverts the condition, bit 3 picks the JALR target, so the blu decides `taken` without decoding funct3 in EX. Signed or unsigned less-than is chosen by `alu_op[8]`. A branch with a reserved funct3 (010, 011) gets 0000 and is never taken.
- `lsu_op = {opcode == STORE, funct3}`; `mdu_op = funct3`. Both are only used when their unit bit is set.
- The ALU operation is decoded for every opcode; its result is only used when `unit` = alu.

## alu_decoder

| alu_kind | Condition | ALU operation | Instructions |
|---|---|---|---|
| 00 ADD | - | ADD | LUI, AUIPC (and loads, stores, jumps, where the result is unused) |
| 01 branch | funct3[2:1] = 00 / 10 / 11 | SUB / SLT / SLTU | Branches: the result is unused; SLT / SLTU choose the signed or unsigned less-than flag the blu reads |
| 10 funct | funct3 = 000 | `op_5 & funct7_5` ? SUB : ADD | ADD, SUB, ADDI |
| 10 funct | 001 | SLL | SLL, SLLI |
| 10 funct | 010 | SLT | SLT, SLTI |
| 10 funct | 011 | SLTU | SLTU, SLTIU |
| 10 funct | 100 | XOR | XOR, XORI |
| 10 funct | 101 | `funct7_5` ? SRA : SRL | SRL, SRA, SRLI, SRAI |
| 10 funct | 110 | OR | OR, ORI |
| 10 funct | 111 | AND | AND, ANDI |

**Why SUB needs `op_5`:** ADDI has no funct7; bit 30 belongs to its immediate (`addi x1, x0, -1` has bit 30 = 1). Shift-immediates do carry funct7 in bits [31:25], so SRA / SRAI use bit 30 alone.

## alu_ctrl

Turns the 4-bit ALU operation code into the 10-bit `alu_op` bundle in ID, so the ALU does not decode in EX: each result group has its own enable. Bit [1] is unused (0).

| Code | Operation | alu_op bits set |
|---|---|---|
| 0000 | ADD | [0] ARITH |
| 0001 | SUB | [0] ARITH, [5] SUB |
| 0010 | AND | [7:6] = 01 |
| 0011 | OR | [7:6] = 10 |
| 0100 | XOR | [7:6] = 11 |
| 0101 | SLT | [2] CMP |
| 0110 | SLTU | [2] CMP, [8] UNSIGNED |
| 0111 | SLL | [3] SLL |
| 1000 | SRL | [4] SR |
| 1001 | SRA | [4] SR, [9] SRA |
| other | - | none (ALU result 0) |
