// SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Sends every received byte back and shows it on GPIO_OUT.

#include "soc.h"

int main(void)
{
    for (;;) {
        int c = uart_getc();
        GPIO_OUT = (uint32_t)c;
        uart_putc((char)c);
    }
}
