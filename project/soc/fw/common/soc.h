// SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Registers of the rvsoc peripherals and small helpers for the firmware.

#ifndef SOC_H
#define SOC_H

#include <stdint.h>

#define REG(addr) (*(volatile uint32_t *)(addr))

#define GPIO_OUT     REG(0x00010000)
#define GPIO_IN      REG(0x00010004)
#define UART_TX      REG(0x00010010)
#define UART_RX      REG(0x00010014)
#define UART_STATUS  REG(0x00010018)
#define UART_DIV     REG(0x0001001C)
#define TIMER_COUNT  REG(0x00010020)
#define TIMER_CMP    REG(0x00010024)
#define TIMER_CTRL   REG(0x00010028)
#define EXT(n)       REG(0x00010100 + 4 * (n))

#define UART_TX_BUSY   (1u << 0)
#define UART_RX_VALID  (1u << 1)

#define TIMER_ENABLE     (1u << 0)
#define TIMER_IRQ_ENABLE (1u << 1)
#define TIMER_FLAG       (1u << 2)

#define CLK_FREQ 50000000u

static inline void uart_putc(char c)
{
    while (UART_STATUS & UART_TX_BUSY)
        ;
    UART_TX = (uint8_t)c;
}

static inline void uart_puts(const char *s)
{
    while (*s)
        uart_putc(*s++);
}

static inline int uart_getc(void)
{
    while (!(UART_STATUS & UART_RX_VALID))
        ;
    return (int)(UART_RX & 0xff);
}

static inline void uart_puthex(uint32_t v)
{
    for (int i = 28; i >= 0; i -= 4)
        uart_putc("0123456789abcdef"[(v >> i) & 0xf]);
}

static inline void uart_flush(void)
{
    while (UART_STATUS & UART_TX_BUSY)
        ;
}

#define csr_read(csr) ({ uint32_t v_; __asm__ volatile ("csrr %0, " #csr : "=r"(v_)); v_; })
#define csr_write(csr, v) __asm__ volatile ("csrw " #csr ", %0" :: "r"((uint32_t)(v)))

#define MSTATUS_MIE (1u << 3)
#define MIE_MTIE    (1u << 7)

#endif
