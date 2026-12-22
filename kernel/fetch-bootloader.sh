#!/usr/bin/env bash
# Байти, а не локаль: джерела й документи - KOI8-U, і grep у UTF-8
# локалі вважав би їх двійковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88, src/bootloader-config.bin.
# Отримати шаблон конфігу й звірити його Git blob ID. Сам BOOTX64.EFI
# тепер збирається з kernel/loader, чужий не завантажується.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
COMMIT=f5b78005d448d91bb3f1e3688e49cd47bc49ea88
BASE="https://raw.githubusercontent.com/juv4uk/wsm-os-lisp/$COMMIT"
OUT="$ROOT/kernel/boot"
mkdir -p "$OUT"
curl --fail --location --retry 3 "$BASE/src/bootloader-config.bin" -o "$OUT/bootloader-config.bin"
cfg_sha=$(git hash-object "$OUT/bootloader-config.bin")
[[ "$cfg_sha" == "3eec812997bbd748b9fb8ae5dd9694985f32181b" ]] || {
  echo "boot config blob mismatch: $cfg_sha" >&2; exit 1;
}
echo "K0_BOOT_CONFIG_BLOB=PASS $cfg_sha"
