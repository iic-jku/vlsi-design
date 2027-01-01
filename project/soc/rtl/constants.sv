// SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
// SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
// Description: Shared constants of the soc macro: clock, UART and the memory map.
//
// Implemented as `define macros (not a SystemVerilog package) for Yosys 0.64
// compatibility, since its Verilog frontend cannot parse `import pkg::*;` in a
// module header. Compile constants.sv before any module that references the
// macros (the Makefiles list it first in MODULES_SIM/MODULES_SYNTH).

`ifndef __SOC_CONSTANTS__
`define __SOC_CONSTANTS__

// Clock frequency for simulations and testbenches (Hz)
`define CLK_FREQ_DEFAULT  50.0e6

// UART: clock cycles per bit after reset, 50 MHz / 115200 baud
`define UART_DIV_DEFAULT  16'd434

// Opcodes of the instruction set (RV32I with Zicsr and Zmmul)
`define OP_LOAD    7'b0000011
`define OP_FENCE   7'b0001111
`define OP_IMM     7'b0010011
`define OP_AUIPC   7'b0010111
`define OP_STORE   7'b0100011
`define OP_OP      7'b0110011
`define OP_LUI     7'b0110111
`define OP_BRANCH  7'b1100011
`define OP_JALR    7'b1100111
`define OP_JAL     7'b1101111
`define OP_SYSTEM  7'b1110011

// Memory map: SRAM at 0x0000_0000 (4 KB), peripherals at 0x0001_0000
`define IO_BASE_HI 16'h0001

// The CPU keeps x0 to x31 in the top 32 words of the SRAM, 0x0000_0F80 to 0x0000_0FFF.
// Address bits [11:7] of a register access are all ones, bits [6:2] are the register number.
`define REG_BASE_HI 5'b11111

// Word offsets of the peripheral registers, address bits [8:2]
`define IO_GPIO_OUT     7'h00
`define IO_GPIO_IN      7'h01
`define IO_UART_TX      7'h04
`define IO_UART_RX      7'h05
`define IO_UART_STATUS  7'h06
`define IO_UART_DIV     7'h07
`define IO_TIMER_COUNT  7'h08
`define IO_TIMER_CMP    7'h09
`define IO_TIMER_CTRL   7'h0A
// The ext bus takes the 16 words from offset 0x40 (address 0x0001_0100), offset bits [6:4] = 100
`define IO_EXT_BASE_HI  3'b100

// CSR addresses
`define CSR_MSTATUS  12'h300
`define CSR_MIE      12'h304
`define CSR_MTVEC    12'h305
`define CSR_MEPC     12'h341
`define CSR_MCAUSE   12'h342
`define CSR_MIP      12'h344

`endif
