// SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Self-test in C: what the compiler makes of ordinary code (bytes, halfwords,
// division from libgcc, recursion, structs) and a timer interrupt handler.
// Returns 0x55 on GPIO_OUT, or 0x80 + the number of the first failing check,
// and prints PASS or FAIL over the UART.

#include <stdint.h>
#include "soc.h"

static volatile uint32_t ticks;

__attribute__((interrupt("machine")))
void isr(void)
{
    TIMER_CTRL = TIMER_ENABLE | TIMER_IRQ_ENABLE | TIMER_FLAG;   // clear the flag, keep counting
    ticks++;
}

static uint32_t crc32(const uint8_t *p, uint32_t n)
{
    uint32_t crc = 0xffffffffu;
    while (n--) {
        crc ^= *p++;
        for (int k = 0; k < 8; k++)
            crc = (crc >> 1) ^ (0xedb88320u & -(crc & 1));
    }
    return ~crc;
}

static uint32_t fib(uint32_t n)
{
    return n < 2 ? n : fib(n - 1) + fib(n - 2);
}

struct sample {
    int8_t   b;
    int16_t  h;
    uint8_t  ub;
    uint16_t uh;
};

static struct sample samples[4] = {
    {-1, -2, 0xff, 0xfffe},
    {127, 32767, 128, 32768},
    {-128, -32768, 0, 0},
    {5, 300, 6, 600},
};

static int check(void)
{
    // Bytes and halfwords, signed and unsigned
    int32_t sum = 0;
    for (int i = 0; i < 4; i++)
        sum += samples[i].b + samples[i].h + samples[i].ub + samples[i].uh;
    if (sum != -1 - 2 + 255 + 65534 + 127 + 32767 + 128 + 32768 - 128 - 32768 + 5 + 300 + 6 + 600)
        return 1;

    char text[] = "rvsoc";
    text[0] = 'R';
    if (crc32((const uint8_t *)text, 5) != 0xaacc0575u)    // zlib.crc32(b"Rvsoc")
        return 2;

    // Division and remainder come from libgcc, the multiplication from the CPU
    volatile uint32_t a = 1000000007u, b = 97u;
    if (a / b != 10309278u || a % b != 41u)
        return 3;
    volatile int32_t c = -1000000007, d = 97;
    if (c / d != -10309278 || c % d != -41)
        return 4;
    if ((uint64_t)a * b != 97000000679ull)
        return 5;
    if (a / 10u != 100000000u)
        return 6;

    if (fib(15) != 610)
        return 7;

    // Timer interrupt every 200 cycles, wait for three of them
    csr_write(mtvec, (uint32_t)&isr);
    TIMER_CMP = 200;
    TIMER_COUNT = 0;
    TIMER_CTRL = TIMER_ENABLE | TIMER_IRQ_ENABLE;
    csr_write(mie, MIE_MTIE);
    csr_write(mstatus, MSTATUS_MIE);
    for (volatile uint32_t t = 0; ticks < 3; t++)
        if (t > 10000)
            return 8;
    csr_write(mstatus, 0);
    TIMER_CTRL = 0;

    return 0;
}

int main(void)
{
    int n = check();
    uart_puts(n ? "FAIL\n" : "PASS\n");
    uart_flush();
    return n ? 0x80 | n : 0x55;
}
