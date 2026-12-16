# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Stage 1 of ADR 0032 self-build: FPC owns the K0 image build orchestration.
# External tools remain explicit argv children until the later GPT/FAT and
# binutils stages remove them.
FPC ?= fpc
FPCFLAGS ?= -Mobjfpc -Sh -O2 -vewn
BUILD_DIR ?= ../build/fpc-kernel-builder
BUILDER := $(abspath $(BUILD_DIR))/wsm-build-uefi-image
OUT ?= kernel/out

.PHONY: all builder selftest image clean

all: builder

builder: $(BUILDER)

$(BUILDER): build_uefi_image.pas
	mkdir -p "$(abspath $(BUILD_DIR))"
	$(FPC) $(FPCFLAGS) -FU"$(abspath $(BUILD_DIR))" \
	  -FE"$(abspath $(BUILD_DIR))" -o"$(BUILDER)" "$<"

selftest: builder
	"$(BUILDER)" --selftest

# Run from repository root so the builder resolves the same source tree paths
# as the previous kernel/build-uefi-image.sh entry point.
image: builder
	cd .. && FPC_COMPILER="$(FPC_COMPILER)" FPC_RTL="$(FPC_RTL)" "$(BUILDER)" "$(OUT)"

clean:
	rm -rf "$(abspath $(BUILD_DIR))"
