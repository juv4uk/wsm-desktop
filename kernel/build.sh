#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Pinned FPC x86_64-embedded compile + freestanding link. No QEMU claim here.
set -euo pipefail

KERNEL_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$KERNEL_DIR/.." && pwd)"
OUT="${WSM_KERNEL_OUT:-$KERNEL_DIR/build}"
ARCHIVE_NAME="fpc-3.3.1.x86_64-embedded.built.on.x86_64-linux.tar.gz"
BASE_URL="https://downloads.freepascal.org/fpc/snapshot/trunk/x86_64-embedded"
ARCHIVE_URL="$BASE_URL/$ARCHIVE_NAME"
README_URL="$BASE_URL/README-fpc-3.3.1.x86_64-embedded.built.on.x86_64-linux"
EXPECTED_SOURCE_COMMIT="84cd293940dea626e257f3dd0a903d9243fbae2c"
EXPECTED_ARCHIVE_SHA256="06fade988002dc867589a481e6cd716fda44594f069db8e3298b5dd3c7c75b7b"
EXPECTED_COMPILER_VERSION="3.3.1-22376-g84cd293940"

fail() {
  printf 'WSM-KERNEL-BUILD-FAIL: %s\n' "$1" >&2
  exit 1
}

mkdir -p "$OUT"
rm -rf "$OUT/toolchain" "$OUT/units" "$OUT/bin"
mkdir -p "$OUT/toolchain" "$OUT/units" "$OUT/bin"

timeout 180s curl --fail --location --retry 3 --retry-delay 2 \
  "$ARCHIVE_URL" -o "$OUT/$ARCHIVE_NAME"
actual_sha="$(sha256sum "$OUT/$ARCHIVE_NAME" | awk '{print $1}')"
[[ "$actual_sha" == "$EXPECTED_ARCHIVE_SHA256" ]] || fail "FPC archive SHA-256 mismatch"

timeout 60s curl --fail --location --retry 2 \
  "$README_URL" -o "$OUT/upstream-readme.txt"
grep -Fq "$EXPECTED_SOURCE_COMMIT" "$OUT/upstream-readme.txt" || fail "FPC source commit mismatch"

tar -xzf "$OUT/$ARCHIVE_NAME" -C "$OUT/toolchain"
COMPILER="$(find "$OUT/toolchain" -type f -name ppcrossx64 -print -quit)"
RTL_SYSTEM="$(find "$OUT/toolchain" -type f -path '*/x86_64-embedded/rtl/system.ppu' -print -quit)"
[[ -n "$COMPILER" ]] || fail "ppcrossx64 missing"
[[ -n "$RTL_SYSTEM" ]] || fail "x86_64-embedded RTL missing"
chmod +x "$COMPILER"
RTL_DIR="$(dirname "$RTL_SYSTEM")"
actual_version="$("$COMPILER" -iV | tr -d '\r')"
[[ "$actual_version" == "$EXPECTED_COMPILER_VERSION" ]] || fail "FPC version mismatch: $actual_version"

echo "FPC_VERSION=$actual_version"
echo "FPC_SOURCE_COMMIT=$EXPECTED_SOURCE_COMMIT"
echo "FPC_ARCHIVE_SHA256=$actual_sha"
echo "FPC_TARGET=x86_64-embedded"

"$COMPILER" -Tembedded -Px86_64 -n -Fu"$RTL_DIR" -Fu"$KERNEL_DIR/src" \
  -FU"$OUT/units" -FE"$OUT/bin" -Cn -O- -al \
  "$KERNEL_DIR/src/wsm.kernel_entry.pas" > "$OUT/compile.txt" 2>&1 || {
    cat "$OUT/compile.txt" >&2
    fail "embedded Pascal units did not compile"
  }

for object in wsm.bootinfo.o wsm.gop_surface.o wsm.kernel_entry.o; do
  [[ -s "$OUT/units/$object" ]] || fail "missing FPC object: $object"
done

as --64 "$KERNEL_DIR/src/entry.s" -o "$OUT/units/entry.o"
ld --gc-sections -m elf_x86_64 -T "$KERNEL_DIR/src/linker.ld" \
  -Map="$OUT/wsm-kernel.map" -o "$OUT/wsm-kernel.elf" \
  "$OUT/units/entry.o" \
  "$OUT/units/wsm.bootinfo.o" \
  "$OUT/units/wsm.gop_surface.o" \
  "$OUT/units/wsm.kernel_entry.o"

file "$OUT/wsm-kernel.elf" > "$OUT/elf-format.txt"
readelf -h "$OUT/wsm-kernel.elf" > "$OUT/elf-header.txt"
grep -Fq 'ELF64' "$OUT/elf-format.txt" || fail "kernel is not ELF64"
grep -Fq 'Advanced Micro Devices X86-64' "$OUT/elf-header.txt" || fail "kernel machine is not x86-64"
nm -u "$OUT/wsm-kernel.elf" > "$OUT/undefined-symbols.txt" 2>&1 || true
if [[ -s "$OUT/undefined-symbols.txt" ]]; then
  cat "$OUT/undefined-symbols.txt" >&2
  fail "freestanding kernel contains undefined symbols"
fi

echo "FPC_EMBEDDED_UNIT_COMPILE=PASS"
echo "FREESTANDING_LINK=PASS"
echo "FINAL_UNDEFINED_SYMBOLS=NONE"
echo "UEFI_QEMU_BOOT=NOT_RUN"
