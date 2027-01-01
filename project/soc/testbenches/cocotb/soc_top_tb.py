# SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
# Description: cocotb bench of soc_top. It runs the firmware of ../../fw on the macro with the SRAM model
# of the PDK (bench wrapper soc_tb.sv), talks to it over the UART and checks GPIO_OUT, where every test
# program ends with 0x55 or with 0x80 + the number of its first failing check.
# Environment variables: SIM selects the simulator (default icarus). GL=1 (Icarus only) simulates the netlist
# final/nl/soc_top.nl.v of the macro, SDF=1 adds the delays of the SDF file of SDF_CORNER, and SDF_TRIPLE selects
# the min, typ or max value of each delay. CLK_PERIOD_NS sets the clock (default from rtl/constants.sv).
# TESTS selects tests by name, comma-separated (default: all, or GL_TESTS for the netlist).

import os
import re
import subprocess
from pathlib import Path

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, FallingEdge, Timer
from cocotb_tools.runner import get_results, get_runner

sim      = os.getenv("SIM", "icarus")
pdk_root = os.getenv("PDK_ROOT", Path("~/.ciel").expanduser())
pdk      = os.getenv("PDK", "ihp-sg13cmos5l")
scl      = os.getenv("SCL", "sg13cmos5l_stdcell")
gl       = os.getenv("GL", "0").strip().lower() in ("1", "true", "yes", "on")
sdf        = os.getenv("SDF", "0").strip().lower() in ("1", "true", "yes", "on")
sdf_corner = os.getenv("SDF_CORNER", "nom_typ_1p50V_25C")
sdf_triple = os.getenv("SDF_TRIPLE", "typ")

hdl_toplevel = "soc_top"
bench        = "soc_tb"

proj_path = Path(__file__).resolve().parent
rtl_dir   = proj_path / "../../rtl"
fw_dir    = proj_path / "../../fw"
sram_dir  = Path(pdk_root) / pdk / "libs.ref" / "sg13cmos5l_sram" / "verilog"

# The RTL in the order of MODULES_SIM in the Makefile
RTL_FILES = ["constants.sv", "alu.sv", "csr.sv", "cpu.sv", "uart_tx.sv", "uart_rx.sv",
             "gpio.sv", "timer.sv", "boot_loader.sv", "soc.sv", "soc_top.sv"]

# The netlist runs only these, the others take too long at gate level
GL_TESTS = ["test_isa", "test_ext_bus"]


def _read_define(name: str) -> str:
    """Extract the value of a `define <name> <value>` macro from rtl/constants.sv."""
    text = (rtl_dir / "constants.sv").read_text(encoding="utf-8")
    m = re.search(rf"^\s*`define\s+{re.escape(name)}\s+(\S+)", text, re.MULTILINE)
    if m is None:
        raise RuntimeError(f"`{name} not found in constants.sv")
    return m.group(1)


CLK_PERIOD_NS = round(float(os.getenv("CLK_PERIOD_NS", 1e9 / float(_read_define("CLK_FREQ_DEFAULT")))), 4)
UART_DIV      = int(_read_define("UART_DIV_DEFAULT").split("'d")[-1])
BIT_PS        = round(UART_DIV * CLK_PERIOD_NS * 1000)
PASS_CODE     = 0x55


def program(name: str) -> Path:
    return (fw_dir / "build" / f"{name}.hex").resolve()


def load_program(dut, name: str):
    """Write a program into the memory array of the SRAM model, the rest of the SRAM reads as 0."""
    words = [int(line, 16) for line in program(name).read_text(encoding="utf-8").split()]
    memory = dut.sram.i_SRAM_1P_behavioral_bm_bist.memory
    for i in range(1024):
        memory[i].value = words[i] if i < len(words) else 0


async def start_up(dut, boot=0):
    """Start the clock and hold the reset for a few cycles."""
    cocotb.start_soon(Clock(dut.clk_i, CLK_PERIOD_NS, "ns").start())
    dut.rst_ni.value = 0
    dut.boot_i.value = boot
    dut.uart_rx_i.value = 1
    dut.gpio_i.value = 0
    await ClockCycles(dut.clk_i, 5)
    await FallingEdge(dut.clk_i)
    dut.rst_ni.value = 1


async def reset(dut, boot=0):
    """Pulse the reset with the clock running."""
    await FallingEdge(dut.clk_i)
    dut.boot_i.value = boot
    dut.rst_ni.value = 0
    await ClockCycles(dut.clk_i, 5)
    await FallingEdge(dut.clk_i)
    dut.rst_ni.value = 1


def gpio_out(dut):
    """GPIO_OUT as an integer, or None while it holds X or Z."""
    try:
        return int(dut.gpio_o.value)
    except ValueError:
        return None


async def wait_for_end(dut, max_cycles):
    """Wait until GPIO_OUT shows the end code of a test program and return it."""
    for _ in range(0, max_cycles, 50):
        await ClockCycles(dut.clk_i, 50)
        code = gpio_out(dut)
        if code is not None and (code == PASS_CODE or code & 0x80):
            return code
    raise AssertionError(f"no end code on GPIO_OUT after {max_cycles} cycles, it shows {dut.gpio_o.value}")


def check_code(code, what):
    assert code == PASS_CODE, f"{what} failed in check {code & 0x7f} (GPIO_OUT = {code:#04x})"


class UartSink:
    """Receives the bytes on uart_tx_o, sampled in the center of each bit."""

    def __init__(self, dut, bit_ps=BIT_PS):
        self.dut, self.bit_ps, self.data = dut, bit_ps, bytearray()
        cocotb.start_soon(self._run())

    async def _run(self):
        tx = self.dut.uart_tx_o
        while True:
            await FallingEdge(tx)
            await Timer(self.bit_ps * 3 // 2, "ps")
            byte = 0
            for i in range(8):
                byte |= int(tx.value) << i
                await Timer(self.bit_ps, "ps")
            assert int(tx.value) == 1, f"stop bit of {byte:#04x} is low"
            self.data.append(byte)

    async def wait_bytes(self, n, max_cycles=200_000):
        for _ in range(0, max_cycles, 100):
            if len(self.data) >= n:
                return bytes(self.data[:n])
            await ClockCycles(self.dut.clk_i, 100)
        raise AssertionError(f"received {bytes(self.data)!r}, waited for {n} bytes")


async def uart_send(dut, data: bytes, bit_ps=BIT_PS):
    """Send bytes into uart_rx_i, 8N1, bit_ps per bit."""
    for b in data:
        for bit in [0] + [(b >> i) & 1 for i in range(8)] + [1]:
            dut.uart_rx_i.value = bit
            await Timer(bit_ps, "ps")


@cocotb.test()
async def test_isa(dut):
    """Every instruction, the traps and the timer interrupt (fw/isa_test)."""
    load_program(dut, "isa_test")
    await start_up(dut)
    check_code(await wait_for_end(dut, 40_000), "isa_test")


@cocotb.test()
async def test_ext_bus(dut):
    """Writes and reads of all 16 registers on the ext bus (fw/ext_test)."""
    load_program(dut, "ext_test")
    await start_up(dut)
    check_code(await wait_for_end(dut, 5_000), "ext_test")
    assert int(dut.ext_reads.value) == 16, f"{int(dut.ext_reads.value)} read strobes on the ext bus, expected 16"




@cocotb.test()
async def test_selftest(dut):
    """C code from the compiler, libgcc division and a timer interrupt handler (fw/selftest)."""
    load_program(dut, "selftest")
    uart = UartSink(dut)
    await start_up(dut)
    check_code(await wait_for_end(dut, 300_000), "selftest")
    assert await uart.wait_bytes(5) == b"PASS\n"


@cocotb.test()
async def test_gpio(dut):
    """The greeting over the UART, then GPIO_IN copied to GPIO_OUT (fw/hello)."""
    load_program(dut, "hello")
    uart = UartSink(dut)
    await start_up(dut)
    text = b"Hello from rvsoc\n"
    assert await uart.wait_bytes(len(text)) == text
    for value in (0xA5, 0x3C, 0x00, 0xFF):
        dut.gpio_i.value = value
        await ClockCycles(dut.clk_i, 100)
        assert gpio_out(dut) == value, f"GPIO_OUT = {dut.gpio_o.value}, expected {value:#04x}"




@cocotb.test()
async def test_boot_loader(dut):
    """Load fw/echo over the UART, check the sum it returns and the echo, then reset with boot low."""
    uart = UartSink(dut)
    await start_up(dut, boot=1)
    image = (fw_dir / "build" / "echo.bin").read_bytes()
    image += bytes(-len(image) % 4)
    await uart_send(dut, (len(image) // 4).to_bytes(2, "little") + image)
    assert await uart.wait_bytes(1) == bytes([sum(image) & 0xFF]), "wrong checksum from the boot loader"
    dut.boot_i.value = 0
    for b in (b"a", b"Z"):
        n = len(uart.data)
        await uart_send(dut, b)
        assert (await uart.wait_bytes(n + 1))[n:] == b, "no echo after the load"
    # A reset with boot low runs the loaded program again
    await reset(dut, boot=0)
    n = len(uart.data)
    await uart_send(dut, b"!")
    assert (await uart.wait_bytes(n + 1))[n:] == b"!", "no echo after the reset"


def soc_top_runner():
    subprocess.run(["make", "-C", str(fw_dir)], check=True)

    sources  = []
    defines  = {"FUNCTIONAL": 1}    # the SRAM model without its timing checks
    includes = [rtl_dir]

    if gl:
        sources.append(Path(pdk_root) / pdk / "libs.ref" / scl / "verilog" / f"{scl}.v")
        sources.append(Path(pdk_root) / pdk / "libs.ref" / scl / "verilog" / "sg13cmos5l_udp.v")
        # Unpowered netlist: USE_POWER_PINS must not be defined at all
        sources.append(proj_path / f"../../final/nl/{hdl_toplevel}.nl.v")
    else:
        sources += [rtl_dir / f for f in RTL_FILES]

    sources += [sram_dir / "RM_IHPSG13_1P_core_behavioral_bm_bist.v",
                sram_dir / "RM_IHPSG13_1P_1024x32_c2_bm_bist.v",
                proj_path / f"{bench}.sv"]

    build_args = []
    plusargs   = []

    if sim == "icarus":
        # -gno-specify: ignore the specify blocks, so every cell switches without delay
        build_args = ["-DSIM", "-gno-specify"]

    if gl and sim == "verilator":
        raise SystemExit("The gate-level simulation (GL=1) needs SIM=icarus: Verilator cannot build the UDP models of the standard cells.")

    if gl and sdf:
        if sim != "icarus":
            raise SystemExit("The timed gate-level simulation (SDF=1) needs SIM=icarus.")
        sdf_file = proj_path / f"../../final/sdf/{sdf_corner}/{hdl_toplevel}__{sdf_corner}.sdf"
        if not sdf_file.is_file():
            raise SystemExit(f"No SDF file {sdf_file} found. Run 'make build-top' (or 'make copy-final') first.")
        build_args = ["-DSIM", "-gspecify", "-ginterconnect", f"-T{sdf_triple}"]
        plusargs   = [f"+SDF={sdf_file.resolve()}"]

    if sim == "verilator":
        build_args = ["--timing", "--trace", "--trace-fst", "--trace-structs", "-Wno-fatal"]

    tests = os.getenv("TESTS")
    testcase = tests.split(",") if tests else (GL_TESTS if gl else None)

    runner = get_runner(sim)
    runner.build(
        sources=sources,
        hdl_toplevel=bench,
        defines=defines,
        always=True,
        includes=includes,
        build_args=build_args,
        waves=True,
        timescale=("1ns", "1fs")
    )

    results_xml = runner.test(
        hdl_toplevel=bench,
        test_module="soc_top_tb",
        testcase=testcase,
        plusargs=plusargs,
        waves=True,
    )

    # Outside pytest a failing test leaves the exit status at 0, so check the results
    num_tests, num_failed = get_results(results_xml)
    if num_failed:
        raise SystemExit(f"FAIL: {num_failed} of {num_tests} tests failed")


if __name__ == "__main__":
    soc_top_runner()
