# program10: instruction memory above 4 KB (needs IMEM_WORDS = 8192)
#
# Self-checking, same conventions as program7 / program8: every check puts its
# number in x31, computes a value and branches to "fail" when it is wrong.
# Assemble for the 8192-word memory:
#   .\rv32_assembler.ps1 program\program10.S -ImemWords 8192
#
# Result
#   pass: x30 = 1, x29 = 0, x31 = 9 (last check),
#         data word 0x3FC = 0x600DC0DE, loops at pass_loop
#   fail: x29 = number of the failing check, x30 = 0, loops at fail_loop
#
# Layout: long runs of NOPs push code past 4 KB (address bit 12), 8 KB
# (bit 13) and 16 KB (bit 14). If the memory ignored one of these bits, the
# fetch would return the word 4 / 8 / 16 KB lower (program code near the
# start, not the expected code): the check fails, the program restarts at
# _start, or rv32_core_tb's fetch check reports a mismatch.
#
# Covers
#   1  straight-line fetch from 0x0FFC to 0x1000 through the NOPs
#      (PC + 4 carries into bit 12, no jump)
#   2  AUIPC above 4 KB returns a PC >= 0x1000
#   3  JAL from above 4 KB to code below 4 KB and back (link >= 0x1000)
#   4  JAL to code above 8 KB (bit 13): function returns its own PC
#   5  JAL to code above 16 KB (bit 14)
#   6  JAL to the last words below 32 KB (bits 14:12 all set)
#   7  JALR to an address above 4 KB computed in a register (LA + JALR)
#   8  backward branch above 4 KB: a loop runs 3 times
#   9  x0 still 0
# Registers: x4 data base 0x200; x3 expected; x5-x8 scratch; x1 link.

    .text
    .globl _start
_start:
    j     main

low_func:                   # below 4 KB, called from above 4 KB (check 3)
    addi  x7, x7, 1
    ret

main:
    li    x29, 0
    li    x30, 0
    li    x5, 0
    li    x7, 0
    li    x4, 0x200
    li    x31, 1            # straight-line fetch across 0x1000
    .rept 1100
    nop
    .endr

above_4k:                   # first code above 4 KB
    addi  x5, x5, 1
    li    x3, 1
    bne   x5, x3, fail

    li    x31, 2            # AUIPC above 4 KB
    auipc x6, 0
    li    x3, 0x1000
    bltu  x6, x3, fail

    li    x31, 3            # call down below 4 KB and return
    jal   x1, low_func
    li    x3, 1
    bne   x7, x3, fail
    li    x3, 0x1000
    bltu  x1, x3, fail      # link points above 4 KB

    li    x31, 4            # above 8 KB
    jal   x1, func_8k
    la    x3, func_8k
    bne   x8, x3, fail      # function returned its own PC
    li    x3, 0x2000
    bltu  x8, x3, fail

    li    x31, 5            # above 16 KB
    jal   x1, func_16k
    la    x3, func_16k
    bne   x8, x3, fail
    li    x3, 0x4000
    bltu  x8, x3, fail

    li    x31, 6            # last words below 32 KB
    jal   x1, func_top
    la    x3, func_top
    bne   x8, x3, fail
    li    x3, 0x7000
    bltu  x8, x3, fail

    li    x31, 7            # JALR to a computed address above 8 KB
    li    x8, 0
    la    x6, func_8k
    jalr  x1, 0(x6)
    bne   x8, x6, fail

    li    x31, 8            # loop above 4 KB, 3 times
    li    x5, 0
    li    x6, 3
1:
    addi  x5, x5, 1
    bne   x5, x6, 1b
    li    x3, 3
    bne   x5, x3, fail

    li    x31, 9            # x0 still 0
    bne   x0, x0, fail

pass:
    li    x1, 0x600DC0DE
    sw    x1, 0x1FC(x4)     # 0x3FC
    li    x30, 1
pass_loop:
    j     pass_loop

fail:
    mv    x29, x31
    li    x30, 0
fail_loop:
    j     fail_loop

    .rept 1100              # past 8 KB
    nop
    .endr
func_8k:                    # x8 = own address
    auipc x8, 0
    ret

    .rept 2100              # past 16 KB
    nop
    .endr
func_16k:
    auipc x8, 0
    ret

    .rept 3600              # near the top of 32 KB
    nop
    .endr
func_top:
    auipc x8, 0
    ret
