# SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
# Writes a different word into each of the 16 registers of the ext bus and reads
# them back, as the register file of the bench stores them. Ends with 0x55 on
# GPIO_OUT, or with 0x80 + the number of the first register that differs.

    .section .text.start
    .globl _start
_start:
#include "clear_regs.inc"
    li   s0, 0x10100            # EXT(0)
    li   s1, 16
    li   a0, 0x01234567
    li   a1, 0x11111111
    mv   t0, s0
    mv   t1, s1
    mv   t2, a0
1:  sw   t2, 0(t0)
    add  t2, t2, a1
    addi t0, t0, 4
    addi t1, t1, -1
    bnez t1, 1b

    mv   t0, s0
    li   gp, 0
    mv   t2, a0
2:  lw   t3, 0(t0)
    bne  t3, t2, fail
    add  t2, t2, a1
    addi t0, t0, 4
    addi gp, gp, 1
    bne  gp, s1, 2b

    li   t0, 0x10000
    li   a0, 0x55
    sw   a0, 0(t0)
3:  j    3b

fail:
    li   t0, 0x10000
    ori  a0, gp, 0x80
    sw   a0, 0(t0)
4:  j    4b
