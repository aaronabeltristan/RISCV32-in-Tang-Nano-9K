# ISA support

Unprivileged RV32I and M, little-endian, 32 registers, no compressed instructions.

## RV32I

| Group | Instructions | Status |
|---|---|---|
| Register-register | ADD SUB AND OR XOR SLT SLTU SLL SRL SRA | Implemented |
| Register-immediate | ADDI ANDI ORI XORI SLTI SLTIU SLLI SRLI SRAI | Implemented |
| Loads | LB LH LW LBU LHU | Implemented, aligned addresses only |
| Stores | SB SH SW | Implemented, aligned addresses only |
| Branches | BEQ BNE BLT BGE BLTU BGEU | Implemented |
| Jumps, upper immediate | JAL JALR LUI AUIPC | Implemented |
| FENCE | FENCE | No operation; correct here, there is no cache or write buffer |
| System | ECALL EBREAK | **Not implemented:** they do nothing instead of trapping |

37 of the 40 instructions are complete, and FENCE as a no-operation.

## RV32M

| Group | Instructions | Cycles in EX |
|---|---|---|
| Multiply | MUL MULH MULHSU MULHU | 2 |
| Divide | DIV DIVU REM REMU | 4 for x / 0 or \|rs1\| < \|rs2\|, else 12, 20, 28 or 36 |

Divide by zero and -2^31 / -1 give the results the specification requires, without a trap.

## Not supported

- FENCE.I, CSR instructions, MRET, interrupts, privilege modes.
- Misaligned loads and stores: the access goes to the aligned location, with no exception.
- Compressed, atomic, floating-point and vector instructions.
- Invalid encodings are not detected; funct7 is not checked.

## Evidence

The official rv32ui tests cover RV32I (40/40; `fence_i`, `ld_st` and `ma_data` are left out). No official rv32um tests are used: M is tested by `mdu_mul_tb`, `mdu_div_tb` and `rv32_core_tb` TEST 8.
