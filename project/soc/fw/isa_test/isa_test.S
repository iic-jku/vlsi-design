# SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
# Self-checking test of every instruction of the CPU, the traps and the timer
# interrupt. It ends with 0x55 on GPIO_OUT, or with 0x80 + the number of the
# first failing check. gp holds the number of the running check.

#define GPIO_OUT    0x10000
#define UART_DIV    0x1001C
#define TIMER_COUNT 0x10020
#define TIMER_CMP   0x10024
#define TIMER_CTRL  0x10028

# Compare a register with a constant
.macro CHECK n, reg, expected
    li   gp, \n
    li   t6, \expected
    bne  \reg, t6, fail
.endm

# Register-register and register-immediate operations
.macro TEST_RR n, op, expected, a, b
    li   a0, \a
    li   a1, \b
    \op  a2, a0, a1
    CHECK \n, a2, \expected
.endm

.macro TEST_RI n, op, expected, a, imm
    li   a0, \a
    \op  a2, a0, \imm
    CHECK \n, a2, \expected
.endm

# Expect a trap with this cause from the next instruction, s11 holds the cause
.macro EXPECT_TRAP cause
    li   s11, \cause
    li   s10, 0
.endm

    .section .text.start
    .globl _start
_start:
#include "clear_regs.inc"
    li   s10, 0
    li   s11, 0
    lui  t0, %hi(trap_handler)
    addi t0, t0, %lo(trap_handler)
    csrw mtvec, t0

    # ---- Arithmetic and logic, the immediates span the sign bit
    TEST_RI  1, addi,  5,          0, 5
    TEST_RI  2, addi,  0xffffffff, 0, -1
    TEST_RI  3, addi,  0x00000000, 1, -1
    TEST_RI  4, addi,  0x800007ff, 0x80000000, 2047
    TEST_RI  5, addi,  0x7ffff800, 0x80000000, -2048
    TEST_RR  6, add,   0x00000000, 0xffffffff, 1
    TEST_RR  7, sub,   0xffffffff, 0, 1
    TEST_RR  8, sub,   0x80000000, 0x7fffffff, 0xffffffff
    TEST_RR  9, and,   0x0000f000, 0x0000ff00, 0x0000f0f0
    TEST_RR 10, or,    0x0000fff0, 0x0000ff00, 0x0000f0f0
    TEST_RR 11, xor,   0x00000ff0, 0x0000ff00, 0x0000f0f0
    TEST_RI 12, andi,  0x12345670, 0x12345678, -16
    TEST_RI 13, ori,   0xfffffff8, 0x00000008, -8
    TEST_RI 14, xori,  0xedcba987, 0x12345678, -1
    TEST_RR 15, slt,   1,          0xffffffff, 1
    TEST_RR 16, slt,   0,          1, 0xffffffff
    TEST_RR 17, sltu,  0,          0xffffffff, 1
    TEST_RR 18, sltu,  1,          1, 0xffffffff
    TEST_RI 19, slti,  1,          0x80000000, -1
    TEST_RI 20, sltiu, 1,          0, -1
    TEST_RI 21, sltiu, 0,          0xffffffff, -1

    # ---- Shifts by 0, 1 and 31, register shifts use only the low 5 bits
    TEST_RI 22, slli,  0x12345678, 0x12345678, 0
    TEST_RI 23, slli,  0x80000000, 0x00000001, 31
    TEST_RI 24, srli,  0x00000001, 0x80000000, 31
    TEST_RI 25, srai,  0xffffffff, 0x80000000, 31
    TEST_RI 26, srai,  0x3c000000, 0x78000000, 1
    TEST_RR 27, sll,   0x2468acf0, 0x12345678, 33
    TEST_RR 28, srl,   0x091a2b3c, 0x12345678, 1
    TEST_RR 29, sra,   0xc0000000, 0x80000000, 1
    TEST_RR 30, sra,   0x80000000, 0x80000000, 0

    # ---- lui and auipc
    lui  a2, 0xfedcb
    CHECK 31, a2, 0xfedcb000
lbl_auipc:
    auipc a2, 1
    lui  a3, %hi(lbl_auipc + 0x1000)
    addi a3, a3, %lo(lbl_auipc + 0x1000)
    li   gp, 32
    bne  a2, a3, fail

    # ---- x0 stays zero
    addi x0, x0, 5
    CHECK 33, x0, 0

    # ---- Loads and stores in every byte lane
    lui  s0, %hi(scratch)
    addi s0, s0, %lo(scratch)
    li   a0, 0x8badf00d
    sw   a0, 0(s0)
    lw   a2, 0(s0)
    CHECK 34, a2, 0x8badf00d
    lb   a2, 0(s0)
    CHECK 35, a2, 0x0000000d
    lb   a2, 1(s0)
    CHECK 36, a2, 0xfffffff0
    lbu  a2, 1(s0)
    CHECK 37, a2, 0x000000f0
    lb   a2, 3(s0)
    CHECK 38, a2, 0xffffff8b
    lbu  a2, 2(s0)
    CHECK 39, a2, 0x000000ad
    lh   a2, 0(s0)
    CHECK 40, a2, 0xfffff00d
    lhu  a2, 0(s0)
    CHECK 41, a2, 0x0000f00d
    lh   a2, 2(s0)
    CHECK 42, a2, 0xffff8bad
    lhu  a2, 2(s0)
    CHECK 43, a2, 0x00008bad
    li   a0, 0x11
    sb   a0, 0(s0)
    li   a0, 0x22
    sb   a0, 1(s0)
    li   a0, 0x33
    sb   a0, 2(s0)
    li   a0, 0x44
    sb   a0, 3(s0)
    lw   a2, 0(s0)
    CHECK 44, a2, 0x44332211
    li   a0, 0xffffbeef
    sh   a0, 2(s0)
    lw   a2, 0(s0)
    CHECK 45, a2, 0xbeef2211
    li   a0, 0x1234cafe
    sh   a0, 0(s0)
    lw   a2, 0(s0)
    CHECK 46, a2, 0xbeefcafe
    li   a0, 0x55aa55aa
    sw   a0, -4(s0)
    lw   a2, -4(s0)
    CHECK 47, a2, 0x55aa55aa
    lw   a2, 0(s0)
    CHECK 48, a2, 0xbeefcafe

    # ---- Branches, taken and not taken, signed against unsigned
    li   a0, 0xffffffff
    li   a1, 1
    li   gp, 49
    beq  a0, a1, fail
    bne  a0, a0, fail
    bge  a0, a1, fail
    bltu a0, a1, fail
    blt  a1, a0, fail
    bgeu a1, a0, fail
    li   gp, 50
    beq  a0, a0, 1f
    j    fail
1:  bne  a0, a1, 1f
    j    fail
1:  blt  a0, a1, 1f
    j    fail
1:  bge  a1, a0, 1f
    j    fail
1:  bltu a1, a0, 1f
    j    fail
1:  bgeu a0, a1, 1f
    j    fail
1:  bge  a0, a0, 1f
    j    fail
1:  bgeu a0, a0, 1f
    j    fail
1:

    # ---- jal and jalr, with the link address and bit 0 of the target cleared
    li   gp, 51
    jal  a2, lbl_jal_target
lbl_jal_return:
    j    fail
lbl_jal_target:
    lui  a3, %hi(lbl_jal_return)
    addi a3, a3, %lo(lbl_jal_return)
    bne  a2, a3, fail
    li   gp, 52
    lui  a0, %hi(lbl_jalr_target)
    addi a0, a0, %lo(lbl_jalr_target)
    jalr a2, 1(a0)
lbl_jalr_return:
    j    fail
lbl_jalr_target:
    lui  a3, %hi(lbl_jalr_return)
    addi a3, a3, %lo(lbl_jalr_return)
    bne  a2, a3, fail

    # ---- Multiplications
    TEST_RR 53, mul,    0xffffffeb, 7, 0xfffffffd
    TEST_RR 54, mulh,   0xffffffff, 7, 0xfffffffd
    TEST_RR 55, mulhsu, 0x00000006, 7, 0xfffffffd
    TEST_RR 56, mulhu,  0x00000006, 7, 0xfffffffd
    TEST_RR 57, mulh,   0x40000000, 0x80000000, 0x80000000
    TEST_RR 58, mulhsu, 0xc0000000, 0x80000000, 0x80000000
    TEST_RR 59, mulhu,  0xfffffffe, 0xffffffff, 0xffffffff
    TEST_RR 60, mulh,   0x00000000, 0xffffffff, 0xffffffff
    TEST_RR 61, mulhsu, 0xffffffff, 0xffffffff, 0xffffffff
    TEST_RR 62, mul,    0x242d2080, 0x12345678, 0x9abcdef0
    TEST_RR 63, mulh,   0xf8cc93d6, 0x12345678, 0x9abcdef0
    TEST_RR 64, mulhu,  0x0b00ea4e, 0x12345678, 0x9abcdef0
    TEST_RR 65, mul,    0x00000000, 0x00000000, 0xffffffff
    TEST_RR 66, mulhsu, 0x3fffffff, 0x7fffffff, 0x80000000

    # ---- CSRs: write, read back, set and clear bits, an unknown CSR reads 0
    li   a0, 0x00000ff0
    csrw mtvec, a0
    csrr a2, mtvec
    CHECK 67, a2, 0x00000ff0
    lui  t0, %hi(trap_handler)
    addi t0, t0, %lo(trap_handler)
    csrw mtvec, t0
    csrr a2, mstatus
    CHECK 68, a2, 0
    li   a0, 0x88
    csrs mstatus, a0
    csrr a2, mstatus
    CHECK 69, a2, 0x88
    li   a0, 0x08
    csrc mstatus, a0
    csrr a2, mstatus
    CHECK 70, a2, 0x80
    csrw mstatus, zero
    csrr a2, mscratch
    CHECK 71, a2, 0
    li   a0, 0x12345678
    csrrw a2, mepc, a0
    csrr a3, mepc
    CHECK 72, a3, 0x12345678

    # ---- fence is a no-op, an unmapped address reads as 0
    fence
    li   a0, 0x00020000
    lw   a2, 0(a0)
    CHECK 73, a2, 0
    li   a0, UART_DIV
    lw   a2, 0(a0)
    CHECK 74, a2, 434

    # ---- Traps: illegal instruction, misaligned load and store
    li   gp, 75
    EXPECT_TRAP 2
lbl_illegal:
    .word 0x00000000
    li   t6, 2
    bne  s10, t6, fail
    lui  a3, %hi(lbl_illegal)
    addi a3, a3, %lo(lbl_illegal)
    bne  s9, a3, fail

    li   gp, 76
    EXPECT_TRAP 2
    ecall
    li   t6, 2
    bne  s10, t6, fail

    li   gp, 77
    EXPECT_TRAP 4
    lw   a2, 2(s0)
    li   t6, 4
    bne  s10, t6, fail

    li   gp, 78
    EXPECT_TRAP 6
    sh   a2, 1(s0)
    li   t6, 6
    bne  s10, t6, fail
    lw   a2, 0(s0)
    CHECK 79, a2, 0xbeefcafe

    # ---- Timer interrupt: taken with MIE set, MIE is back on after mret
    li   gp, 80
    EXPECT_TRAP 0x80000007
    li   t0, TIMER_CMP
    li   a0, 30
    sw   a0, 0(t0)
    li   t0, TIMER_CTRL
    li   a0, 3
    sw   a0, 0(t0)
    li   a0, 0x80
    csrw mie, a0
    li   a0, 0x08
    csrs mstatus, a0
    li   a1, 1000
1:  bnez s10, 2f
    addi a1, a1, -1
    bnez a1, 1b
    j    fail
2:  li   t6, 0x80000007
    bne  s10, t6, fail
    csrr a2, mstatus
    CHECK 81, a2, 0x88
    csrw mstatus, zero
    csrw mie, zero

    # ---- All passed
    li   t0, GPIO_OUT
    li   a0, 0x55
    sw   a0, 0(t0)
3:  j    3b

fail:
    li   t0, GPIO_OUT
    ori  a0, gp, 0x80
    sw   a0, 0(t0)
4:  j    4b

# Records mcause in s10 and mepc in s9, fails on an unexpected cause.
# Skips a trapping instruction, stops the timer on its interrupt.
trap_handler:
    csrr s10, mcause
    csrr s9, mepc
    bne  s10, s11, fail
    bltz s10, 5f
    addi t5, s9, 4
    csrw mepc, t5
    mret
5:  li   t5, TIMER_CTRL
    li   t4, 4
    sw   t4, 0(t5)
    mret

    .data
    .word 0
scratch:
    .word 0
