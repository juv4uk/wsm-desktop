#!/usr/bin/env bash
# Байти, а не локаль: джерела й документи - KOI8-U, ╕ grep у UTF-8
# локал╕ вважав би ╖х дв╕йковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88, artifacts/bootx64.efi + src/bootloader-config.bin.
# Fetch immutable EFI inputs and verify their Git blob IDs.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
COMMIT=f5b78005d448d91bb3f1e3688e49cd47bc49ea88
BASE="https://raw.githubusercontent.com/juv4uk/wsm-os-lisp/$COMMIT"
OUT="$ROOT/kernel/boot"
mkdir -p "$OUT"
curl --fail --location --retry 3 "$BASE/artifacts/bootx64.efi" -o "$OUT/BOOTX64.EFI"
curl --fail --location --retry 3 "$BASE/src/bootloader-config.bin" -o "$OUT/bootloader-config.bin"
efi_sha=$(git hash-object "$OUT/BOOTX64.EFI")
cfg_sha=$(git hash-object "$OUT/bootloader-config.bin")
[[ "$efi_sha" == "6178ad2aec669fa0727552c37c5bd16d7fa81ef4" ]] || {
  echo "bootloader blob mismatch: $efi_sha" >&2; exit 1;
}
[[ "$cfg_sha" == "3eec812997bbd748b9fb8ae5dd9694985f32181b" ]] || {
  echo "boot config blob mismatch: $cfg_sha" >&2; exit 1;
}
echo "K0_BOOTLOADER_BLOB=PASS $efi_sha"
echo "K0_BOOT_CONFIG_BLOB=PASS $cfg_sha"
