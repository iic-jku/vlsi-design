#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
"""Convert a raw binary into one 32-bit little-endian word per line for $readmemh."""

import sys
from pathlib import Path


def main():
    if len(sys.argv) != 3:
        sys.exit("usage: bin2hex.py <program.bin> <program.hex>")
    data = Path(sys.argv[1]).read_bytes()
    data += bytes(-len(data) % 4)
    words = [int.from_bytes(data[i:i + 4], "little") for i in range(0, len(data), 4)]
    if len(words) > 1024:
        sys.exit(f"{sys.argv[1]}: {len(words)} words do not fit into the 1024 words of the SRAM")
    Path(sys.argv[2]).write_text("".join(f"{w:08x}\n" for w in words), encoding="utf-8")
    print(sys.argv[2])


if __name__ == "__main__":
    main()
