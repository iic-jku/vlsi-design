/* SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl */
/* SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1 */
/* Linker script: code, data and stack share the 4 KB SRAM at address 0.
   The CPU keeps its 32 registers in the top 128 bytes (0x0F80 to 0x0FFF), so a
   program gets 3968 bytes and the stack starts below the registers. */

OUTPUT_ARCH("riscv")
ENTRY(_start)

MEMORY
{
  SRAM (rwx) : ORIGIN = 0x00000000, LENGTH = 4K - 128
}

SECTIONS
{
  .text : {
    KEEP(*(.text.start))
    *(.text .text.*)
  } > SRAM

  .rodata : {
    *(.rodata .rodata.* .srodata .srodata.*)
  } > SRAM

  .data : {
    *(.data .data.* .sdata .sdata.*)
  } > SRAM

  /* Word-aligned, since crt0.S clears it with sw, which traps on a misaligned address */
  .bss (NOLOAD) : ALIGN(4) {
    _bss_start = .;
    *(.bss .bss.* .sbss .sbss.* COMMON)
    . = ALIGN(4);
    _bss_end = .;
  } > SRAM

  _stack_top = ORIGIN(SRAM) + LENGTH(SRAM);
  /* At least 512 bytes stay free for the stack */
  ASSERT(_bss_end + 512 <= _stack_top, "the program leaves less than 512 bytes for the stack")
}
