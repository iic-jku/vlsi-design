# SPDX-FileCopyrightText: 2026 Simon Dorrer and Harald Pretl
# SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
# Firmware of the soc macro. Each folder is one program, make writes
# build/<program>.elf, .bin (for upload.py), .hex (for the simulations) and .lst.

PROGRAMS := isa_test ext_test selftest hello echo blinky

CROSS    ?= riscv64-unknown-elf-
CC       := $(CROSS)gcc
OBJCOPY  := $(CROSS)objcopy
OBJDUMP  := $(CROSS)objdump
SIZE     := $(CROSS)size

ARCH     := -march=rv32i_zicsr_zmmul -mabi=ilp32
CFLAGS   := $(ARCH) -O2 -g -Wall -Wextra -ffreestanding -fno-builtin -Icommon
LDFLAGS  := $(ARCH) -nostdlib -nostartfiles -Wl,--gc-sections -Wl,--no-relax -Wl,--no-warn-rwx-segments -T common/link.ld

BUILD    := build

all: $(addprefix $(BUILD)/,$(addsuffix .hex,$(PROGRAMS)))

# The assembly tests bring their own start-up code, every C program starts in crt0.S
ASM_PROGRAMS := isa_test ext_test
define ASM_RULE
$(BUILD)/$(1).elf: $(1)/$(1).S common/link.ld | $(BUILD)
	$$(CC) $$(ARCH) -Icommon $$(LDFLAGS) -o $$@ $$<
endef
$(foreach p,$(ASM_PROGRAMS),$(eval $(call ASM_RULE,$(p))))

$(BUILD)/%.elf: common/crt0.S %/*.c common/soc.h common/link.ld | $(BUILD)
	$(CC) $(CFLAGS) $(LDFLAGS) -o $@ common/crt0.S $(wildcard $*/*.c) -lgcc

$(BUILD)/%.bin: $(BUILD)/%.elf
	$(OBJCOPY) -O binary $< $@
	$(OBJDUMP) -d -S $< > $(BUILD)/$*.lst
	$(SIZE) $<

$(BUILD)/%.hex: $(BUILD)/%.bin
	python3 tools/bin2hex.py $< $@

$(BUILD):
	mkdir -p $@

clean:
	rm -rf $(BUILD)

.PHONY: all clean
.SECONDARY:
