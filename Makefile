# Makefile : rebuild the TT030 Field Service Diagnostic cartridge from source
#
#   make            build build/ttdiag15.bin (Atari Rev 1.5) and
#                   build/ttdiag16.bin (Black Cat Hardware Rev 1.6)
#   make check      build both and prove them identical to the original ROMs
#                   (against the ROM images if present, else their SHA-1)
#   make regen      regenerate src/ from the ROM images (tools/ttgen.py)
#   make tools VASM_SRC=... VLINK_SRC=...
#                   build vasm + vlink into tools/bin (tools/build-tools.sh)
#
# Uses vasm (madmac syntax) and vlink: tools/bin/ first, then $PATH.
# Override with AS=... LD=...  See Makefile.rmac for rmac/rln.

SRC     ?= src
BUILD   ?= build
ifneq ($(filter default undefined,$(origin AS)),)
AS      := $(firstword $(wildcard tools/bin/vasmm68k_madmac) $(shell command -v vasmm68k_madmac) tools/bin/vasmm68k_madmac)
endif
ASFLAGS := -quiet -nowarn=62 -m68030 -m68882 -no-opt -Fvobj -I$(SRC)
ifneq ($(filter default undefined,$(origin LD)),)
LD      := $(firstword $(wildcard tools/bin/vlink) vlink)
endif
ROM15   := TT Diagnostic v1.5.bin
ROM16   := TT Diagnostic v1.6.bin
ROMSIZE ?= 0x10000		# cartridge image size (64 KB; the port decodes up to 128 KB)

MODS    := $(shell cat $(SRC)/modules.lst)
INC     := $(SRC)/hdr.s $(SRC)/hardware.s $(SRC)/var.s
OBJ15   := $(MODS:%=$(BUILD)/15/%.o)
OBJ16   := $(MODS:%=$(BUILD)/16/%.o)

all: $(BUILD)/ttdiag15.bin $(BUILD)/ttdiag16.bin

$(BUILD)/15/%.o: $(SRC)/%.s $(INC) | $(AS)
	@mkdir -p $(dir $@)
	$(AS) $(ASFLAGS) -DSINGLE=0 -DBCH2016=0 -o $@ $<

$(BUILD)/16/%.o: $(SRC)/%.s $(INC) | $(AS)
	@mkdir -p $(dir $@)
	$(AS) $(ASFLAGS) -DSINGLE=0 -DBCH2016=1 -o $@ $<

$(BUILD)/ttdiag%.raw: $(SRC)/ttdiag.ld
	$(LD) -b rawbin1 -T $(SRC)/ttdiag.ld -M$(@:.raw=.map) -o $@ $(filter %.o,$^)

$(BUILD)/ttdiag15.raw: $(OBJ15)
$(BUILD)/ttdiag16.raw: $(OBJ16)

$(BUILD)/%.bin: $(BUILD)/%.raw
	python3 tools/pad.py $< $@ $(ROMSIZE)

SHA15   := 43b8bdd1d2ac5c07a960d0ddf187460e0151f667
SHA16   := a728f1e380bdb545025ff34a9ddc391980e04dec

# same: <built image> <original ROM file> <its SHA-1> <label>
same = if [ -f "$(2)" ]; then cmp "$(2)" $(1); \
       else echo "$(3)  $(1)" | sha1sum -c --quiet; fi && echo "$(4): IDENTICAL"

check: all single
	@$(call same,$(BUILD)/ttdiag15.bin,$(ROM15),$(SHA15),Rev 1.5)
	@$(call same,$(BUILD)/ttdiag16.bin,$(ROM16),$(SHA16),Rev 1.6)
	@$(call same,$(BUILD)/single15.bin,$(ROM15),$(SHA15),Rev 1.5 (single unit))
	@$(call same,$(BUILD)/single16.bin,$(ROM16),$(SHA16),Rev 1.6 (single unit))

# single-unit build through src/ttdiag.s (what Makefile.rmac does with rmac)
single: $(BUILD)/single15.bin $(BUILD)/single16.bin

$(BUILD)/single%.o: $(SRC)/ttdiag.s $(MODS:%=$(SRC)/%.s) $(INC) | $(AS)
	@mkdir -p $(dir $@)
	$(AS) $(ASFLAGS) -nowarn=63 -DSINGLE=1 -DBCH2016=$(if $(filter 16,$*),1,0) -o $@ $<

$(BUILD)/single%.raw: $(BUILD)/single%.o $(SRC)/ttdiag.ld
	$(LD) -b rawbin1 -T $(SRC)/ttdiag.ld -o $@ $<

# regenerate the module sources (hand-written files are copied from src/)
# Refuses to overwrite sources that were edited by hand since the last
# generation (see src/.generated); FORCE=1 overrides.
regen:
	python3 tools/ttgen.py $(if $(FORCE),--force) "$(ROM15)" "$(ROM16)" $(SRC)
	@if [ "$(SRC)" != "src" ]; then cp src/hdr.s src/hardware.s src/ttdiag.ld $(SRC)/; fi

tools:
	sh tools/build-tools.sh $(VASM_SRC) $(VLINK_SRC)

clean:
	rm -rf $(BUILD)

$(AS):
	@echo "Missing $(AS): run 'make tools' or see README (Building)"; exit 1

.SECONDARY:
.PHONY: all check single regen tools clean
