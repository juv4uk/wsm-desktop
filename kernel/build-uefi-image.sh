#!/usr/bin/env bash
# juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88, scripts/probe-fpc-embedded.sh + scripts/build-uefi-image.sh.
# Changes: freestanding K0 UNIT build and independent UEFI image construction.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
OUT="${1:-$ROOT/kernel/out}"
COMPILER="${FPC_COMPILER:-}"
RTL_DIR="${FPC_RTL:-}"
fail() { echo "K0-BUILD-FAIL: $1" >&2; exit 1; }

[[ -x "$COMPILER" ]] || fail "FPC_COMPILER is missing or not executable"
[[ -d "$RTL_DIR" ]] || fail "FPC_RTL does not point to embedded RTL"
mkdir -p "$OUT/units" "$OUT/bin"
cd "$ROOT"

# Immutable UI golden produced by the existing vy_frame/vy_text M4 scene.
# P4 header is intentionally exact: changing dimensions/format is a conscious ABI change.
GOLDEN_PBM="$ROOT/ui/expected/m4-showcase.pbm"
GOLDEN_RAW="$OUT/vyshnia-m4-showcase.raw"
printf 'P4\n960 540\n' > "$OUT/golden-header.expected"
cmp -n 11 "$OUT/golden-header.expected" "$GOLDEN_PBM" \
  || fail "M4 golden PBM header differs from P4 960x540"
GOLDEN_BLOB=$(git hash-object "$GOLDEN_PBM")
[[ "$GOLDEN_BLOB" == "f5b981026085aed8a526652b726758f1462f0815" ]] \
  || fail "M4 golden PBM Git blob differs from the pinned source"
GOLDEN_TOTAL=$(wc -c < "$GOLDEN_PBM" | tr -d '[:space:]')
[[ "$GOLDEN_TOTAL" -eq 64811 ]] \
  || fail "M4 golden PBM size differs from 64811 bytes: $GOLDEN_TOTAL"
dd if="$GOLDEN_PBM" of="$GOLDEN_RAW" bs=1 skip=11 status=none
GOLDEN_RAW_SIZE=$(wc -c < "$GOLDEN_RAW" | tr -d '[:space:]')
[[ "$GOLDEN_RAW_SIZE" -eq 64800 ]] \
  || fail "M4 golden payload differs from 64800 bytes: $GOLDEN_RAW_SIZE"
echo "K0_M4_GOLDEN=PASS source=ui/expected/m4-showcase.pbm bytes=$GOLDEN_RAW_SIZE"
bash "$ROOT/kernel/fetch-bootloader.sh"
rm -f "$OUT/units/"*.o "$OUT/units/"*.ppu "$OUT/bin/"* \
  "$OUT/kernel-x86_64" "$OUT/wsm-k0-uefi.img"

# Байти налаштування завантажувача вбудовуються в wsm.entry як типізована константа.
mkdir -p "$OUT/gen"
od -An -v -tx1 "$ROOT/kernel/boot/bootloader-config.bin" \
  | tr -s ' \n' ' ' | sed 's/^ //; s/ $//; s/ /, $/g; s/^/$/' > "$OUT/gen/bootloader_config.inc"

# Корінь збірки: wsm.entry (ADR 0033, H5) тягне решту модулів ядра.
"$COMPILER" -Tembedded -Px86_64 -n -Fu"$RTL_DIR" \
  -Fu"$ROOT/kernel/src" -Fi"$OUT/gen" -FU"$OUT/units" -FE"$OUT/bin" -Cn -O- -al \
  "$ROOT/kernel/src/wsm.entry.pas" > "$OUT/fpc-compile.txt" 2>&1 || {
    cat "$OUT/fpc-compile.txt" >&2
    fail "embedded Pascal UNIT compilation failed"
  }

find_unit_object() {
  unit="$1"
  underscored="${unit//./_}"
  for candidate in "$OUT/units/$unit.o" "$OUT/units/$underscored.o"; do
    if [[ -s "$candidate" ]]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  fail "FPC object for unit $unit not found"
}
BOOTINFO_OBJ=$(find_unit_object wsm.bootinfo)
GOP_OBJ=$(find_unit_object wsm.gop_surface)
FRAME_OBJ=$(find_unit_object wsm.kernel_frame)
INPUT_ADAPTER_OBJ=$(find_unit_object wsm.kernel_input)
INPUT_OBJ=$(find_unit_object wsm.input)
IRQ_OBJ=$(find_unit_object wsm.kernel_irq)
WINDOW_ADAPTER_OBJ=$(find_unit_object wsm.kernel_windows)
WINDOW_MANAGER_OBJ=$(find_unit_object wsm.window_manager)
HW_OBJS=()
for unit in wsm.hwreport wsm.cpu wsm.memmap wsm.pci wsm.serial wsm.acpi; do
  HW_OBJS+=("$(find_unit_object "$unit")")
done
nm -g "$FRAME_OBJ" > "$OUT/kernel-frame-symbols.txt"
grep -Fq "wsm_kernel_draw_frame" "$OUT/kernel-frame-symbols.txt" \
  || fail "Pascal did not export wsm_kernel_draw_frame"

ENTRY_OBJ=$(find_unit_object wsm.entry)
nm -g "$ENTRY_OBJ" | grep -Eq ' T _start$' || fail "Pascal entry did not export _start"

as --64 -I "$OUT" "$ROOT/kernel/src/frame-data.s" -o "$OUT/units/frame-data.o" \
  > "$OUT/frame-data-assemble.txt" 2>&1 || {
    cat "$OUT/frame-data-assemble.txt" >&2
    fail "K0 immutable M4 frame data assembly failed"
  }

ld --gc-sections -m elf_x86_64 -T "$ROOT/kernel/src/linker.ld" \
  -Map="$OUT/kernel-link.map" \
  "$ENTRY_OBJ" "$OUT/units/frame-data.o" "$FRAME_OBJ" \
  "$INPUT_ADAPTER_OBJ" "$INPUT_OBJ" "$IRQ_OBJ" \
  "$WINDOW_ADAPTER_OBJ" "$WINDOW_MANAGER_OBJ" \
  "$BOOTINFO_OBJ" "$GOP_OBJ" "${HW_OBJS[@]}" \
  -o "$OUT/kernel-x86_64" > "$OUT/link.txt" 2>&1 || {
    cat "$OUT/link.txt" >&2
    fail "freestanding K0 link failed"
  }
CONFIG_FROM_ELF="$OUT/embedded-bootloader-config.bin"
objcopy --dump-section .bootloader-config="$CONFIG_FROM_ELF" \
  "$OUT/kernel-x86_64" > "$OUT/bootloader-config-extract.txt" 2>&1 || {
    cat "$OUT/bootloader-config-extract.txt" >&2
    fail "linked ELF is missing its .bootloader-config section"
  }
CONFIG_SIZE=$(wc -c < "$CONFIG_FROM_ELF")
[[ "$CONFIG_SIZE" -eq 133 ]] || fail "linked bootloader config has unexpected size: $CONFIG_SIZE (expected 133)"
cmp -s "$ROOT/kernel/boot/bootloader-config.bin" "$CONFIG_FROM_ELF" \
  || fail "linked .bootloader-config differs from the pinned bootloader config"
echo "K0_BOOTLOADER_CONFIG=PASS bytes=$CONFIG_SIZE"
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
echo "K2_WINDOW_UNITS=PASS"
echo "K0_FREESTANDING_LINK=PASS"
echo "K0_UNRESOLVED_SYMBOLS=NONE"
echo "K0_UEFI_IMAGE=$IMAGE"
