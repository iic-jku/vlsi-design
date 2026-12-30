#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Load a program into the SRAM of rvsoc through its boot loader.

Hold boot high, reset the chip or the FPGA, then run:
    python3 upload.py /dev/ttyUSB0 build/hello.bin
The boot loader takes the word count (16 bits, little endian) and the words,
answers with the 8-bit sum of the data bytes and starts the CPU at address 0.
Needs pyserial (pip install pyserial).
"""

import sys
from pathlib import Path

import serial


def main():
    if len(sys.argv) not in (3, 4):
        sys.exit("usage: upload.py <port> <program.bin> [baud, default 115200]")
    port, path = sys.argv[1], Path(sys.argv[2])
    baud = int(sys.argv[3]) if len(sys.argv) == 4 else 115200
    data = path.read_bytes()
    data += bytes(-len(data) % 4)
    words = len(data) // 4
    if words > 992:
        sys.exit(f"{path}: {words} words do not fit below the registers, the SRAM has 992 words for programs")
    with serial.Serial(port, baud, timeout=2 + 12 * len(data) / baud) as ser:
        ser.reset_input_buffer()
        ser.write(words.to_bytes(2, "little") + data)
        answer = ser.read(1)
    expected = sum(data) & 0xFF
    if not answer:
        sys.exit("no answer: is boot high, was the reset released after the port opened, is the baud rate right?")
    if answer[0] != expected:
        sys.exit(f"checksum {answer[0]:#04x}, expected {expected:#04x}: the program is corrupt, load it again")
    print(f"{words} words loaded, checksum {expected:#04x}, the CPU runs")


if __name__ == "__main__":
    main()
