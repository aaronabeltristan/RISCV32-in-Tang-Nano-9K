    .section .text.start
    .globl _start
_start:
    la    sp, __stack
    call  main
    mv    gp, a0            # result: 0 = correct
    nop
    nop
    nop
    ecall                   # the testbench stops here
1:  j     1b
