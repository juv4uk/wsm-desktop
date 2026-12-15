#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Build-only K0: pinned FPC embedded UNIT compile + freestanding ELF link.
# This script does NOT claim UEFI/QEMU boot or a Cherry desktop render.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${WSM_KERNEL_K0_OUT:-$ROOT/target/kernel-k0}"
CACHE="$OUT/toolchain"
INSTALL="$CACHE/install"
UNITS="$OUT/units"
BIN="$OUT/bin"

ARCHIVE_NAME="fpc-3.3.1.x86_64-embedded.built.on.x86_64-linux.tar.gz"
BASE_URL="https://downloads.freepascal.org/fpc/snapshot/trunk/x86_64-embedded"
ARCHIVE_URL="$BASE_URL/$ARCHIVE_NAME"
README_URL="$BASE_URL/README-fpc-3.3.1.x86_64-embedded.built.on.x86_64-linux"

# Exact pin copied from wsm-os-lisp/scripts/probe-fpc-embedded.sh at
# f5b78005d448d91bb3f1e3688e49cd47bc49ea88. Never follow the moving URL
# without checking archive, source, build and compiler identities.
EXPECTED_ARCHIVE_SHA256="06fade988002dc867589a481e6cd716fda44594f069db8e3298b5dd3c7c75b7b"
EXPECTED_SOURCE_COMMIT="84cd293940dea626e257f3dd0a903d9243fbae2c"
EXPECTED_BUILD_COMMIT="712d9f81225c1da6d5e5feb3922d71f18df33778"
EXPECTED_COMPILER_VERSION="3.3.1-22376-g84cd293940"

fail() {
  printf 'KERNEL_K0_FAIL: %s\n' "$*" >&2
  exit 1
}

for tool in curl sha256sum tar find awk grep as ld nm readelf file; do
  command -v "$tool" >/dev/null 2>&1 || fail "missing required tool: $tool"
done

[[ "$(uname -m)" == "x86_64" ]] || fail "pinned cross-compiler archive requires an x86_64 Linux runner"

mkdir -p "$CACHE" "$INSTALL" "$UNITS" "$BIN"

if [[ ! -s "$CACHE/$ARCHIVE_NAME" ]]; then
  curl --fail --location --retry 2 --retry-delay 2 \
    "$ARCHIVE_URL" -o "$CACHE/$ARCHIVE_NAME"
fi

printf '%s  %s\n' "$EXPECTED_ARCHIVE_SHA256" "$CACHE/$ARCHIVE_NAME" |
  sha256sum --check --status || fail "FPC archive SHA-256 differs from the recorded pin"

if [[ ! -s "$CACHE/upstream-readme.txt" ]]; then
  curl --fail --location --retry 2 --retry-delay 2 \
    "$README_URL" -o "$CACHE/upstream-readme.txt"
fi

grep -Fq "$EXPECTED_SOURCE_COMMIT" "$CACHE/upstream-readme.txt" ||
  fail "FPC source commit differs from the recorded pin"
grep -Fq "$EXPECTED_BUILD_COMMIT" "$CACHE/upstream-readme.txt" ||
  fail "FPC build commit differs from the recorded pin"

if [[ ! -x "$INSTALL/bin/x86_64-linux/ppcrossx64" ]]; then
  tar -xzf "$CACHE/$ARCHIVE_NAME" -C "$INSTALL"
fi

COMPILER="$INSTALL/bin/x86_64-linux/ppcrossx64"
RTL_DIR="$INSTALL/units/x86_64-embedded/rtl"
[[ -x "$COMPILER" ]] || fail "pinned ppcrossx64 compiler is missing"
[[ -d "$RTL_DIR" ]] || fail "pinned embedded RTL is missing"

"$COMPILER" -iVDW > "$CACHE/compiler-version.txt" 2>&1
grep -Fq "$EXPECTED_COMPILER_VERSION" "$CACHE/compiler-version.txt" ||
  fail "compiler binary version differs from the recorded pin"

rm -rf "$UNITS" "$BIN"
mkdir -p "$UNITS" "$BIN"

"$COMPILER" -Tembedded -Px86_64 -n \
  -Fu"$RTL_DIR" -Fu"$ROOT/kernel/src" -Fu"$UNITS" \
  -FU"$UNITS" -FE"$BIN" -Cn -O- -al \
  "$ROOT/kernel/src/wsm.kernel.pas" > "$OUT/fpc-compile.log" 2>&1 ||
  { cat "$OUT/fpc-compile.log" >&2; fail "embedded Pascal UNIT compile failed"; }

for object in wsm.kernel.o wsm.bootinfo.o wsm.gop_surface.o; do
  [[ -s "$UNITS/$object" ]] || fail "expected Pascal object missing: $object"
done

as --64 "$ROOT/kernel/src/entry.s" -o "$UNITS/entry.o"
ld -m elf_x86_64 --gc-sections \
  -T "$ROOT/kernel/linker.ld" \
  -Map="$OUT/kernel.map" \
  "$UNITS/entry.o" \
  "$UNITS/wsm.kernel.o" \
  "$UNITS/wsm.bootinfo.o" \
  "$UNITS/wsm.gop_surface.o" \
  -o "$BIN/wsm-kernel-k0.elf"

[[ -s "$BIN/wsm-kernel-k0.elf" ]] || fail "linked ELF is missing"
readelf -h "$BIN/wsm-kernel-k0.elf" > "$OUT/elf-header.txt"
file "$BIN/wsm-kernel-k0.elf" > "$OUT/elf-file.txt"
nm -u "$BIN/wsm-kernel-k0.elf" > "$OUT/undefined-symbols.txt" 2>&1 || true
[[ ! -s "$OUT/undefined-symbols.txt" ]] ||
  { cat "$OUT/undefined-symbols.txt" >&2; fail "final ELF has unresolved symbols"; }

nm -n "$BIN/wsm-kernel-k0.elf" > "$OUT/symbols.txt"
grep -Eq '[[:space:]]_start$' "$OUT/symbols.txt" ||
  fail "ELF entry symbol _start is missing"
grep -Eq '[[:space:]]wsm_kernel_main$' "$OUT/symbols.txt" ||
  fail "FPC kernel entry wsm_kernel_main is missing"

sha256sum "$BIN/wsm-kernel-k0.elf" > "$OUT/kernel.sha256"
printf 'KERNEL_K0_BUILD=PASS\n'
printf 'FPC_VERSION=%s\n' "$EXPECTED_COMPILER_VERSION"
printf 'ELF=%s\n' "$BIN/wsm-kernel-k0.elf"
printf 'UNDEFINED_SYMBOLS=NONE\n'
printf 'QEMU_BOOT=NOT_RUN\n'
printf 'CHERRY_DESKTOP_RENDER=NOT_IMPLEMENTED\n'
