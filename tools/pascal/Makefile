# SPDX-License-Identifier: LicenseRef-Volnist
#
# FPC is invoked with -Mobjfpc and -Sh so the unit's {$mode objfpc}{$H+}
# directives are honoured; without -Sh the H+ (ANSI strings) is ignored and
# the JSON builder silently truncates on the first byte above 127.
#
# Two targets, one source tree:
#   make          native binaries (x86_64-linux) - what the installer ships
#   make wasi     wasm32-wasip1 modules           - what the ecosystem shares
#
# The WASI target needs FPC 3.3.1 or newer with the wasip1 cross compiler.
# FPC 3.2 has no WASI runtime and will fail here; that is a hard version
# requirement, not a flag to tweak.

FPC ?= fpc
FPCFLAGS ?= -Mobjfpc -Sh -O2 -vewn
TARGETS = wsm-hwcheck wsm-classify wsm-partition wsm-profile wsm-preflight wsm-install

# wasip1, not `wasi`: the target was renamed upstream in 2025 to leave room for
# wasip2, and `-T wasi` now fails with "doesn't support target wasm32-wasi".
WASIFPC ?= ppcrosswasm32
WASIFLAGS ?= -Twasip1 -Pwasm32 -Mobjfpc -Sh -O2 -vewn
# The process orchestrator uses TProcess to spawn sibling binaries. WASI has no
# process-spawn capability, so it remains native-only until refactored into a
# library that links the reader units. Keep the native TARGETS list unchanged.
WASI_PROGRAMS = $(filter-out wsm-install,$(TARGETS))
WASITARGETS = $(WASI_PROGRAMS:%=%.wasm)

all: $(TARGETS)

wsm-hwcheck: wsm_hwcheck.pas
	$(FPC) $(FPCFLAGS) -owsw-hwcheck wsm_hwcheck.pas

wsm-classify: wsm_classify.pas
	$(FPC) $(FPCFLAGS) -owsw-classify wsm_classify.pas

wsm-partition: wsm_partition.pas
	$(FPC) $(FPCFLAGS) -owsw-partition wsm_partition.pas

wsm-profile: wsm_profile.pas
	$(FPC) $(FPCFLAGS) -owsw-profile wsm_profile.pas

wsm-preflight: wsm_preflight.pas
	$(FPC) $(FPCFLAGS) -owsw-preflight wsm_preflight.pas

wsm-install: wsm_install.pas
	$(FPC) $(FPCFLAGS) -owsw-install wsm_install.pas

# The WASI build is deliberately a separate target, not part of `all':
# a host without the cross compiler must still be able to build the installer,
# and a failed cross build must not look like a failed release.
wasi: $(WASITARGETS)

wsm-hwcheck.wasm: wsm_hwcheck.pas
	$(WASIFPC) $(WASIFLAGS) -o$@ $<

wsm-classify.wasm: wsm_classify.pas
	$(WASIFPC) $(WASIFLAGS) -o$@ $<

wsm-partition.wasm: wsm_partition.pas
	$(WASIFPC) $(WASIFLAGS) -o$@ $<

wsm-profile.wasm: wsm_profile.pas
	$(WASIFPC) $(WASIFLAGS) -o$@ $<

wsm-preflight.wasm: wsm_preflight.pas
	$(WASIFPC) $(WASIFLAGS) -o$@ $<

clean:
	rm -f $(TARGETS) $(WASITARGETS) *.o *.ppu

.PHONY: all wasi clean
