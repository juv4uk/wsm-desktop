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
# -dWSM_WASI is what makes the WASI configuration a real configuration. Without
# it the {$ifdef WSM_WASI} guards in wsm_classify.pas, wsm_partition.pas and
# wsm_profile.pas are excluded from *both* builds: `make wasi` would compile the
# argv branch, the module would import args_get, and wasi-capabilities.json would
# describe a configuration nothing produces. The native target passes no -d, so it
# keeps argv[1].
WASIFLAGS ?= -Twasip1 -Pwasm32 -Mobjfpc -Sh -O2 -vewn -dWSM_WASI
WASITARGETS = $(TARGETS:%=%.wasm)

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

%.wasm: %.pas
	$(WASIFPC) $(WASIFLAGS) -o$@ $<

# The first WASI smoke. wsm-partition is the cheapest target in the tree: it
# reads no files at all, so it needs no --dir and no filesystem capability.
# The expectation is a byte-exact fixture, not a description: the witness tool
# compares bytes, and a trailing newline is a difference.
WASI_SMOKE_INPUT = --disk /dev/nvme0n1 --size 1000204886016 --firmware uefi --ack /dev/nvme0n1

# Enforce the declaration before running anything: an undeclared import is a
# defect, and a module that cannot be parsed is a failure - not "no imports".
wasi-imports: wsm-partition.wasm
	python3 ../../scripts/wasi_imports_check.py \
	  --module wsm-partition.wasm --name wsm-partition \
	  --manifest wasi-capabilities.json

# wsm-profile became a witness by taking its evidence bundle on stdin instead of
# argv[1]; its declared WASI imports are fd_read, fd_write and proc_exit. The
# declaration is enforced against the module `make wasi` actually produced - a
# declaration nobody compares is a comment.
wasi-imports-profile: wsm-profile.wasm
	python3 ../../scripts/wasi_imports_check.py \
	  --module wsm-profile.wasm --name wsm-profile \
	  --manifest wasi-capabilities.json

# Both enforced declarations at once. There is still no `wasi-smoke-profile`
# target: a smoke needs a byte-exact expected fixture, and the only way to obtain
# one is to run the module in a WASI runtime - which needs ppcrosswasm32, which
# no runner in this repository has. The input shape is also different from
# wsm-partition's (a JSON bundle on stdin, not an options line), so
# WASI_SMOKE_INPUT is not reusable for it.
wasi-imports-all: wasi-imports wasi-imports-profile

# Both firmware paths, because the installer supports both and a fixture for
# only one of them would let the other branch rot unnoticed.
WASI_SMOKE_BIOS_INPUT = --disk /dev/nvme0n1 --size 1000204886016 --firmware bios --ack /dev/nvme0n1

# The options line is fed *twice on purpose*: as arguments and on stdin. The
# WASI configuration (WASIFLAGS passes -dWSM_WASI) reads it from stdin and
# ignores argv; the native one reads argv. Same input, same plan, same bytes,
# so one fixture proves whichever configuration was actually compiled - and the
# witness stops being a witness for a branch the module does not contain.
# wasi_smoke.py invokes the runtime without touching stdin, so the piped line
# reaches the module.
wasi-smoke: wasi-smoke-uefi wasi-smoke-bios

wasi-smoke-uefi: wasi-imports
	printf '%s\n' '$(WASI_SMOKE_INPUT)' | python3 ../../scripts/wasi_smoke.py \
	  --module wsm-partition.wasm \
	  --expect expected/wsm-partition-uefi.json \
	  --runtime wasmtime --runtime-version 51.0.0 \
	  $(foreach a,$(WASI_SMOKE_INPUT),--arg '$(a)')

wasi-smoke-bios: wasi-imports
	printf '%s\n' '$(WASI_SMOKE_BIOS_INPUT)' | python3 ../../scripts/wasi_smoke.py \
	  --module wsm-partition.wasm \
	  --expect expected/wsm-partition-bios.json \
	  --runtime wasmtime --runtime-version 51.0.0 \
	  $(foreach a,$(WASI_SMOKE_BIOS_INPUT),--arg '$(a)')

clean:
	rm -f $(TARGETS) $(WASITARGETS) *.o *.ppu

.PHONY: all wasi wasi-imports wasi-imports-profile wasi-imports-all wasi-smoke wasi-smoke-uefi wasi-smoke-bios clean
