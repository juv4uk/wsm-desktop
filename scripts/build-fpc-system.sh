#!/usr/bin/env bash
# Байти, а не локаль: джерела й документи - KOI8-U, і grep у UTF-8
# локалі вважав би їх двійковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Build the active WSM layers without Guix: Pascal tools, host UI and UEFI kernel.
#
# Usage:
#   FPC=/path/to/fpc \
#   FPC_COMPILER=/path/to/ppcrossx64 \
#   FPC_RTL=/path/to/x86_64-embedded/rtl \
#   scripts/build-fpc-system.sh [OUTPUT_DIRECTORY]
#
# This is an assembly entrypoint, not yet a zero-to-bootstrapping compiler.
# The native and embedded FPC compilers are explicit inputs; no Python or Guix
# command is called by this script.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd -P)
OUT_ARG=${1:-"$ROOT/build/fpc-system"}
OUT=$(mkdir -p "$OUT_ARG" && cd "$OUT_ARG" && pwd -P)

FPC_BIN=${FPC:-fpc}
EMBEDDED_COMPILER=${FPC_COMPILER:-}
EMBEDDED_RTL=${FPC_RTL:-}

fail() {
  echo "fpc-system-build: $*" >&2
  exit 1
}

command -v "$FPC_BIN" >/dev/null 2>&1 || fail "native FPC is not available: $FPC_BIN"
[[ "$("$FPC_BIN" -iV)" == 3.3.1* ]] || \
  fail "native FPC 3.3.1 is required, got $("$FPC_BIN" -iV)"

[[ -n "$EMBEDDED_COMPILER" ]] || \
  fail "FPC_COMPILER must point to ppcrossx64 for the UEFI kernel"
[[ -x "$EMBEDDED_COMPILER" ]] || \
  fail "embedded compiler is not executable: $EMBEDDED_COMPILER"
[[ -d "$EMBEDDED_RTL" ]] || \
  fail "FPC_RTL must point to the x86_64-embedded RTL directory"

for tool in make bash ld nm objcopy sgdisk mkfs.vfat dd mcopy sha256sum; do
  command -v "$tool" >/dev/null 2>&1 || fail "required image/build tool is missing: $tool"
done

mkdir -p "$OUT/tools" "$OUT/ui" "$OUT/kernel"

# Native Pascal programs and Bazar. The Makefile is intentionally invoked with
# FPC explicitly so PATH cannot silently select a different compiler.
echo "FPC-SYSTEM 1/3: native Pascal tools"
make -C "$ROOT/tools/pascal" clean all \
  FPC="$FPC_BIN" FPCFLAGS='-Mobjfpc -Sh -O2 -vewn'
for program in wsm-hwcheck wsm-classify wsm-partition wsm-profile \
               wsm-preflight wsm-install bazar; do
  [[ -x "$ROOT/tools/pascal/$program" ]] || fail "tool was not built: $program"
  cp -f "$ROOT/tools/pascal/$program" "$OUT/tools/$program"
done

# Host UI. This is the same Pascal source shared with the kernel build.
echo "FPC-SYSTEM 2/3: host UI"
make -C "$ROOT/ui" clean all \
  FPC="$FPC_BIN" FPCFLAGS='-Mobjfpc -Sh -O2 -vewn' \
  EXE="$OUT/ui/vyshnia-m0"
[[ -x "$OUT/ui/vyshnia-m0" ]] || fail "host UI was not built"

# Freestanding UEFI kernel and FAT image. Image assembly uses ordinary POSIX
# binutils/filesystem tools; it does not invoke Guix or a second compiler.
echo "FPC-SYSTEM 3/3: embedded UEFI kernel"
FPC_HOST_COMPILER="$(command -v "$FPC_BIN")" \
  FPC_COMPILER="$EMBEDDED_COMPILER" FPC_RTL="$EMBEDDED_RTL" \
  bash "$ROOT/kernel/build-uefi-image.sh" "$OUT/kernel"
[[ -s "$OUT/kernel/wsm-k0-uefi.img" ]] || fail "UEFI image was not built"

{
  printf 'schema=wsm-fpc-system/1\n'
  printf 'native_fpc=%s\n' "$($FPC_BIN -iV)"
  printf 'embedded_fpc=%s\n' "$($EMBEDDED_COMPILER -iV 2>/dev/null || echo unknown)"
  printf 'source_commit=%s\n' "$(git -C "$ROOT" rev-parse HEAD)"
  printf 'native_tools_dir=%s\n' "$OUT/tools"
  printf 'host_ui=%s\n' "$OUT/ui/vyshnia-m0"
  printf 'uefi_image=%s\n' "$OUT/kernel/wsm-k0-uefi.img"
} > "$OUT/manifest.txt"
sha256sum "$OUT/tools"/* "$OUT/ui/vyshnia-m0" \
  "$OUT/kernel/kernel-x86_64" "$OUT/kernel/wsm-k0-uefi.img" \
  > "$OUT/SHA256SUMS"

cat <<EOF
FPC-SYSTEM=PASS
output=$OUT
manifest=$OUT/manifest.txt
checksums=$OUT/SHA256SUMS
EOF
