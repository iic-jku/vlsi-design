# SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
# Board: Lattice ECP5 Versa (LFE5UM-45F). versa_top wraps soc_top with a PLL,
# block RAM for the SRAM and registers for the ext block. See ../README.md.
# openFPGALoader is not in the image, so load the bitstream from the host.

TOP := versa_top

include ../dut.mk
MODULES_SYNTH := $(DUT_SRCS) pll_50.v versa_top.sv

PCF_FILE := versa.lpf

# The PLL is the ECP5 primitive EHXPLLL, which Verilator does not know: the lint reads its port list from Yosys
LINT_EXTRA := $(shell yosys-config --datdir)/ecp5/cells_bb.v

ARCH        := ecp5
ECP5_DEVICE := --um-45k --package CABGA381

OPENFPGALOADER_BOARD := ecp5_evn
OPENFPGALOADER_FLAGS :=

include $(TOP_FPGA_DIR)/fpga.mk
