# program8: M extension test (multiply and divide) for the 4-stage pipeline
#
# Self-checking, same conventions as program7: every check puts its number in
# x31, computes a value and branches to "fail" when the value is wrong.
# Assemble with the M extension: .\rv32_assembler.ps1 program\program8.S
# (the script uses -march=rv32im).
#
# Result
#   pass: x30 = 1, x29 = 0, x31 = 129 (last check),
#         data word 0x3FC = 0x600DC0DE, loops at pass_loop
#   fail: x29 = number of the failing check, x30 = 0, loops at fail_loop
#
# Covers
#   1-36  MUL, MULH, MULHSU, MULHU on 9 operand pairs
#   37-92  DIV, DIVU, REM, REMU on 14 operand pairs (x / 0, -2^31 / -1, mixed signs)
#   93     MUL result used by the next instruction (rs1): 1-cycle stall
#   94     MUL result used as rs2 right away
#   95     MUL result used as both operands
#   96     branch on a MUL result right away
#   97     MUL result as store data right away
#   98     MUL result as store address right away (0x40 * 8 = 0x200)
#   99     MUL uses the previous MUL's result
#   100    one instruction between: MEM forwarding, no stall
#   101    two instructions between: register file
#   102    MUL operands forwarded from EX
#   103    load-use into a MUL (42 * 7)
#   104    MUL into x0 writes nothing
#   105    MUL with rd = rs1
#   106    wrong-path MULs after a taken branch write nothing
#   107    MUL and MULH back to back (7 * -3)
#   108    DIV result used by the next instruction (rs1)
#   109    DIV result used as rs2 right away
#   110    branch on a DIV result right away
#   111    DIV result as store data right away
#   112    DIV operands forwarded from EX
#   113    DIV operand forwarded from MEM
#   114    load-use into a DIV (-90 / 9)
#   115    MUL result into a DIV right away ((6 * 7) / 5)
#   116    DIV result into a MUL right away ((100 / 7) * 3)
#   117    DIV uses the previous DIV's result (1000 / 10 / 10)
#   118    DIV and REM back to back on the same operands (-100 / 7)
#   119    DIV into x0 writes nothing
#   120    DIV with rd = rs1
#   121    early case (x / 0) used right away
#   122    early case (|rs1| < |rs2|) used right away
#   123    longest divide (16 iterations) used right away
#   124    value written by the instruction ahead of the DIV, read after it
#   125    load ahead of the DIV, its value read after it
#   126    JAL right after a DIV: link and result both correct
#   127    wrong-path DIVs after a taken branch write nothing
#   128    DIV in a loop: 1000 halved 4 times = 62
#   129    x0 still 0
#
# Expected values were computed with Python from the RISC-V definitions
# (64-bit products; quotients rounded toward zero, remainder with the sign of
# rs1, x / 0 = -1 and remainder rs1, -2^31 / -1 = -2^31 and remainder 0).
# Registers: x4 data base 0x200; x1, x2 operands; x3 expected; x5-x8, x12,
# x20 scratch.

    .text
    .globl _start
_start:
    li    x29, 0
    li    x30, 0
    li    x31, 0
    li    x4, 0x200

# ---------- MUL, MULH, MULHSU, MULHU on 9 operand pairs ----------
    li    x1, 7
    li    x2, -3
    li    x31, 1
    mul    x5, x1, x2
    li    x3, -21
    bne   x5, x3, fail
    li    x31, 2
    mulh   x5, x1, x2
    li    x3, -1
    bne   x5, x3, fail
    li    x31, 3
    mulhsu x5, x1, x2
    li    x3, 6
    bne   x5, x3, fail
    li    x31, 4
    mulhu  x5, x1, x2
    li    x3, 6
    bne   x5, x3, fail
    li    x1, -3
    li    x2, 7
    li    x31, 5
    mul    x5, x1, x2
    li    x3, -21
    bne   x5, x3, fail
    li    x31, 6
    mulh   x5, x1, x2
    li    x3, -1
    bne   x5, x3, fail
    li    x31, 7
    mulhsu x5, x1, x2
    li    x3, -1
    bne   x5, x3, fail
    li    x31, 8
    mulhu  x5, x1, x2
    li    x3, 6
    bne   x5, x3, fail
    li    x1, 0x80000000
    li    x2, 0x80000000
    li    x31, 9
    mul    x5, x1, x2
    li    x3, 0
    bne   x5, x3, fail
    li    x31, 10
    mulh   x5, x1, x2
    li    x3, 0x40000000
    bne   x5, x3, fail
    li    x31, 11
    mulhsu x5, x1, x2
    li    x3, 0xC0000000
    bne   x5, x3, fail
    li    x31, 12
    mulhu  x5, x1, x2
    li    x3, 0x40000000
    bne   x5, x3, fail
    li    x1, -1
    li    x2, -1
    li    x31, 13
    mul    x5, x1, x2
    li    x3, 1
    bne   x5, x3, fail
    li    x31, 14
    mulh   x5, x1, x2
    li    x3, 0
    bne   x5, x3, fail
    li    x31, 15
    mulhsu x5, x1, x2
    li    x3, -1
    bne   x5, x3, fail
    li    x31, 16
    mulhu  x5, x1, x2
    li    x3, -2
    bne   x5, x3, fail
    li    x1, 0x7FFFFFFF
    li    x2, 0x7FFFFFFF
    li    x31, 17
    mul    x5, x1, x2
    li    x3, 1
    bne   x5, x3, fail
    li    x31, 18
    mulh   x5, x1, x2
    li    x3, 0x3FFFFFFF
    bne   x5, x3, fail
    li    x31, 19
    mulhsu x5, x1, x2
    li    x3, 0x3FFFFFFF
    bne   x5, x3, fail
    li    x31, 20
    mulhu  x5, x1, x2
    li    x3, 0x3FFFFFFF
    bne   x5, x3, fail
    li    x1, 0x12345678
    li    x2, 0x9ABCDEF0
    li    x31, 21
    mul    x5, x1, x2
    li    x3, 0x242D2080
    bne   x5, x3, fail
    li    x31, 22
    mulh   x5, x1, x2
    li    x3, 0xF8CC93D6
    bne   x5, x3, fail
    li    x31, 23
    mulhsu x5, x1, x2
    li    x3, 0x0B00EA4E
    bne   x5, x3, fail
    li    x31, 24
    mulhu  x5, x1, x2
    li    x3, 0x0B00EA4E
    bne   x5, x3, fail
    li    x1, 0x80000000
    li    x2, -1
    li    x31, 25
    mul    x5, x1, x2
    li    x3, 0x80000000
    bne   x5, x3, fail
    li    x31, 26
    mulh   x5, x1, x2
    li    x3, 0
    bne   x5, x3, fail
    li    x31, 27
    mulhsu x5, x1, x2
    li    x3, 0x80000000
    bne   x5, x3, fail
    li    x31, 28
    mulhu  x5, x1, x2
    li    x3, 0x7FFFFFFF
    bne   x5, x3, fail
    li    x1, -1
    li    x2, 0x80000000
    li    x31, 29
    mul    x5, x1, x2
    li    x3, 0x80000000
    bne   x5, x3, fail
    li    x31, 30
    mulh   x5, x1, x2
    li    x3, 0
    bne   x5, x3, fail
    li    x31, 31
    mulhsu x5, x1, x2
    li    x3, -1
    bne   x5, x3, fail
    li    x31, 32
    mulhu  x5, x1, x2
    li    x3, 0x7FFFFFFF
    bne   x5, x3, fail
    li    x1, 0
    li    x2, 0xDEADBEEF
    li    x31, 33
    mul    x5, x1, x2
    li    x3, 0
    bne   x5, x3, fail
    li    x31, 34
    mulh   x5, x1, x2
    li    x3, 0
    bne   x5, x3, fail
    li    x31, 35
    mulhsu x5, x1, x2
    li    x3, 0
    bne   x5, x3, fail
    li    x31, 36
    mulhu  x5, x1, x2
    li    x3, 0
    bne   x5, x3, fail

# ---------- DIV, DIVU, REM, REMU on 14 operand pairs (x / 0, -2^31 / -1, mixed signs) ----------
    li    x1, 7
    li    x2, 2
    li    x31, 37
    div    x5, x1, x2
    li    x3, 3
    bne   x5, x3, fail
    li    x31, 38
    divu   x5, x1, x2
    li    x3, 3
    bne   x5, x3, fail
    li    x31, 39
    rem    x5, x1, x2
    li    x3, 1
    bne   x5, x3, fail
    li    x31, 40
    remu   x5, x1, x2
    li    x3, 1
    bne   x5, x3, fail
    li    x1, -7
    li    x2, 2
    li    x31, 41
    div    x5, x1, x2
    li    x3, -3
    bne   x5, x3, fail
    li    x31, 42
    divu   x5, x1, x2
    li    x3, 0x7FFFFFFC
    bne   x5, x3, fail
    li    x31, 43
    rem    x5, x1, x2
    li    x3, -1
    bne   x5, x3, fail
    li    x31, 44
    remu   x5, x1, x2
    li    x3, 1
    bne   x5, x3, fail
    li    x1, 7
    li    x2, -2
    li    x31, 45
    div    x5, x1, x2
    li    x3, -3
    bne   x5, x3, fail
    li    x31, 46
    divu   x5, x1, x2
    li    x3, 0
    bne   x5, x3, fail
    li    x31, 47
    rem    x5, x1, x2
    li    x3, 1
    bne   x5, x3, fail
    li    x31, 48
    remu   x5, x1, x2
    li    x3, 7
    bne   x5, x3, fail
    li    x1, -7
    li    x2, -2
    li    x31, 49
    div    x5, x1, x2
    li    x3, 3
    bne   x5, x3, fail
    li    x31, 50
    divu   x5, x1, x2
    li    x3, 0
    bne   x5, x3, fail
    li    x31, 51
    rem    x5, x1, x2
    li    x3, -1
    bne   x5, x3, fail
    li    x31, 52
    remu   x5, x1, x2
    li    x3, -7
    bne   x5, x3, fail
    li    x1, -1000
    li    x2, 7
    li    x31, 53
    div    x5, x1, x2
    li    x3, -142
    bne   x5, x3, fail
    li    x31, 54
    divu   x5, x1, x2
    li    x3, 0x24924895
    bne   x5, x3, fail
    li    x31, 55
    rem    x5, x1, x2
    li    x3, -6
    bne   x5, x3, fail
    li    x31, 56
    remu   x5, x1, x2
    li    x3, 5
    bne   x5, x3, fail
    li    x1, 0x80000000
    li    x2, -1
    li    x31, 57
    div    x5, x1, x2
    li    x3, 0x80000000
    bne   x5, x3, fail
    li    x31, 58
    divu   x5, x1, x2
    li    x3, 0
    bne   x5, x3, fail
    li    x31, 59
    rem    x5, x1, x2
    li    x3, 0
    bne   x5, x3, fail
    li    x31, 60
    remu   x5, x1, x2
    li    x3, 0x80000000
    bne   x5, x3, fail
    li    x1, 0x80000000
    li    x2, 1
    li    x31, 61
    div    x5, x1, x2
    li    x3, 0x80000000
    bne   x5, x3, fail
    li    x31, 62
    divu   x5, x1, x2
    li    x3, 0x80000000
    bne   x5, x3, fail
    li    x31, 63
    rem    x5, x1, x2
    li    x3, 0
    bne   x5, x3, fail
    li    x31, 64
    remu   x5, x1, x2
    li    x3, 0
    bne   x5, x3, fail
    li    x1, 0x12345678
    li    x2, 0
    li    x31, 65
    div    x5, x1, x2
    li    x3, -1
    bne   x5, x3, fail
    li    x31, 66
    divu   x5, x1, x2
    li    x3, -1
    bne   x5, x3, fail
    li    x31, 67
    rem    x5, x1, x2
    li    x3, 0x12345678
    bne   x5, x3, fail
    li    x31, 68
    remu   x5, x1, x2
    li    x3, 0x12345678
    bne   x5, x3, fail
    li    x1, -5
    li    x2, 0
    li    x31, 69
    div    x5, x1, x2
    li    x3, -1
    bne   x5, x3, fail
    li    x31, 70
    divu   x5, x1, x2
    li    x3, -1
    bne   x5, x3, fail
    li    x31, 71
    rem    x5, x1, x2
    li    x3, -5
    bne   x5, x3, fail
    li    x31, 72
    remu   x5, x1, x2
    li    x3, -5
    bne   x5, x3, fail
    li    x1, -1
    li    x2, 3
    li    x31, 73
    div    x5, x1, x2
    li    x3, 0
    bne   x5, x3, fail
    li    x31, 74
    divu   x5, x1, x2
    li    x3, 0x55555555
    bne   x5, x3, fail
    li    x31, 75
    rem    x5, x1, x2
    li    x3, -1
    bne   x5, x3, fail
    li    x31, 76
    remu   x5, x1, x2
    li    x3, 0
    bne   x5, x3, fail
    li    x1, 0x12345678
    li    x2, 0x00009ABC
    li    x31, 77
    div    x5, x1, x2
    li    x3, 0x00001E1E
    bne   x5, x3, fail
    li    x31, 78
    divu   x5, x1, x2
    li    x3, 0x00001E1E
    bne   x5, x3, fail
    li    x31, 79
    rem    x5, x1, x2
    li    x3, 0x00002C70
    bne   x5, x3, fail
    li    x31, 80
    remu   x5, x1, x2
    li    x3, 0x00002C70
    bne   x5, x3, fail
    li    x1, 1
    li    x2, -1
    li    x31, 81
    div    x5, x1, x2
    li    x3, -1
    bne   x5, x3, fail
    li    x31, 82
    divu   x5, x1, x2
    li    x3, 0
    bne   x5, x3, fail
    li    x31, 83
    rem    x5, x1, x2
    li    x3, 0
    bne   x5, x3, fail
    li    x31, 84
    remu   x5, x1, x2
    li    x3, 1
    bne   x5, x3, fail
    li    x1, 0
    li    x2, 7
    li    x31, 85
    div    x5, x1, x2
    li    x3, 0
    bne   x5, x3, fail
    li    x31, 86
    divu   x5, x1, x2
    li    x3, 0
    bne   x5, x3, fail
    li    x31, 87
    rem    x5, x1, x2
    li    x3, 0
    bne   x5, x3, fail
    li    x31, 88
    remu   x5, x1, x2
    li    x3, 0
    bne   x5, x3, fail
    li    x1, 0x7FFFFFFF
    li    x2, 0x7FFFFFFF
    li    x31, 89
    div    x5, x1, x2
    li    x3, 1
    bne   x5, x3, fail
    li    x31, 90
    divu   x5, x1, x2
    li    x3, 1
    bne   x5, x3, fail
    li    x31, 91
    rem    x5, x1, x2
    li    x3, 0
    bne   x5, x3, fail
    li    x31, 92
    remu   x5, x1, x2
    li    x3, 0
    bne   x5, x3, fail

# ---------- multiply: hazards and forwarding ----------
    li    x31, 93          # MUL result used by the next instruction (rs1): 1-cycle stall
    li    x1, 6
    li    x2, 7
    mul   x5, x1, x2
    addi  x6, x5, 1
    li    x3, 43
    bne   x6, x3, fail
    li    x31, 94          # MUL result used as rs2 right away
    mul   x5, x1, x2
    add   x6, x0, x5
    li    x3, 42
    bne   x6, x3, fail
    li    x31, 95          # MUL result used as both operands
    mul   x5, x1, x2
    add   x6, x5, x5
    li    x3, 84
    bne   x6, x3, fail
    li    x31, 96          # branch on a MUL result right away
    li    x3, 42
    mul   x5, x1, x2
    bne   x5, x3, fail
    li    x31, 97          # MUL result as store data right away
    mul   x5, x1, x2
    sw    x5, 0(x4)
    lw    x6, 0(x4)
    bne   x6, x3, fail
    li    x31, 98          # MUL result as store address right away (0x40 * 8 = 0x200)
    li    x1, 0x40
    li    x2, 8
    mul   x7, x1, x2
    sw    x3, 4(x7)
    lw    x6, 4(x4)
    bne   x6, x3, fail
    li    x31, 99          # MUL uses the previous MUL's result
    li    x1, 6
    li    x2, 7
    li    x8, 3
    mul   x5, x1, x2
    mul   x6, x5, x8
    li    x3, 126
    bne   x6, x3, fail
    li    x31, 100          # one instruction between: MEM forwarding, no stall
    mul   x5, x1, x2
    addi  x7, x0, 1
    add   x6, x5, x7
    li    x3, 43
    bne   x6, x3, fail
    li    x31, 101          # two instructions between: register file
    mul   x5, x1, x2
    nop
    nop
    add   x6, x5, x0
    li    x3, 42
    bne   x6, x3, fail
    li    x31, 102          # MUL operands forwarded from EX
    li    x1, 6
    mul   x5, x1, x1
    li    x3, 36
    bne   x5, x3, fail
    li    x31, 103          # load-use into a MUL (42 * 7)
    li    x3, 42
    sw    x3, 0(x4)
    lw    x1, 0(x4)
    mul   x5, x1, x2
    li    x3, 294
    bne   x5, x3, fail
    li    x31, 104          # MUL into x0 writes nothing
    mul   x0, x1, x2
    add   x6, x0, x0
    bne   x6, x0, fail
    li    x31, 105          # MUL with rd = rs1
    li    x1, 6
    mul   x1, x1, x2
    li    x3, 42
    bne   x1, x3, fail
    li    x31, 106          # wrong-path MULs after a taken branch write nothing
    li    x20, 0x55
    beq   x0, x0, 1f
    mul   x20, x1, x2
    mul   x20, x1, x2
1:
    li    x3, 0x55
    bne   x20, x3, fail
    li    x31, 107          # MUL and MULH back to back (7 * -3)
    li    x1, 7
    li    x2, -3
    mul   x5, x1, x2
    mulh  x6, x1, x2
    li    x3, -21
    bne   x5, x3, fail
    li    x3, -1
    bne   x6, x3, fail

# ---------- divide: hazards, hold and forwarding ----------
    li    x31, 108          # DIV result used by the next instruction (rs1)
    li    x1, 100
    li    x2, 7
    div   x5, x1, x2
    addi  x6, x5, 1
    li    x3, 15
    bne   x6, x3, fail
    li    x31, 109          # DIV result used as rs2 right away
    rem   x5, x1, x2
    sub   x6, x0, x5
    li    x3, -2
    bne   x6, x3, fail
    li    x31, 110          # branch on a DIV result right away
    li    x3, 14
    div   x5, x1, x2
    bne   x5, x3, fail
    li    x31, 111          # DIV result as store data right away
    div   x5, x1, x2
    sw    x5, 8(x4)
    lw    x6, 8(x4)
    bne   x6, x3, fail
    li    x31, 112          # DIV operands forwarded from EX
    li    x1, 81
    li    x2, 9
    divu  x5, x1, x2
    li    x3, 9
    bne   x5, x3, fail
    li    x31, 113          # DIV operand forwarded from MEM
    li    x1, 64
    nop
    divu  x5, x1, x2
    li    x3, 7
    bne   x5, x3, fail
    li    x31, 114          # load-use into a DIV (-90 / 9)
    li    x3, -90
    sw    x3, 0(x4)
    lw    x1, 0(x4)
    div   x5, x1, x2
    li    x3, -10
    bne   x5, x3, fail
    li    x31, 115          # MUL result into a DIV right away ((6 * 7) / 5)
    li    x1, 6
    li    x2, 7
    li    x8, 5
    mul   x5, x1, x2
    divu  x6, x5, x8
    li    x3, 8
    bne   x6, x3, fail
    li    x31, 116          # DIV result into a MUL right away ((100 / 7) * 3)
    li    x1, 100
    li    x2, 7
    li    x8, 3
    div   x5, x1, x2
    mul   x6, x5, x8
    li    x3, 42
    bne   x6, x3, fail
    li    x31, 117          # DIV uses the previous DIV's result (1000 / 10 / 10)
    li    x1, 1000
    li    x2, 10
    divu  x5, x1, x2
    divu  x6, x5, x2
    li    x3, 10
    bne   x6, x3, fail
    li    x31, 118          # DIV and REM back to back on the same operands (-100 / 7)
    li    x1, -100
    li    x2, 7
    div   x5, x1, x2
    rem   x6, x1, x2
    li    x3, -14
    bne   x5, x3, fail
    li    x3, -2
    bne   x6, x3, fail
    li    x31, 119          # DIV into x0 writes nothing
    div   x0, x1, x2
    add   x6, x0, x0
    bne   x6, x0, fail
    li    x31, 120          # DIV with rd = rs1
    li    x1, -100
    div   x1, x1, x2
    li    x3, -14
    bne   x1, x3, fail
    li    x31, 121          # early case (x / 0) used right away
    li    x1, 5
    divu  x5, x1, x0
    addi  x6, x5, 1
    bne   x6, x0, fail
    li    x31, 122          # early case (|rs1| < |rs2|) used right away
    li    x1, 3
    li    x2, 10
    remu  x5, x1, x2
    addi  x6, x5, 1
    li    x3, 4
    bne   x6, x3, fail
    li    x31, 123          # longest divide (16 iterations) used right away
    li    x1, -1
    li    x2, 3
    divu  x5, x1, x2
    addi  x6, x5, 1
    li    x3, 0x55555556
    bne   x6, x3, fail
    li    x31, 124          # value written by the instruction ahead of the DIV, read after it
    li    x1, 50
    li    x2, 5
    addi  x7, x0, 33
    divu  x5, x1, x2
    add   x6, x7, x5
    li    x3, 43
    bne   x6, x3, fail
    li    x31, 125          # load ahead of the DIV, its value read after it
    li    x3, 77
    sw    x3, 12(x4)
    lw    x7, 12(x4)
    divu  x5, x1, x2
    add   x6, x7, x5
    li    x3, 87
    bne   x6, x3, fail
    li    x31, 126          # JAL right after a DIV: link and result both correct
    divu  x5, x1, x2
    jal   x12, 2f
    li    x5, 0
2:
    li    x3, 10
    bne   x5, x3, fail
    auipc x6, 0
    addi  x6, x6, -12
    bne   x12, x6, fail
    li    x31, 127          # wrong-path DIVs after a taken branch write nothing
    li    x20, 0x55
    beq   x0, x0, 3f
    div   x20, x1, x2
    rem   x20, x1, x2
3:
    li    x3, 0x55
    bne   x20, x3, fail
    li    x31, 128          # DIV in a loop: 1000 halved 4 times = 62
    li    x1, 1000
    li    x2, 2
    li    x8, 4
4:
    divu  x1, x1, x2
    addi  x8, x8, -1
    bnez  x8, 4b
    li    x3, 62
    bne   x1, x3, fail
    li    x31, 129          # x0 still 0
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
