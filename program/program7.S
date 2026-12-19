# program7: core integrity test for the 4-stage pipeline
#
# Self-checking. Every check puts its number in x31, computes a value and
# branches to "fail" when the value is wrong. A taken branch or jump has two
# wrong-path instructions behind it; where they matter they are
# "addi x28, x28, 1" (counts wrong-path instructions that ran, must stay 0)
# or "j fail".
#
# Result
#   pass: x30 = 1, x29 = 0, x31 = 85 (last check), x28 = 0,
#         data word 0x3FC = 0x600DC0DE, loops at pass_loop
#   fail: x29 = number of the failing check, x30 = 0, loops at fail_loop
#
# Covers
#   1-3    branch sanity (the checks rely on beq / bne)
#   4-27   every R-type and I-type ALU operation, edge values
#   28-30  LUI, AUIPC, x0 stays 0
#   31-38  forwarding: EX, MEM, register file, EX over MEM, both operands,
#          into a branch
#   39-45  JAL / JALR link and target (offset, odd target, rd = rs1),
#          wrong-path branches flushed, backward loop
#   46-55  all six branches, taken and not taken, signed vs unsigned
#   56-61  loads and stores of every size and lane, sign / zero extension
#   62-75  load-use stalls (rs1, rs2, both, store data, store address,
#          load address, branch, JALR), load data forwarded from MEM,
#          load into x0, EX over MEM priority after a load
#   76-78  JAL / JALR link read by the very next instruction at the target
#   79-83  immediate bits that look like a register (addi, lui, auipc, lw):
#          no false forwarding into imm / PC / 0; a false load-use stall
#          only costs a cycle
#   84-85  wrong-path counter, x0
#
# Registers: x4 data base 0x200, x8 = 0x8000_0000, x9 = 1, x10 = -1,
# x1-x3, x5-x7 scratch. Data memory 0x200-0x21F and 0x3FC (RAM, 256 words).

    .text
    .globl _start
_start:
    li    x28, 0
    li    x29, 0
    li    x30, 0
    li    x31, 0
    li    x4, 0x200

# ---------- 1-3: branch sanity ----------
    li    x31, 1
    beq   x0, x0, t1
    addi  x28, x28, 1
    addi  x28, x28, 1
    j     fail
t1: li    x31, 2
    bne   x0, x0, fail
    li    x31, 3
    li    x1, 1
    bne   x1, x0, t3          # x1 forwarded from EX
    j     fail
    j     fail
    j     fail
t3:

# ---------- 4-17: R-type (x5 = -8, x6 = 3) ----------
    li    x5, -8
    li    x6, 3
    li    x31, 4
    add   x1, x5, x6
    li    x2, -5
    bne   x1, x2, fail
    li    x31, 5
    sub   x1, x5, x6
    li    x2, -11
    bne   x1, x2, fail
    li    x31, 6
    and   x1, x5, x6
    bne   x1, x0, fail
    li    x31, 7
    or    x1, x5, x6
    li    x2, -5
    bne   x1, x2, fail
    li    x31, 8
    xor   x1, x5, x6
    li    x2, -5
    bne   x1, x2, fail
    li    x31, 9
    sll   x1, x6, x6
    li    x2, 24
    bne   x1, x2, fail
    li    x31, 10
    srl   x1, x5, x6
    li    x2, 0x1FFFFFFF
    bne   x1, x2, fail
    li    x31, 11
    sra   x1, x5, x6
    li    x2, -1
    bne   x1, x2, fail
    li    x31, 12
    slt   x1, x5, x6
    li    x2, 1
    bne   x1, x2, fail
    li    x31, 13
    sltu  x1, x5, x6
    bne   x1, x0, fail
    li    x31, 14
    li    x7, 33              # shift amount uses bits [4:0] only: 33 -> 1
    sll   x1, x6, x7
    li    x2, 6
    bne   x1, x2, fail
    li    x8, 0x80000000
    li    x9, 1
    li    x10, -1
    li    x31, 15
    sub   x1, x8, x9          # wraps to 0x7FFFFFFF
    li    x2, 0x7FFFFFFF
    bne   x1, x2, fail
    li    x31, 16
    slt   x1, x8, x9          # signed: min < 1
    li    x2, 1
    bne   x1, x2, fail
    li    x31, 17
    sltu  x1, x8, x9          # unsigned: 0x80000000 > 1
    bne   x1, x0, fail

# ---------- 18-27: I-type ----------
    li    x31, 18
    addi  x1, x5, -1
    li    x2, -9
    bne   x1, x2, fail
    li    x31, 19
    andi  x1, x5, 0x0F
    li    x2, 8
    bne   x1, x2, fail
    li    x31, 20
    ori   x1, x6, -16
    li    x2, -13
    bne   x1, x2, fail
    li    x31, 21
    xori  x1, x5, -1
    li    x2, 7
    bne   x1, x2, fail
    li    x31, 22
    slti  x1, x5, -7
    li    x2, 1
    bne   x1, x2, fail
    li    x31, 23
    sltiu x1, x6, -1          # 3 < 0xFFFFFFFF
    li    x2, 1
    bne   x1, x2, fail
    li    x31, 24
    slli  x1, x6, 31
    bne   x1, x8, fail
    li    x31, 25
    srli  x1, x5, 31
    li    x2, 1
    bne   x1, x2, fail
    li    x31, 26
    srai  x1, x5, 1
    li    x2, -4
    bne   x1, x2, fail
    li    x31, 27
    srli  x1, x5, 0
    bne   x1, x5, fail

# ---------- 28-30: LUI, AUIPC, x0 ----------
    li    x31, 28
    lui   x1, 0xABCDE
    li    x2, 0xABCDE000
    bne   x1, x2, fail
    li    x31, 29
    jal   x2, t29             # x2 = address of t29
t29: auipc x1, 0              # x1 = address of t29
    bne   x1, x2, fail
    li    x31, 30
    addi  x0, x0, 5
    add   x1, x0, x0
    bne   x1, x0, fail

# ---------- 31-38: forwarding ----------
    li    x31, 31             # EX -> ID, both operands
    addi  x1, x0, 5
    add   x2, x1, x1
    li    x3, 10
    bne   x2, x3, fail
    li    x31, 32             # MEM -> ID
    addi  x1, x0, 6
    nop
    add   x2, x1, x1
    li    x3, 12
    bne   x2, x3, fail
    li    x31, 33             # register file (written the cycle before)
    addi  x1, x0, 7
    nop
    nop
    add   x2, x1, x1
    li    x3, 14
    bne   x2, x3, fail
    li    x31, 34             # EX wins over MEM for the same register
    addi  x1, x0, 1
    addi  x1, x0, 2
    add   x2, x1, x1
    li    x3, 4
    bne   x2, x3, fail
    li    x31, 35             # rs1 from MEM, rs2 from EX
    addi  x1, x0, 3
    addi  x3, x0, 4
    sub   x2, x1, x3
    li    x3, -1
    bne   x2, x3, fail
    li    x31, 36             # chain
    addi  x1, x0, 1
    add   x1, x1, x1
    add   x1, x1, x1
    add   x1, x1, x1
    li    x2, 8
    bne   x1, x2, fail
    li    x31, 37             # EX -> branch
    li    x2, 9
    addi  x1, x0, 9
    beq   x1, x2, t37
    addi  x28, x28, 1
    addi  x28, x28, 1
    j     fail
t37:
    li    x31, 38             # MEM -> branch
    addi  x1, x0, 9
    nop
    beq   x1, x2, t38
    addi  x28, x28, 1
    addi  x28, x28, 1
    j     fail
t38:

# ---------- 39-45: jumps, flushes, loop ----------
    li    x31, 39             # JAL link
    jal   x1, t39
r39: addi x28, x28, 1
    addi  x28, x28, 1
    j     fail
t39: la   x3, r39
    bne   x1, x3, fail
    li    x31, 40             # JALR link and target
    la    x5, t40
    jalr  x1, 0(x5)
r40: addi x28, x28, 1
    addi  x28, x28, 1
    j     fail
t40: la   x3, r40
    bne   x1, x3, fail
    li    x31, 41             # JALR odd target: bit 0 cleared
    la    x5, t41
    addi  x5, x5, 1
    jalr  x0, 0(x5)
    addi  x28, x28, 1
    addi  x28, x28, 1
    j     fail
t41: jal  x3, t41b            # link = PC + 4: odd if bit 0 was not cleared
t41b: andi x3, x3, 3
    bne   x3, x0, fail
    li    x31, 42             # JALR with offset
    la    x5, t42
    addi  x5, x5, -8
    jalr  x0, 8(x5)
    addi  x28, x28, 1
    addi  x28, x28, 1
    j     fail
t42:
    li    x31, 43             # JALR rd = rs1: target uses the old value
    la    x1, t43
    jalr  x1, 0(x1)
r43: addi x28, x28, 1
    addi  x28, x28, 1
    j     fail
t43: la   x3, r43
    bne   x1, x3, fail
    li    x31, 44             # taken branches on the wrong path must not run
    beq   x0, x0, t44
    beq   x0, x0, fail
    jal   x0, fail
    j     fail
t44:
    li    x31, 45             # backward loop: 5 + 4 + 3 + 2 + 1
    li    x1, 5
    li    x2, 0
l45: add  x2, x2, x1
    addi  x1, x1, -1
    bne   x1, x0, l45
    li    x3, 15
    bne   x2, x3, fail

# ---------- 46-55: branches (x8 = 0x80000000, x9 = 1, x10 = -1) ----------
    li    x31, 46
    blt   x8, x9, t46
    j     fail
    j     fail
    j     fail
t46: li   x31, 47
    bge   x9, x8, t47
    j     fail
    j     fail
    j     fail
t47: li   x31, 48
    bltu  x9, x8, t48
    j     fail
    j     fail
    j     fail
t48: li   x31, 49
    bgeu  x10, x9, t49
    j     fail
    j     fail
    j     fail
t49: li   x31, 50
    blt   x9, x8, fail
    li    x31, 51
    bltu  x8, x9, fail
    li    x31, 52
    bge   x8, x9, fail
    li    x31, 53
    bgeu  x9, x10, fail
    li    x31, 54
    beq   x9, x10, fail
    li    x31, 55
    bne   x9, x9, fail

# ---------- 56-61: loads and stores ----------
    li    x31, 56             # store data from EX, load right after the store
    li    x1, 0x12345678
    sw    x1, 0(x4)
    lw    x2, 0(x4)
    bne   x1, x2, fail
    li    x31, 57
    lb    x2, 1(x4)
    li    x3, 0x56
    bne   x2, x3, fail
    lbu   x2, 3(x4)
    li    x3, 0x12
    bne   x2, x3, fail
    lh    x2, 2(x4)
    li    x3, 0x1234
    bne   x2, x3, fail
    li    x31, 58             # sign and zero extension
    li    x1, 0xF0E1D2C3
    sw    x1, 4(x4)
    lb    x2, 4(x4)
    li    x3, 0xFFFFFFC3
    bne   x2, x3, fail
    lbu   x2, 4(x4)
    li    x3, 0xC3
    bne   x2, x3, fail
    lb    x2, 7(x4)
    li    x3, 0xFFFFFFF0
    bne   x2, x3, fail
    li    x31, 59
    lh    x2, 4(x4)
    li    x3, 0xFFFFD2C3
    bne   x2, x3, fail
    lhu   x2, 6(x4)
    li    x3, 0xF0E1
    bne   x2, x3, fail
    lh    x2, 6(x4)
    li    x3, 0xFFFFF0E1
    bne   x2, x3, fail
    li    x31, 60             # sb into each lane
    sw    x0, 8(x4)
    li    x1, 0xAA
    sb    x1, 8(x4)
    li    x1, 0xBB
    sb    x1, 9(x4)
    li    x1, 0xCC
    sb    x1, 10(x4)
    li    x1, 0xDD
    sb    x1, 11(x4)
    lw    x2, 8(x4)
    li    x3, 0xDDCCBBAA
    bne   x2, x3, fail
    li    x31, 61             # sh into the upper half
    li    x1, 0x5566
    sh    x1, 10(x4)
    lw    x2, 8(x4)
    li    x3, 0x5566BBAA
    bne   x2, x3, fail

# ---------- 62-75: load-use and load forwarding (word 0x200 = 0x12345678) ----------
    li    x31, 62             # rs1
    lw    x1, 0(x4)
    add   x2, x1, x0
    li    x3, 0x12345678
    bne   x2, x3, fail
    li    x31, 63             # rs2 only
    lw    x1, 0(x4)
    sub   x2, x0, x1
    li    x3, 0xEDCBA988
    bne   x2, x3, fail
    li    x31, 64             # both operands
    lw    x1, 0(x4)
    add   x2, x1, x1
    li    x3, 0x2468ACF0
    bne   x2, x3, fail
    li    x31, 65             # load -> store data
    lw    x1, 0(x4)
    sw    x1, 12(x4)
    lw    x2, 12(x4)
    li    x3, 0x12345678
    bne   x2, x3, fail
    li    x31, 66             # load -> store address
    li    x1, 0x210
    sw    x1, 16(x4)
    li    x6, 0x77
    lw    x5, 16(x4)
    sw    x6, 4(x5)           # 0x214
    lw    x2, 20(x4)
    bne   x2, x6, fail
    li    x31, 67             # load -> load address
    lw    x5, 16(x4)
    lw    x2, -16(x5)         # 0x200
    li    x3, 0x12345678
    bne   x2, x3, fail
    li    x31, 68             # load data from MEM (one instruction between)
    lw    x1, 0(x4)
    nop
    add   x2, x1, x0
    bne   x2, x3, fail
    li    x31, 69             # load data from the register file
    lw    x1, 0(x4)
    nop
    nop
    add   x2, x1, x0
    bne   x2, x3, fail
    li    x31, 70             # load into x0: no write, no stall needed
    lw    x0, 0(x4)
    add   x2, x0, x0
    bne   x2, x0, fail
    li    x31, 71             # load -> branch
    lw    x1, 0(x4)
    beq   x1, x3, t71
    addi  x28, x28, 1
    addi  x28, x28, 1
    j     fail
t71:
    li    x31, 72             # load -> JALR
    la    x1, t72
    sw    x1, 24(x4)
    lw    x5, 24(x4)
    jalr  x0, 0(x5)
    addi  x28, x28, 1
    addi  x28, x28, 1
    j     fail
t72:
    li    x31, 73             # EX wins over a load in MEM
    lw    x1, 0(x4)
    addi  x1, x0, 5
    add   x2, x1, x0
    li    x3, 5
    bne   x2, x3, fail
    li    x31, 74             # sb then lbu right after
    li    x1, 0x5A
    sb    x1, 28(x4)
    lbu   x2, 28(x4)
    bne   x1, x2, fail
    li    x31, 75             # two loads back to back, then use both
    lw    x1, 0(x4)
    lw    x2, 12(x4)
    sub   x5, x1, x2
    bne   x5, x0, fail

# ---------- 76-83: link values and false forwarding / stalls ----------
    li    x31, 76             # JAL: target reads the link at once (from MEM)
    jal   x1, t76
r76: addi x28, x28, 1
    addi  x28, x28, 1
    j     fail
t76: addi x2, x1, 0
    la    x3, r76
    bne   x2, x3, fail
    li    x31, 77             # JAL to the next instruction, link read at once
    jal   x1, t77
t77: addi x2, x1, 0
    la    x3, t77
    bne   x2, x3, fail
    li    x31, 78             # JALR: target reads the link at once
    la    x5, t78
    jalr  x1, 0(x5)
r78: addi x28, x28, 1
    addi  x28, x28, 1
    j     fail
t78: add  x2, x1, x0
    la    x3, r78
    bne   x2, x3, fail
    li    x31, 79             # addi: imm bits [24:20] = 5 = rd of the previous instruction
    addi  x5, x0, 1
    addi  x6, x0, 5           # B must stay the immediate 5, not x5
    addi  x3, x0, 10          # expected 5, built from bits that match no register here
    srli  x3, x3, 1
    bne   x6, x3, fail
    li    x31, 80             # lui: bits [19:15] = 7 = rd of the previous instruction
    addi  x7, x0, 99
    lui   x8, 0x38            # A must stay 0, not x7
    addi  x3, x0, 0x38        # expected 0x38000, built without another lui
    slli  x3, x3, 12
    bne   x8, x3, fail
    li    x31, 81             # auipc: bits [19:15] = 9 = rd of the previous instruction
    addi  x9, x0, 77
    auipc x10, 0x48           # A must stay PC, not x9
    auipc x11, 0              # x11 = PC of this instruction = (PC of the auipc above) + 4
    sub   x2, x10, x11
    li    x3, 0x47FFC         # 0x48000 - 4
    bne   x2, x3, fail
    li    x31, 82             # lw: offset bits [24:20] = 20 = rd of the previous instruction
    addi  x20, x0, 1234
    lw    x15, 20(x4)         # address 0x214 (0x77 from check 66), not x4 + x20
    li    x3, 0x77
    bne   x15, x3, fail
    li    x31, 83             # load then addi whose imm bits match its rd (false stall)
    lw    x5, 0(x4)
    addi  x6, x0, 5           # bits [24:20] = 5: stalls one cycle, result unchanged
    li    x3, 5
    bne   x6, x3, fail
    li    x3, 0x12345678
    bne   x5, x3, fail

# ---------- 84-85: final checks ----------
    li    x31, 84
    bne   x28, x0, fail       # no wrong-path instruction ran
    li    x31, 85
    bne   x0, x0, fail

pass:
    li    x1, 0x600DC0DE
    sw    x1, 0x1FC(x4)       # 0x3FC
    li    x30, 1
pass_loop:
    j     pass_loop

fail:
    mv    x29, x31
    li    x30, 0
fail_loop:
    j     fail_loop
