# FPGA Build of soc

Builds `soc_top` for the Lattice ECP5 Versa board (LFE5UM-45F-VERSA-EVNG, FPGA LFE5UM-45F in the CABGA381 package) with Yosys, nextpnr-ecp5 and ecppack. The board top [`versa/versa_top.sv`](versa/versa_top.sv) wraps `soc_top`:

- [`versa/pll_50.v`](versa/pll_50.v) makes the 50 MHz of the chip from the 100 MHz oscillator.
- Block RAM stands in for the SRAM macro, with the same port and the same one-cycle read.
- 16 registers stand in for the `ext` block, as in the cocotb bench, so that `fw/ext_test` passes.

| Board | Pin of `versa_top` | Function |
| --- | --- | --- |
| 100 MHz oscillator (P3) | `clk100_i` | clock of the PLL |
| Reset button (T1) | `rst_ni` | reset, active low |
| FTDI UART (C11, A11) | `uart_rx_i`, `uart_tx_o` | UART of the CPU and of the boot loader, 115,200 baud |
| DIP switches | `dip_i[7:0]` | `GPIO_IN`, switch 7 is also `boot` |
| LEDs | `led_o[7:0]` | `GPIO_OUT`, the LEDs are active low |

The pins are in [`versa/versa.lpf`](versa/versa.lpf).

## Build

```sh
make all              # lint, synthesis, place and route, bitstream (make build-fpga of the macro runs this)
make gen_bitstream    # only up to the bitstream
make help             # all targets
```

The bitstream is `versa/build/versa_top.bit`. `make lint-verilog` reads the port list of the PLL primitive `EHXPLLL` from the ECP5 cells of Yosys (`LINT_EXTRA` in [`versa/Makefile`](versa/Makefile)), since Verilator has no model of it.

The image has no `openFPGALoader`, and the container has no USB access. Load the bitstream from a host installation:

```sh
openFPGALoader -b ecp5_evn versa/build/versa_top.bit          # into the SRAM of the FPGA
openFPGALoader -b ecp5_evn -f versa/build/versa_top.bit       # into the flash
```

Then load a program with [`../fw/tools/upload.py`](../fw/tools/upload.py): set DIP switch 7, press reset, and run `upload.py <port> <program.bin>` with the serial port of the FTDI chip and a program from `fw/build/`.

## Files

| File | Purpose |
| --- | --- |
| [`Makefile`](Makefile) | forwards every target to `<BOARD>/Makefile`, `BOARD ?= versa` |
| [`fpga.mk`](fpga.mk) | the shared flow: lint, synthesis, place and route, bitstream, programming |
| [`arch/ecp5.mk`](arch/ecp5.mk) | the ECP5 steps of the flow, [`arch/ice40.mk`](arch/ice40.mk) stays for an iCE40 board |
| [`dut.mk`](dut.mk) | the RTL files of `soc_top`, shared by all boards |
| [`versa/`](versa/) | board Makefile, top, PLL and pin constraints |
