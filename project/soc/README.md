# rvsoc: the soc Macro

`soc_top` is a small RISC-V system: a multi-cycle CPU, a boot loader in hardware, a UART, 8 GPIO inputs and outputs, a timer, and buses to the SRAM macro and to the `ext` block, which sit beside it at the chip level. It runs at 50 MHz.

The CPU executes RV32I with Zicsr and Zmmul (`mul`, `mulh`, `mulhsu`, `mulhu`), in the style of the Embedded Processor Lab of JMU Würzburg (Prof. Matthias Jung). The CPU keeps its 32 registers in the top 32 words of the SRAM (`0x0000_0F80` to `0x0000_0FFF`) and reads and writes them over the bus, which saves about half the area of a register file in flip-flops. An instruction takes 7 cycles, a load 9 and a store 8, and a multiplication may take more. `ecall`, `ebreak`, the immediate CSR forms and division are illegal instructions.

## What Is Broken

The RTL of this folder holds 11 defects, so it does not do what this file says. This is how they are counted:

- One wrong thing is one defect, also if it shows in two files or if a tool reports it several times.
- A register without a reset is one defect, with or without an initial value.
- The missing synchronizers of the inputs count as one defect, and the reset counts on its own.
- A missing `` `default_nettype none `` is not counted, but what goes wrong without it is.
- The block that exists only in VHDL is not counted, and neither is RTL that is correct but expensive.

Once the VHDL block is translated, the given tests pass, although every defect is still there. Each defect shows up in at least one of these checks:

- `verilator --lint-only -Wall`
- `make librelane-synth`
- `make lec`, or `make sim-gl-cocotb` on the netlist of the synthesis
- a test of your own that takes its expected values from this file
- reading the RTL next to this file

## Memory Map

| Address | Register | Access |
| --- | --- | --- |
| `0x0000_0000` to `0x0000_0F7F` | SRAM, program, data and stack, the CPU starts at 0 | RW, byte, halfword, word |
| `0x0000_0F80` to `0x0000_0FFF` | SRAM, the registers `x0` to `x31`, a store there overwrites a register | RW |
| `0x0001_0000` | `GPIO_OUT[7:0]`, 0 after reset | RW |
| `0x0001_0004` | `GPIO_IN[7:0]` | R |
| `0x0001_0010` | `UART_TX`, a write sends a byte while `tx_busy` is low | W |
| `0x0001_0014` | `UART_RX`, the last received byte, a read clears `rx_valid` | R |
| `0x0001_0018` | `UART_STATUS`: bit 0 `tx_busy`, bit 1 `rx_valid` | R |
| `0x0001_001C` | `UART_DIV`, clock cycles per bit, 434 after reset (115,200 baud) | RW |
| `0x0001_0020` | `TIMER_COUNT` | RW |
| `0x0001_0024` | `TIMER_CMP`, all ones after reset | RW |
| `0x0001_0028` | `TIMER_CTRL`: bit 0 enable, bit 1 interrupt enable, bit 2 match flag, a write of 1 clears it | RW |
| `0x0001_0100` to `0x0001_013C` | 16 registers of the `ext` block | RW |

Other addresses read as 0 and ignore writes. The UART sends and receives 8N1, the least significant bit first, and the receiver samples each bit in its middle. While enabled, the timer counts up by one per cycle, and when it reaches `TIMER_CMP` it starts again at 0 and sets the match flag.

Traps go to `mtvec` (direct mode): the timer interrupt (`mcause` `0x8000_0007`, with `mstatus.MIE` and `mie.MTIE` set), an illegal instruction (2), a misaligned load (4) or store (6). The CPU takes an interrupt between two instructions. `mret` returns to `mepc`. A misaligned jump target is not checked.

## Boot Loader

With `boot_i` high at the end of the reset, the boot loader holds the CPU in reset and reads from the UART, at 115,200 baud:

1. the word count N, 16 bits, little endian,
2. 4N bytes, stored as little-endian words from address 0. A program has at most 992 words (3968 bytes), since the registers take the rest.

It answers with one byte, the sum of the data bytes modulo 256, and starts the CPU at address 0. With `boot_i` low the CPU starts at 0 at once, so a reset keeps the loaded program. [`fw/tools/upload.py`](fw/tools/upload.py) loads a program from a PC.

## Pins

| Pin | Direction | Function |
| --- | --- | --- |
| `clk_i` | in | 50 MHz |
| `rst_ni` | in | asynchronous reset, active low, released synchronously inside |
| `boot_i` | in | load a program over the UART after the reset |
| `uart_rx_i`, `uart_tx_o` | in, out | UART, 8N1 |
| `gpio_i[7:0]`, `gpio_o[7:0]` | in, out | `GPIO_IN`, `GPIO_OUT` |
| `sram_*` | out, `sram_dout_i` in | port of `RM_IHPSG13_1P_1024x32_c2_bm_bist`, enables and bit mask active high, read data one cycle after the request |
| `ext_*` | out, `ext_rdata_i` in | bus to the `ext` block: `ext_addr_o[3:0]` selects a register, `ext_we_o` writes `ext_wdata_o`, `ext_re_o` marks a read, `ext_rdata_i` must hold the data in the same cycle |

Every input from a pad passes two flip-flops before it is used.

## Firmware and Tests

[`fw/`](fw/) holds the start-up code, the linker script, the register header `soc.h` and the programs: `isa_test` (every instruction, the traps and the timer interrupt, in assembly), `ext_test` (the 16 `ext` registers), `selftest` (C code with division from libgcc and an interrupt handler), `hello`, `echo` and `blinky`. `make -C fw` builds them with `riscv64-unknown-elf-gcc -march=rv32i_zicsr_zmmul -mabi=ilp32`. Every test program ends with `0x55` on `GPIO_OUT`, or with `0x80` plus the number of its first failing check.

`make sim-rtl-cocotb` builds the firmware and runs the cocotb bench [`testbenches/cocotb/soc_top_tb.py`](testbenches/cocotb/soc_top_tb.py) on `soc_top` with the SRAM model of the PDK and a register file on the `ext` bus. The netlist runs the tests in `GL_TESTS` of the bench. `TESTS=<name>,<name>` selects tests.

## FPGA

`make -C fpga BOARD=versa gen_bitstream` builds the macro for the Lattice ECP5 Versa board: a PLL makes 50 MHz from the 100 MHz oscillator, block RAM stands in for the SRAM and 16 registers for the `ext` block. The DIP switches are `GPIO_IN`, DIP switch 7 is also `boot`, the LEDs show `GPIO_OUT` and the UART goes through the FTDI chip of the board. The image has no `openFPGALoader`, so load `fpga/versa/build/versa_top.bit` from the host.

## Make Targets

The macro started as `make -C macros macro FROM=counter NAME=soc` and keeps the make targets of the counter macro, with `soc` and `soc_top` in place of `counter` and `counter_top`. The [README of the counter](https://github.com/iic-jku/ihp-sg13cmos5l-ams-chip-template/blob/main/macros/counter/README.md) in the chip template describes each target, the folders of a macro and the standard cell libraries. What differs here:

| Target | In this macro |
| --- | --- |
| `make all` | `lint-verilog-all`, `build-fpga`, `build-top`, `lec`, `lec-mutant`, `magic-pex`, `sim-all`, `check-via-redundancy`, `current-view`, `check-current-density` |
| `sim-all` | `sim-rtl-verilog` (it builds the firmware first), `sim-rtl-cocotb`, `sim-gl-cocotb`, `sim-gl-sdf-cocotb-overclock`, `sim-gl-sdf-cocotb`, `sim-gl-power-cocotb`. No Xschem benches: a schematic bench without the SRAM would only see illegal instructions |
| `build-fpga` | the Versa board only, see [`fpga/README.md`](fpga/README.md) |
| `lec-mutant` | the clock mutant moves the first `.CLK` pin to `boot_i`, since the counter's `enable_i` does not exist here |
| `lec-vhdl` | proves `rtl/uart_tx.sv` equivalent to its VHDL original [`rtl/vhdl/uart_tx_ea.vhd`](rtl/vhdl/uart_tx_ea.vhd) with the GHDL plugin of Yosys |

A new RTL file goes into five file lists: `MODULES_SYNTH` in the [`Makefile`](Makefile), `DUT_SRCS` in [`fpga/dut.mk`](fpga/dut.mk), `VERILOG_FILES` in [`flow/librelane/config.yaml`](flow/librelane/config.yaml), the `read_slang` line of [`flow/eqy/soc_top.eqy`](flow/eqy/soc_top.eqy) and `RTL_FILES` in [`testbenches/cocotb/soc_top_tb.py`](testbenches/cocotb/soc_top_tb.py).

## Flow Settings

- `DIE_AREA` is 600 x 360 µm. A complete run takes about 15 minutes on a compute server with 16 cores and about 50 minutes in a laptop container, most of it in the Magic DRC and the detailed routing.
- [`flow/librelane/pin_order.cfg`](flow/librelane/pin_order.cfg) puts the SRAM port on the north edge, bit by bit in the order of the SRAM pins above it, the `ext` bus and `gpio_i` on the east edge, `gpio_o` on the south edge, and clock, reset, `boot_i` and the UART on the west edge. A line that starts with `#` is a directive in that file, so its comments are in `config.yaml`.
- Every state register carries `(* fsm_encoding = "none" *)`. Yosys always runs its `fsm` pass in LibreLane, and a re-encoded state machine, for example a one-hot one, has flip-flops that EQY cannot pair with the RTL.
- [`flow/eqy/soc_top.eqy`](flow/eqy/soc_top.eqy) starts both sides in the state after the reset: `sim -clock clk_i -resetn rst_ni -rstlen 1 -n 1 -w` holds `rst_ni` low for one clock and writes that state as the init values, then `setundef -zero -init` sets the registers without a reset to 0. The netlist builds a register that resets to 1 from a flip-flop that resets to 0 and inverters, so the counter's script, which starts both sides at 0, fails on every partition that holds one.

## Directory Structure

```text
📁 soc/
├─ 📁 rtl/              # the SystemVerilog of soc_top (the file lists start with constants.sv), vhdl/
├─ 📁 fw/               # common/ (crt0.S, link.ld, soc.h), one folder per program, tools/upload.py, build/
├─ 📁 testbenches/
│  ├─ 📁 cocotb/        # soc_top_tb.py and its wrapper soc_tb.sv, which also annotates the SDF delays
│  └─ 📁 verilog/       # soc_top_tb.sv, self-checking, runs fw/isa_test
├─ 📁 flow/
│  ├─ 📁 librelane/     # config.yaml, pin_order.cfg, impl.sdc, signoff.sdc
│  └─ 📁 eqy/           # soc_top.eqy (make lec), uart_tx_vhdl.eqy (make lec-vhdl)
├─ 📁 fpga/             # build for the ECP5 Versa board
├─ 📁 schematic/xschem/ # soc_top.sym (netlist ports), soc_top_rtl.sym (RTL ports)
├─ 📁 final/            # views of the last LibreLane run, from make copy-final
├─ 📁 netlist/          # nl, pnl and spice netlists, from make copy-netlist
└─ 📁 verification/     # reports of the last run, DRC, LVS, via redundancy, current density
```
