#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Package the existing FPC K0 UEFI FAT image as an EFI El Torito ISO.
#
# Usage:
#   scripts/build-fpc-iso.sh kernel/out build/fpc-iso
#   scripts/build-fpc-iso.sh build/fpc-system build/fpc-iso
#
# The input may be either the kernel output directory or the parent FPC
# system-build directory. This script packages existing artifacts; it does
# not compile the kernel or claim to produce a complete desktop distribution.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd -P)
INPUT_ARG=${1:-"$ROOT/kernel/out"}
OUTPUT_ARG=${2:-"$ROOT/build/fpc-iso"}

fail() {
  echo "fpc-iso: $*" >&2
  exit 1
}

[[ -d "$INPUT_ARG" ]] || fail "input build directory does not exist: $INPUT_ARG"
mkdir -p "$OUTPUT_ARG"
INPUT_DIR=$(cd "$INPUT_ARG" && pwd -P)
OUTPUT_DIR=$(cd "$OUTPUT_ARG" && pwd -P)

if [[ -f "$INPUT_DIR/kernel/esp.fat" ]]; then
  SYSTEM_DIR=$INPUT_DIR
  KERNEL_DIR="$INPUT_DIR/kernel"
else
  KERNEL_DIR=$INPUT_DIR
  SYSTEM_DIR=$INPUT_DIR
  if [[ -f "$INPUT_DIR/../manifest.txt" ]]; then
    SYSTEM_DIR=$(cd "$INPUT_DIR/.." && pwd -P)
  fi
fi

ESP_IMAGE="$KERNEL_DIR/esp.fat"
DISK_IMAGE="$KERNEL_DIR/wsm-k0-uefi.img"
KERNEL_ELF="$KERNEL_DIR/kernel-x86_64"
TOOLCHAIN_LOCK="$ROOT/kernel/toolchain.lock"

for path in "$ESP_IMAGE" "$DISK_IMAGE" "$KERNEL_ELF" "$TOOLCHAIN_LOCK"; do
  [[ -s "$path" ]] || fail "required build input is missing or empty: $path"
done

for tool in xorriso mdir dd cmp sha256sum stat wc date sed git mktemp find touch; do
  command -v "$tool" >/dev/null 2>&1 || fail "required tool is missing: $tool"
done

ESP_BYTES=$(stat -c '%s' "$ESP_IMAGE")
(( ESP_BYTES > 0 )) || fail "EFI system partition image is empty"
(( ESP_BYTES % 512 == 0 )) || fail "EFI system partition image is not sector-aligned"
# El Torito EFI load-size is limited to 65535 512-byte blocks.
(( ESP_BYTES <= 33553920 )) || fail "EFI boot image exceeds the El Torito limit (65535 sectors)"

mdir -i "$ESP_IMAGE" ::/EFI/BOOT/BOOTX64.EFI >/dev/null \
  || fail "ESP does not contain EFI/BOOT/BOOTX64.EFI"
mdir -i "$ESP_IMAGE" ::/kernel-x86_64 >/dev/null \
  || fail "ESP does not contain /kernel-x86_64"

ESP_SECTORS=$((ESP_BYTES / 512))
DISK_BYTES=$(stat -c '%s' "$DISK_IMAGE")
REQUIRED_DISK_BYTES=$(((2048 + ESP_SECTORS) * 512))
(( DISK_BYTES >= REQUIRED_DISK_BYTES )) \
  || fail "UEFI disk image is too small to contain the EFI partition"

SOURCE_DATE_EPOCH=${SOURCE_DATE_EPOCH:-315532800}
case "$SOURCE_DATE_EPOCH" in
  ''|*[!0-9]*) fail "SOURCE_DATE_EPOCH must be a non-negative integer" ;;
esac
ISO_DATE=$(date -u -d "@$SOURCE_DATE_EPOCH" '+%Y%m%d%H%M%S00') \
  || fail "cannot convert SOURCE_DATE_EPOCH to an ISO timestamp"

SOURCE_COMMIT=${SOURCE_COMMIT:-$(git -C "$ROOT" rev-parse HEAD 2>/dev/null || printf 'unknown')}
NATIVE_FPC_VERSION=${FPC_VERSION:-unknown}
if [[ "$NATIVE_FPC_VERSION" == unknown ]]; then
  FPC_BIN=${FPC:-fpc}
  if command -v "$FPC_BIN" >/dev/null 2>&1; then
    NATIVE_FPC_VERSION=$("$FPC_BIN" -iV 2>/dev/null || printf 'unknown')
  fi
fi
EMBEDDED_FPC_VERSION=$(sed -n 's/^compiler_version=//p' "$TOOLCHAIN_LOCK" | sed -n '1p')
TOOLCHAIN_SHA256=$(sha256sum "$TOOLCHAIN_LOCK" | sed -n 's/ .*//p')
ESP_SHA256=$(sha256sum "$ESP_IMAGE" | sed -n 's/ .*//p')
DISK_SHA256=$(sha256sum "$DISK_IMAGE" | sed -n 's/ .*//p')
KERNEL_SHA256=$(sha256sum "$KERNEL_ELF" | sed -n 's/ .*//p')
XORRISO_VERSION=$(xorriso -version 2>&1 | sed -n '1p')

for target in \
  "$OUTPUT_DIR/wsm-fpc-uefi-preview.iso" \
  "$OUTPUT_DIR/manifest.txt" \
  "$OUTPUT_DIR/SHA256SUMS" \
  "$OUTPUT_DIR/eltorito-report.txt"; do
  [[ ! -e "$target" && ! -L "$target" ]] || fail "refusing to overwrite existing output: $target"
done

WORK=$(mktemp -d "$OUTPUT_DIR/.fpc-iso.XXXXXX")
trap 'rm -rf "$WORK"' EXIT
STAGE="$WORK/root"
mkdir -p "$STAGE/EFI/BOOT" "$STAGE/WSM"

cp "$ESP_IMAGE" "$STAGE/EFI/BOOT/efiboot.img"
cp "$DISK_IMAGE" "$STAGE/WSM/wsm-k0-uefi.img"
cp "$KERNEL_ELF" "$STAGE/WSM/kernel-x86_64"
cp "$TOOLCHAIN_LOCK" "$STAGE/WSM/toolchain.lock"

if [[ -s "$SYSTEM_DIR/manifest.txt" ]]; then
  cp "$SYSTEM_DIR/manifest.txt" "$STAGE/WSM/system-build-manifest.txt"
fi
if [[ -s "$SYSTEM_DIR/SHA256SUMS" ]]; then
  cp "$SYSTEM_DIR/SHA256SUMS" "$STAGE/WSM/system-build-SHA256SUMS"
fi

cat > "$STAGE/WSM/manifest.txt" <<EOF
schema=wsm-fpc-uefi-preview/1
artifact=wsm-fpc-uefi-preview.iso
format=ISO9660
boot=UEFI-El-Torito-EFI-no-emulation
architecture=x86_64
source_commit=$SOURCE_COMMIT
source_date_epoch=$SOURCE_DATE_EPOCH
native_fpc_version=$NATIVE_FPC_VERSION
embedded_fpc_version=$EMBEDDED_FPC_VERSION
embedded_toolchain_lock_sha256=$TOOLCHAIN_SHA256
efi_partition_bytes=$ESP_BYTES
efi_partition_sha256=$ESP_SHA256
uefi_disk_image_bytes=$DISK_BYTES
uefi_disk_image_sha256=$DISK_SHA256
kernel_elf_sha256=$KERNEL_SHA256
xorriso_version=$XORRISO_VERSION
EOF

(
  cd "$STAGE"
  sha256sum EFI/BOOT/efiboot.img WSM/wsm-k0-uefi.img WSM/kernel-x86_64 \
    > WSM/SHA256SUMS
)

# The standalone ESP is the El Torito EFI boot image. The same FAT bytes are
# embedded at LBA 2048 in the raw GPT image; prove the two inputs agree before
# producing the optical image.
dd if="$DISK_IMAGE" of="$WORK/esp-from-disk.fat" bs=512 skip=2048 \
  count="$ESP_SECTORS" status=none
cmp -s "$ESP_IMAGE" "$WORK/esp-from-disk.fat" \
  || fail "standalone ESP differs from the EFI partition embedded in the disk image"

# xorrisofs 1.5.6 does not expose the generic file-date switch in -as mkisofs.
# Normalize every staged mtime directly. SOURCE_DATE_EPOCH then fixes volume
# dates and xorriso's remaining generated timestamps.
find "$STAGE" -exec touch -d "@$SOURCE_DATE_EPOCH" {} +

SOURCE_DATE_EPOCH="$SOURCE_DATE_EPOCH" TZ=UTC LC_ALL=C MKISOFSRC=/dev/null \
  xorriso -no_rc -as mkisofs \
    -iso-level 3 -R -J -V WSM_FPC_PREVIEW -A "WSM Desktop" -p WSM \
    --modification-date="$ISO_DATE" \
    -o "$WORK/wsm-fpc-uefi-preview.iso" \
    -e EFI/BOOT/efiboot.img -no-emul-boot \
    "$STAGE" >"$WORK/xorriso-build.log" 2>&1 \
  || {
    cat "$WORK/xorriso-build.log" >&2
    fail "xorriso could not create the UEFI ISO"
  }

xorriso -no_rc -indev "$WORK/wsm-fpc-uefi-preview.iso" \
  -report_el_torito plain > "$WORK/eltorito-report.txt" 2>&1 \
  || fail "cannot inspect the generated El Torito catalog"
grep -Eiq 'UEFI|EFI' "$WORK/eltorito-report.txt" \
  || fail "El Torito catalog does not report an EFI boot entry"

xorriso -no_rc -osirrox on -indev "$WORK/wsm-fpc-uefi-preview.iso" \
  -extract /EFI/BOOT/efiboot.img "$WORK/extracted-esp.fat" \
  >"$WORK/xorriso-extract.log" 2>&1 \
  || {
    cat "$WORK/xorriso-extract.log" >&2
    fail "cannot extract the EFI boot image from the generated ISO"
  }
cmp -s "$ESP_IMAGE" "$WORK/extracted-esp.fat" \
  || fail "EFI El Torito image differs from the validated input ESP"

xorriso -no_rc -osirrox on -indev "$WORK/wsm-fpc-uefi-preview.iso" \
  -extract /WSM/wsm-k0-uefi.img "$WORK/extracted-disk.img" \
  >"$WORK/xorriso-disk-extract.log" 2>&1 \
  || fail "cannot extract the raw UEFI disk image from the ISO"
cmp -s "$DISK_IMAGE" "$WORK/extracted-disk.img" \
  || fail "raw UEFI disk image changed during ISO packaging"

ISO_SIZE_BYTES=$(stat -c '%s' "$WORK/wsm-fpc-uefi-preview.iso")
ISO_SHA256=$(sha256sum "$WORK/wsm-fpc-uefi-preview.iso" | sed -n 's/ .*//p')
{
  cat "$STAGE/WSM/manifest.txt"
  printf 'iso_size_bytes=%s\n' "$ISO_SIZE_BYTES"
  printf 'iso_sha256=%s\n' "$ISO_SHA256"
} > "$WORK/manifest.txt"

(
  cd "$WORK"
  sha256sum wsm-fpc-uefi-preview.iso manifest.txt eltorito-report.txt \
    > SHA256SUMS
)

mv -f "$WORK/wsm-fpc-uefi-preview.iso" "$OUTPUT_DIR/wsm-fpc-uefi-preview.iso"
mv -f "$WORK/manifest.txt" "$OUTPUT_DIR/manifest.txt"
mv -f "$WORK/SHA256SUMS" "$OUTPUT_DIR/SHA256SUMS"
mv -f "$WORK/eltorito-report.txt" "$OUTPUT_DIR/eltorito-report.txt"

echo "WSM_FPC_ISO=PASS"
echo "iso=$OUTPUT_DIR/wsm-fpc-uefi-preview.iso"
echo "size_bytes=$ISO_SIZE_BYTES"
echo "sha256=$ISO_SHA256"
echo "manifest=$OUTPUT_DIR/manifest.txt"
echo "checksums=$OUTPUT_DIR/SHA256SUMS"
