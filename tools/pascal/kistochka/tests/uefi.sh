#!/bin/sh
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Перше ядро Кісточки: збираємо EFI-застосунок, вантажимо в QEMU з OVMF і
# перевіряємо рядок із порту $E9 та код виходу isa-debug-exit.
# Аргументи: <кісточка> <тека з k0_hello.pas>
set -eu
kistochka=$1; fixtures=$2
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

mkdir -p "$work/esp/EFI/BOOT"
"$kistochka" -Tuefi -o "$work/esp/EFI/BOOT/BOOTX64.EFI" "$fixtures/k0_hello.pas"
[ "$(head -c 2 "$work/esp/EFI/BOOT/BOOTX64.EFI")" = MZ ] ||
  { echo "FAIL: немає заголовка MZ"; exit 1; }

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
  echo "SKIP: немає QEMU або OVMF; перевірено лише заголовок PE"
  # У CI QEMU встановлено, і мовчазний пропуск там був би помилкою.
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
  { echo "FAIL: QEMU завершився з кодом $status, очікувалося 67"; exit 1; }
grep -aq 'KISTOCHKA UEFI 0123456789' "$work/debug.txt" ||
  { echo "FAIL: немає рядка ядра в debugcon"; exit 1; }
echo "PASS: ядро, зібране Кісточкою, завантажилося в OVMF і надрукувало рядок"
