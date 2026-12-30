// SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Prints a greeting, then copies GPIO_IN to GPIO_OUT forever.

#include "soc.h"

int main(void)
{
    uart_puts("Hello from rvsoc\n");
    for (;;)
        GPIO_OUT = GPIO_IN;
}
