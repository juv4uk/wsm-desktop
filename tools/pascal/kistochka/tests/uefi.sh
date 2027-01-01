#!/bin/sh
# UTF-8, а не C: джерела в UTF-8,
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Два UEFI acceptance: базовий EFI-образ і глобальний слот TMemoryManager.
# Обидва реально завантажуються в QEMU/OVMF; перевіряємо debugcon та exit code.
# Аргументи: <кісточка> <тека з k0_hello.pas та k0_memorymanager.pas>
set -eu
kistochka=$1; fixtures=$2
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

mkdir -p "$work/esp/EFI/BOOT"
hello="$work/k0_hello.efi"
memory="$work/memorymanager.efi"
boot="$work/esp/EFI/BOOT/BOOTX64.EFI"

"$kistochka" -Tuefi -o "$hello" "$fixtures/k0_hello.pas"
[ "$(head -c 2 "$hello")" = MZ ] ||
  { echo "FAIL: немає заголовка MZ у базовому EFI"; exit 1; }

"$kistochka" -Tuefi -o "$memory" "$fixtures/k0_memorymanager.pas"
[ "$(head -c 2 "$memory")" = MZ ] ||
  { echo "FAIL: немає заголовка MZ у тесті TMemoryManager"; exit 1; }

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
  echo "SKIP: немає QEMU або OVMF; перевірено лише два заголовки PE"
  # У CI QEMU встановлено, і мовчазний пропуск там був би помилкою.
  [ -z "${WSM_REQUIRE_QEMU:-}" ] || exit 1
  exit 0
fi

run_uefi() {
  image=$1
  name=$2
  expected=$3
  debug="$work/$name.debug.txt"
  vars_copy="$work/$name.vars.fd"
  cp "$vars" "$vars_copy"
  cp "$image" "$boot"
  status=0
  timeout 240 "$qemu" -machine q35 -m 128 -display none -serial none -monitor none \
    -no-reboot \
    -drive if=pflash,format=raw,readonly=on,file="$code" \
    -drive if=pflash,format=raw,file="$vars_copy" \
    -drive format=raw,file=fat:rw:"$work/esp" \
    -debugcon file:"$debug" -global isa-debugcon.iobase=0xe9 \
    -device isa-debug-exit,iobase=0xf4,iosize=0x04 >/dev/null 2>&1 || status=$?
  # isa-debug-exit: (значення << 1) | 1; обидва успішні тести пишуть 33.
  [ "$status" = 67 ] ||
    { echo "FAIL: $name — QEMU завершився з кодом $status, очікувалося 67"; exit 1; }
  grep -aq "$expected" "$debug" ||
    { echo "FAIL: $name — немає очікуваного рядка в debugcon"; cat "$debug"; exit 1; }
  echo "PASS: $name завантажився в OVMF і підтвердив результат"
}

run_uefi "$hello" hello 'KISTOCHKA UEFI 0123456789'
run_uefi "$memory" memory-manager 'KISTOCHKA UEFI MEMORY MANAGER PASS'
