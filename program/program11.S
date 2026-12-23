# program11: memory map test
#
# Code, data and stack in one 8 KB memory:
#   0x0000-0x0FFF  code and constants
#   0x1000-0x1FFF  data from the bottom up, stack from 0x2000 down
#
# Self-checking like program7: every check puts its number in x31 and branches
# to "fail" when a value is wrong.
#
# Result
#   pass: x30 = 1, x29 = 0, x31 = 17 (last check),
#         data word 0x1000 = 0x600DC0DE, loops at pass_loop
#   fail: x29 = number of the failing check, x30 = 0, loops at fail_loop
#
# Covers
#   1-5    loads from the code region: an instruction, constants of every size
#   6-8    first and last data word, word 0x0FFC not touched by a store to 0x1000
#   9-10   byte and halfword stores in the data region
#   11     every word of the data region written, then read back
#   12-16  stack: recursive function, sp back at the top, saved value found in
#          memory, word below the stack not touched
#   17     code unchanged: sum of all code words the same as at the start
#
# Registers: x2 = stack pointer, x1 = return address, x4 = data base 0x1000,
# x20 = sum of the code at the start, x21 = lowest stack pointer.

    .equ  DATA,      0x1000
    .equ  STACK_TOP, 0x2000

    .text
    .globl _start
_start:
    li    x28, 0
    li    x29, 0
    li    x30, 0
    li    x2, STACK_TOP
    li    x4, DATA
    mv    x21, x2

    jal   x1, sum_code        # x10 = sum of all code words
    mv    x20, x10

# ---------- 1-5: loads from the code region ----------
    li    x31, 1
    lw    x5, 0(x0)           # the instruction at 0x0000
    li    x6, 0x00000E13      # addi x28, x0, 0
    bne   x5, x6, fail

    la    x7, constants
    li    x31, 2
    lw    x5, 0(x7)
    li    x6, 0x89ABCDEF
    bne   x5, x6, fail
    li    x31, 3
    lbu   x5, 1(x7)
    li    x6, 0xCD
    bne   x5, x6, fail
    li    x31, 4
    lb    x5, 3(x7)
    li    x6, -119            # 0x89
    bne   x5, x6, fail
    li    x31, 5
    lhu   x5, 2(x7)
    li    x6, 0x89AB
    bne   x5, x6, fail

# ---------- 6-8: border of code and data, last word ----------
    lw    x8, -4(x4)          # 0x0FFC before
    li    x5, 0x13579BDF
    sw    x5, 0(x4)           # 0x1000
    li    x31, 6
    lw    x6, -4(x4)          # 0x0FFC after
    bne   x6, x8, fail
    li    x31, 7
    lw    x6, 0(x4)
    bne   x6, x5, fail
    li    x31, 8
    li    x5, 0x2468ACE0
    sw    x5, -4(x2)          # 0x1FFC
    lw    x6, -4(x2)
    bne   x6, x5, fail

# ---------- 9-10: byte and halfword stores ----------
    li    x5, 0x11223344
    sw    x5, 16(x4)
    li    x6, 0xAA
    sb    x6, 17(x4)
    li    x31, 9
    lw    x5, 16(x4)
    li    x6, 0x1122AA44
    bne   x5, x6, fail
    li    x6, 0xBBCC
    sh    x6, 18(x4)
    li    x31, 10
    lw    x5, 16(x4)
    li    x6, 0xBBCCAA44
    bne   x5, x6, fail

# ---------- 11: the whole data region ----------
# every word gets its own address, inverted
    mv    x5, x4
fill:
    not   x6, x5
    sw    x6, 0(x5)
    addi  x5, x5, 4
    bne   x5, x2, fill

    li    x31, 11
    mv    x5, x4
read_back:
    not   x6, x5
    lw    x7, 0(x5)
    bne   x7, x6, fail
    addi  x5, x5, 4
    bne   x5, x2, read_back

# ---------- 12-16: stack ----------
    li    x10, 10
    jal   x1, sum_to_n        # 10 + 9 + ... + 1
    li    x31, 12
    li    x6, 55
    bne   x10, x6, fail
    li    x31, 13
    li    x6, STACK_TOP
    bne   x2, x6, fail
    li    x31, 14             # 10 calls, 8 bytes each
    li    x6, STACK_TOP - 80
    bne   x21, x6, fail
    li    x31, 15             # n of the deepest call
    lw    x5, 0(x21)
    li    x6, 1
    bne   x5, x6, fail
    li    x31, 16             # word below the stack
    lw    x5, -4(x21)
    addi  x6, x21, -4
    not   x6, x6
    bne   x5, x6, fail

# ---------- 17: code unchanged ----------
    jal   x1, sum_code
    li    x31, 17
    bne   x10, x20, fail

pass:
    li    x5, 0x600DC0DE
    sw    x5, 0(x4)           # 0x1000
    li    x30, 1
pass_loop:
    j     pass_loop

fail:
    mv    x29, x31
    li    x30, 0
fail_loop:
    j     fail_loop

# ---------- functions ----------
# x10 = sum of the words from _start to code_end
sum_code:
    li    x10, 0
    la    x5, _start
    la    x6, code_end
sum_loop:
    lw    x7, 0(x5)
    add   x10, x10, x7
    addi  x5, x5, 4
    bne   x5, x6, sum_loop
    ret

# x10 = 1 + 2 + ... + x10, one stack frame per call; x21 = lowest x2
sum_to_n:
    beqz  x10, sum_done
    addi  x2, x2, -8
    sw    x1, 4(x2)
    sw    x10, 0(x2)
    bgeu  x2, x21, sum_call
    mv    x21, x2
sum_call:
    addi  x10, x10, -1
    jal   x1, sum_to_n
    lw    x5, 0(x2)
    lw    x1, 4(x2)
    addi  x2, x2, 8
    add   x10, x10, x5
sum_done:
    ret

# ---------- constants ----------
constants:
    .word 0x89ABCDEF
code_end:
