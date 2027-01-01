// SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Counts on GPIO_OUT, one step per timer interrupt every 0.1 s at 50 MHz.

#include "soc.h"

static volatile uint32_t count;

__attribute__((interrupt("machine")))
void isr(void)
{
    TIMER_CTRL = TIMER_ENABLE | TIMER_IRQ_ENABLE | TIMER_FLAG;
    GPIO_OUT = ++count;
}

int main(void)
{
    csr_write(mtvec, (uint32_t)&isr);
    TIMER_CMP = CLK_FREQ / 10 - 1;
    TIMER_CTRL = TIMER_ENABLE | TIMER_IRQ_ENABLE;
    csr_write(mie, MIE_MTIE);
    csr_write(mstatus, MSTATUS_MIE);
    for (;;)
        ;
}
