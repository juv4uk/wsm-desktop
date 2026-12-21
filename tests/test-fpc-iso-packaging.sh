#!/usr/bin/env bash
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd -P)
PACKAGER="$ROOT/scripts/build-fpc-iso.sh"
fail() {
  echo "fpc-iso-test: $*" >&2
  exit 1
}

for tool in xorriso mkfs.vfat mmd mcopy mdir truncate dd cmp sha256sum grep; do
  command -v "$tool" >/dev/null 2>&1 || fail "required test tool is missing: $tool"
done

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
BUILD="$WORK/kernel-out"
FATROOT="$WORK/fat-root"
mkdir -p "$BUILD" "$FATROOT/EFI/BOOT"

# Fixture EFI loader and kernel payload. Their bytes are intentionally tiny:
# this test validates packaging/catalogue integrity, not runtime bootability.
printf 'MZ\x90\x00WSM-EFI-FIXTURE\n' > "$FATROOT/EFI/BOOT/BOOTX64.EFI"
printf 'WSM-KERNEL-FIXTURE\n' > "$FATROOT/kernel-x86_64"
touch -t 198001010000 "$FATROOT/EFI/BOOT/BOOTX64.EFI" "$FATROOT/kernel-x86_64"

truncate -s 1440K "$BUILD/esp.fat"
mkfs.vfat --invariant -F 12 "$BUILD/esp.fat" >/dev/null
mmd -i "$BUILD/esp.fat" ::/EFI
mmd -i "$BUILD/esp.fat" ::/EFI/BOOT
mcopy -m -i "$BUILD/esp.fat" "$FATROOT/EFI/BOOT/BOOTX64.EFI" ::/EFI/BOOT/
mcopy -m -i "$BUILD/esp.fat" "$FATROOT/kernel-x86_64" ::/

# Match the builder's ESP placement: LBA 2048 in the raw image.
truncate -s 4M "$BUILD/wsm-k0-uefi.img"
dd if="$BUILD/esp.fat" of="$BUILD/wsm-k0-uefi.img" bs=512 seek=2048 \
  conv=notrunc status=none
printf 'WSM-KERNEL-ELF-FIXTURE\n' > "$BUILD/kernel-x86_64"

OUT1="$WORK/out-1"
OUT2="$WORK/out-2"
SOURCE_DATE_EPOCH=315532800 FPC_VERSION=3.3.1 \
  bash "$PACKAGER" "$BUILD" "$OUT1"
SOURCE_DATE_EPOCH=315532800 FPC_VERSION=3.3.1 \
  bash "$PACKAGER" "$BUILD" "$OUT2"

ISO1="$OUT1/wsm-fpc-uefi-preview.iso"
ISO2="$OUT2/wsm-fpc-uefi-preview.iso"
[[ -s "$ISO1" && -s "$ISO2" ]] || fail "packager did not create both ISO images"
cmp -s "$ISO1" "$ISO2" || fail "same inputs and SOURCE_DATE_EPOCH produced different ISO bytes"

(
  cd "$OUT1"
  sha256sum --check SHA256SUMS
)
grep -Fq 'format=ISO9660' "$OUT1/manifest.txt" || fail "manifest omits ISO format"
grep -Fq 'boot=UEFI-El-Torito-EFI-no-emulation' "$OUT1/manifest.txt" \
  || fail "manifest omits UEFI El Torito boot mode"
grep -Fq 'native_fpc_version=3.3.1' "$OUT1/manifest.txt" \
  || fail "manifest omits the selected native FPC version"
grep -Fq "iso_size_bytes=$(stat -c '%s' "$ISO1")" "$OUT1/manifest.txt" \
  || fail "manifest ISO size does not match the output"
grep -Eiq 'UEFI|EFI' "$OUT1/eltorito-report.txt" \
  || fail "xorriso does not report an EFI El Torito entry"

# Missing inputs must fail closed; a test that only checks the happy path is
# insufficient for release packaging.
mkdir -p "$WORK/invalid-input"
if bash "$PACKAGER" "$WORK/invalid-input" "$WORK/invalid-out" >/dev/null 2>&1; then
  fail "packager accepted an input directory with no boot artifacts"
fi

echo "WSM_FPC_ISO_PACKAGING_SELFTEST=PASS"
