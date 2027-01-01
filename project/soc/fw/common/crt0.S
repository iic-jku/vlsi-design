# SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
# Start-up code: clears every register (clear_regs.inc) and .bss, sets the stack
# pointer and calls main. When main returns, its return value goes to GPIO_OUT
# and the CPU waits in a loop.

    .section .text.start
    .globl _start
_start:
#include "clear_regs.inc"
    la   sp, _stack_top
    la   t0, _bss_start
    la   t1, _bss_end
1:  bgeu t0, t1, 2f
    sw   zero, 0(t0)
    addi t0, t0, 4
    j    1b
2:  call main
    li   t0, 0x10000          # GPIO_OUT
    sw   a0, 0(t0)
3:  j    3b
