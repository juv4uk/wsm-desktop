#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Перше ядро К╕сточки: збира╓мо EFI-застосунок, вантажимо в QEMU з OVMF ╕
# перев╕ря╓мо рядок ╕з порту $E9 та код виходу isa-debug-exit.
# Аргументи: <к╕сточка> <тека з k0_hello.pas>
set -eu

# KOI8-U: grep я┐ п╩п╬п╨п╟п╩я√ UTF-8 п╡п╡п╟п╤п╟я■ п╨п╦я─п╦п╩п╦я├я▌ п╢п╡я√п╧п╨п╬п╡п╦п╪ я┌п╣п╨я│я┌п╬п╪
# я√ п╢я─я┐п╨я┐я■ б╚binary file matchesб╩ п╥п╟п╪я√я│я┌я▄ п╥п╠я√пЁя┐. C-п╩п╬п╨п╟п╩я▄ я├я▄п╬пЁп╬ п╫п╣ я─п╬п╠п╦я┌я▄.
export LC_ALL=C
kistochka=$1; fixtures=$2
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

mkdir -p "$work/esp/EFI/BOOT"
"$kistochka" -Tuefi -o "$work/esp/EFI/BOOT/BOOTX64.EFI" "$fixtures/k0_hello.pas"
[ "$(head -c 2 "$work/esp/EFI/BOOT/BOOTX64.EFI")" = MZ ] ||
  { echo "FAIL: нема╓ заголовка MZ"; exit 1; }

qemu=$(command -v qemu-system-x86_64 || true)
code=""; vars=""
for dir in /usr/share/OVMF /usr/share/ovmf; do
  for name in OVMF_CODE_4M.fd OVMF_CODE.fd; do
    [ -z "$code" ] && [ -f "$dir/$name" ] && code="$dir/$name"
  done
  for name in OVMF_VARS_4M.fd OVMF_VARS.fd; do
    [ -z "$vars" ] && [ -f "$dir/$name" ] && vars="$dir/$name"
  done
done
if [ -z "$qemu" ] || [ -z "$code" ] || [ -z "$vars" ]; then
  echo "SKIP: нема╓ QEMU або OVMF; перев╕рено лише заголовок PE"
  # У CI QEMU встановлено, ╕ мовчазний пропуск там був би помилкою.
  [ -z "${WSM_REQUIRE_QEMU:-}" ] || exit 1
  exit 0
fi

cp "$vars" "$work/vars.fd"
status=0
timeout 240 "$qemu" -machine q35 -m 128 -display none -serial none -monitor none \
  -no-reboot \
  -drive if=pflash,format=raw,readonly=on,file="$code" \
  -drive if=pflash,format=raw,file="$work/vars.fd" \
  -drive format=raw,file=fat:rw:"$work/esp" \
  -debugcon file:"$work/debug.txt" -global isa-debugcon.iobase=0xe9 \
  -device isa-debug-exit,iobase=0xf4,iosize=0x04 >/dev/null 2>&1 || status=$?
# isa-debug-exit: код = (значення << 1) | 1; ядро пише 33.
[ "$status" = 67 ] ||
  { echo "FAIL: QEMU завершився з кодом $status, оч╕кувалося 67"; exit 1; }
grep -aq 'KISTOCHKA UEFI 0123456789' "$work/debug.txt" ||
  { echo "FAIL: нема╓ рядка ядра в debugcon"; exit 1; }
echo "PASS: ядро, з╕бране К╕сточкою, завантажилося в OVMF ╕ надрукувало рядок"
