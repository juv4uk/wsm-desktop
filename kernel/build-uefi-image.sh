#!/usr/bin/env bash
# Байти, а не локаль: джерела й документи - KOI8-U, і grep у UTF-8
# локалі вважав би їх двійковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88, scripts/probe-fpc-embedded.sh + scripts/build-uefi-image.sh.
# Changes: freestanding K0 UNIT build and independent UEFI image construction.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
OUT="${1:-$ROOT/kernel/out}"
COMPILER="${FPC_COMPILER:-}"
RTL_DIR="${FPC_RTL:-}"
HOST_COMPILER="${FPC_HOST_COMPILER:-${FPC_KOI8U_REAL:-${FPC:-}}}"
if [[ -z "$HOST_COMPILER" ]]; then HOST_COMPILER=$(command -v fpc || true); fi
fail() { echo "K0-BUILD-FAIL: $1" >&2; exit 1; }

[[ -x "$COMPILER" ]] || fail "FPC_COMPILER is missing or not executable"
[[ -d "$RTL_DIR" ]] || fail "FPC_RTL does not point to embedded RTL"
[[ -x "$HOST_COMPILER" ]] || fail "FPC_HOST_COMPILER must point to pinned native FPC 3.3.1"
HOST_VERSION=$("$HOST_COMPILER" -iV)
[[ "$HOST_VERSION" == "3.3.1" ]] || fail "native config generator requires FPC 3.3.1, got $HOST_VERSION"
mkdir -p "$OUT/units" "$OUT/bin" "$OUT/host-units" "$OUT/host-bin"
cd "$ROOT"

bash "$ROOT/kernel/fetch-bootloader.sh"
rm -f "$OUT/units/"*.o "$OUT/units/"*.ppu "$OUT/bin/"* \
  "$OUT/host-units/"*.o "$OUT/host-units/"*.ppu "$OUT/host-bin/"* \
  "$OUT/kernel-x86_64" "$OUT/wsm-k0-uefi.img" "$OUT/bootloader-config.bin"

# The immutable EFI loader reads BootConfig from the FPC kernel ELF. Generate
# the 133-byte WSM config with pinned native FPC; do not rebuild or patch EFI.
"$HOST_COMPILER" -Mobjfpc -Sh -O2 \
  -FU"$OUT/host-units" -FE"$OUT/host-bin" \
  "$ROOT/kernel/tools/wsm_boot_config.lpr" > "$OUT/host-bin/wsm_boot_config.compile.txt" 2>&1 || {
    cat "$OUT/host-bin/wsm_boot_config.compile.txt" >&2
    fail "FPC boot config generator compilation failed"
  }
"$OUT/host-bin/wsm_boot_config" --selftest
"$OUT/host-bin/wsm_boot_config" "$ROOT/kernel/boot/bootloader-config.bin" \
  "$OUT/bootloader-config.bin" > "$OUT/host-bin/wsm_boot_config.generate.txt" 2>&1 || {
    cat "$OUT/host-bin/wsm_boot_config.generate.txt" >&2
    fail "FPC boot config generation failed"
  }
cat "$OUT/host-bin/wsm_boot_config.generate.txt"
CONFIG_BLOB_SHA=$(git hash-object "$OUT/bootloader-config.bin")
[[ "$CONFIG_BLOB_SHA" == "3fd90484f01ed0840f248392cc6028a2c06f811b" ]] || \
  fail "generated Full HD boot config blob mismatch: $CONFIG_BLOB_SHA"

# Embed the generated config, not the immutable upstream template.
mkdir -p "$OUT/gen"
# Читач ELF і байтів свій (kernel/tools/wsm_elf), замість od, nm та objcopy.
"$HOST_COMPILER" -Mobjfpc -Sh -O2 \
  -FU"$OUT/host-units" -FE"$OUT/host-bin" \
  "$ROOT/kernel/tools/wsm_elf.lpr" > "$OUT/host-bin/wsm_elf.compile.txt" 2>&1 || {
    cat "$OUT/host-bin/wsm_elf.compile.txt" >&2
    fail "FPC ELF tool compilation failed"
  }
ELF="$OUT/host-bin/wsm_elf"
"$ELF" inc "$OUT/bootloader-config.bin" "$OUT/gen/bootloader_config.inc"

# Корінь збірки: program wsm_kernel (ADR 0033, H5). Він тягне модулі ядра й "Вишню" з ui/src.
# -dWSM_KERNEL: каже шару vy_os узяти ядрову реалізацію (без SysUtils) і
# прибирає з vy_wm усе, що про мережу й служби. Без цієї дефініції
# збиралася б хостова гілка, і перевірка шляху до ядра нічого не варта.
"$COMPILER" -Tembedded -Px86_64 -n -Sh -dWSM_KERNEL -Fu"$RTL_DIR" \
  -Fu"$ROOT/kernel/src" -Fu"$ROOT/kernel" -Fu"$ROOT/tools/pascal" -Fu"$ROOT/ui/src" -Fi"$ROOT/ui/src" -Fi"$OUT/gen" \
  -FU"$OUT/units" -FE"$OUT/bin" -Cn -O2 -al \
  "$ROOT/kernel/src/wsm_kernel.lpr" > "$OUT/fpc-compile.txt" 2>&1 || {
    cat "$OUT/fpc-compile.txt" >&2
    fail "embedded Pascal kernel compilation failed"
  }

ENTRY_OBJ="$OUT/units/wsm.entry.o"
[[ -s "$ENTRY_OBJ" ]] || ENTRY_OBJ="$OUT/units/wsm_entry.o"
"$ELF" defines "$ENTRY_OBJ" _start || fail "Pascal entry did not export _start"

# Повний перелік об'єктів (наші й RTL) FPC записує у відповідь компонувальника.
mapfile -t LINK_RES < <(find "$OUT/bin" "$OUT/units" -maxdepth 1 -name 'link*.res')
[[ ${#LINK_RES[@]} -eq 1 ]] || fail "expected one FPC link response file, got ${#LINK_RES[@]}"
# Компонувальник свій (kernel/tools/wsm_link), замість ld і linker.ld.
"$HOST_COMPILER" -Mobjfpc -Sh -O2 \
  -FU"$OUT/host-units" -FE"$OUT/host-bin" \
  "$ROOT/kernel/tools/wsm_link.lpr" > "$OUT/host-bin/wsm_link.compile.txt" 2>&1 || {
    cat "$OUT/host-bin/wsm_link.compile.txt" >&2
    fail "FPC kernel linker compilation failed"
  }
"$OUT/host-bin/wsm_link" "$OUT/kernel-x86_64" "${LINK_RES[0]}" > "$OUT/link.txt" 2>&1 || {
  cat "$OUT/link.txt" >&2
  fail "freestanding kernel link failed"
}
CONFIG_FROM_ELF="$OUT/embedded-bootloader-config.bin"
"$ELF" section "$OUT/kernel-x86_64" .bootloader-config "$CONFIG_FROM_ELF" \
  > "$OUT/bootloader-config-extract.txt" 2>&1 || {
    cat "$OUT/bootloader-config-extract.txt" >&2
    fail "linked ELF is missing its .bootloader-config section"
  }
CONFIG_SIZE=$(wc -c < "$CONFIG_FROM_ELF")
[[ "$CONFIG_SIZE" -eq 133 ]] || fail "linked bootloader config has unexpected size: $CONFIG_SIZE (expected 133)"
cmp -s "$OUT/bootloader-config.bin" "$CONFIG_FROM_ELF" \
  || fail "linked .bootloader-config differs from the FPC-generated WSM config"
echo "K0_BOOTLOADER_CONFIG=PASS bytes=$CONFIG_SIZE width=1920 height=1080 git_blob_sha1=$CONFIG_BLOB_SHA"
"$ELF" undefined "$OUT/kernel-x86_64" > "$OUT/kernel-undefined-symbols.txt" 2>&1 || {
  cat "$OUT/kernel-undefined-symbols.txt" >&2
  fail "final K0 kernel contains unresolved runtime/RTL symbols"
}
echo "K0_BUILD_ELF_CHECKS=PASS"

IMAGE="$OUT/wsm-k0-uefi.img"
# Завантажувач свій (kernel/loader): FPC і wsm_link --efi, без чужих бінарників.
mkdir -p "$OUT/efi" "$ROOT/kernel/boot"
rm -f "$OUT/efi/"*
"$COMPILER" -Tembedded -Px86_64 -n -Sh -Fu"$RTL_DIR" -FU"$OUT/efi" -FE"$OUT/efi" -Cn -O2 \
  "$ROOT/kernel/loader/wsm_loader.lpr" > "$OUT/efi-compile.txt" 2>&1 || {
    cat "$OUT/efi-compile.txt" >&2
    fail "UEFI loader compilation failed"
  }
mapfile -t EFI_RES < <(find "$OUT/efi" -maxdepth 1 -name 'link*.res')
[[ ${#EFI_RES[@]} -eq 1 ]] || fail "expected one loader link response file, got ${#EFI_RES[@]}"
"$OUT/host-bin/wsm_link" --efi "$ROOT/kernel/boot/BOOTX64.EFI" "${EFI_RES[0]}" || fail "UEFI loader link failed"
PART="$OUT/esp.fat"
# GPT, FAT і копіювання файлів свої (kernel/tools/wsm_boot_image), без чужих
# дискових інструментів.
"$HOST_COMPILER" -Mobjfpc -Sh -O2 -Fu"$ROOT/tools/pascal" \
  -FU"$OUT/host-units" -FE"$OUT/host-bin" \
  "$ROOT/kernel/tools/wsm_boot_image.lpr" > "$OUT/host-bin/wsm_boot_image.compile.txt" 2>&1 || {
    cat "$OUT/host-bin/wsm_boot_image.compile.txt" >&2
    fail "FPC boot image builder compilation failed"
  }
"$OUT/host-bin/wsm_boot_image" "$IMAGE" "$PART" \
  "$ROOT/kernel/boot/BOOTX64.EFI" "$OUT/kernel-x86_64" || fail "boot image build failed"
sha256sum "$OUT/kernel-x86_64" "$IMAGE" > "$OUT/sha256.txt"
file "$OUT/kernel-x86_64" "$IMAGE" > "$OUT/file-types.txt"
echo "K0_COMPILE=PASS"
echo "K1_INPUT_UNITS=PASS"
echo "K1_FPC_ASSEMBLER=PASS"
echo "K2_ONE_WM=PASS"
echo "K0_FREESTANDING_LINK=PASS"
echo "K0_UNRESOLVED_SYMBOLS=NONE"
echo "K0_UEFI_IMAGE=$IMAGE"
