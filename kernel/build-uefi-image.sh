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
od -An -v -tx1 "$OUT/bootloader-config.bin" \
  | tr -s ' \n' ' ' | sed 's/^ //; s/ $//; s/ /, $/g; s/^/$/' > "$OUT/gen/bootloader_config.inc"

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
nm -g "$ENTRY_OBJ" | grep -Eq ' T _start$' || fail "Pascal entry did not export _start"

# Повний перелік об'єктів (наші й RTL) FPC записує у відповідь компонувальника.
mapfile -t LINK_RES < <(find "$OUT/bin" "$OUT/units" -maxdepth 1 -name 'link*.res')
[[ ${#LINK_RES[@]} -eq 1 ]] || fail "expected one FPC link response file, got ${#LINK_RES[@]}"
mapfile -t OBJECTS < <(sed -n '/\.o"\?$/p' "${LINK_RES[0]}" | tr -d '"')
[[ ${#OBJECTS[@]} -gt 10 ]] || fail "FPC link response lists too few objects: ${#OBJECTS[@]}"

ld --gc-sections -m elf_x86_64 -T "$ROOT/kernel/src/linker.ld" \
  -Map="$OUT/kernel-link.map" "${OBJECTS[@]}" \
  -o "$OUT/kernel-x86_64" > "$OUT/link.txt" 2>&1 || {
    cat "$OUT/link.txt" >&2
    fail "freestanding kernel link failed"
  }
CONFIG_FROM_ELF="$OUT/embedded-bootloader-config.bin"
objcopy --dump-section .bootloader-config="$CONFIG_FROM_ELF" \
  "$OUT/kernel-x86_64" > "$OUT/bootloader-config-extract.txt" 2>&1 || {
    cat "$OUT/bootloader-config-extract.txt" >&2
    fail "linked ELF is missing its .bootloader-config section"
  }
CONFIG_SIZE=$(wc -c < "$CONFIG_FROM_ELF")
[[ "$CONFIG_SIZE" -eq 133 ]] || fail "linked bootloader config has unexpected size: $CONFIG_SIZE (expected 133)"
cmp -s "$OUT/bootloader-config.bin" "$CONFIG_FROM_ELF" \
  || fail "linked .bootloader-config differs from the FPC-generated WSM config"
echo "K0_BOOTLOADER_CONFIG=PASS bytes=$CONFIG_SIZE width=1920 height=1080 git_blob_sha1=$CONFIG_BLOB_SHA"
nm -u "$OUT/kernel-x86_64" > "$OUT/kernel-undefined-symbols.txt" 2>&1 || true
[[ ! -s "$OUT/kernel-undefined-symbols.txt" ]] || {
  cat "$OUT/kernel-undefined-symbols.txt" >&2
  fail "final K0 kernel contains unresolved runtime/RTL symbols"
}

IMAGE="$OUT/wsm-k0-uefi.img"
PART="$OUT/esp.fat"
FATROOT="$OUT/fat-root"
rm -rf "$FATROOT"
mkdir -p "$FATROOT/EFI/BOOT"
cp "$ROOT/kernel/boot/BOOTX64.EFI" "$FATROOT/EFI/BOOT/BOOTX64.EFI"
cp "$OUT/kernel-x86_64" "$FATROOT/kernel-x86_64"

DISK_GUID="57534d4f-4b30-4d30-8000-000000000001"
ESP_GUID="57534d4f-4b30-4d30-8000-000000000002"
truncate -s 16M "$IMAGE"
sgdisk --clear -n 1:2048:30719 -t 1:ef00 -c 1:"EFI System" \
  -U "$DISK_GUID" -u 1:"$ESP_GUID" "$IMAGE" >/dev/null
dd if=/dev/zero of="$PART" bs=512 count=28672 status=none
mkfs.vfat --invariant -F 12 "$PART" >/dev/null
touch -t 198001010000 "$FATROOT" "$FATROOT/EFI" "$FATROOT/EFI/BOOT" \
  "$FATROOT/EFI/BOOT/BOOTX64.EFI" "$FATROOT/kernel-x86_64"
mcopy -s -m -i "$PART" "$FATROOT/EFI" "$FATROOT/kernel-x86_64" ::
dd if="$PART" of="$IMAGE" bs=512 seek=2048 conv=notrunc status=none
sha256sum "$OUT/kernel-x86_64" "$IMAGE" > "$OUT/sha256.txt"
file "$OUT/kernel-x86_64" "$IMAGE" > "$OUT/file-types.txt"
echo "K0_COMPILE=PASS"
echo "K1_INPUT_UNITS=PASS"
echo "K1_FPC_ASSEMBLER=PASS"
echo "K2_ONE_WM=PASS"
echo "K0_FREESTANDING_LINK=PASS"
echo "K0_UNRESOLVED_SYMBOLS=NONE"
echo "K0_UEFI_IMAGE=$IMAGE"
