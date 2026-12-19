#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI

# Дерево в KOI8-U: байти >= 0x80 - це л╕тери, а не некоректний UTF-8.
# Без LC_ALL=C grep ╕ sed у UTF-8 локал╕ тихо не знаходять н╕чого.
export LC_ALL=C
# Кодування вбудованого асемблера: байти п╕дпрограми Raw з asm_forms.pas мають
# зб╕гатися з еталоном (еталон зв╕рено з дизасемблером objdump -M intel).
# Аргументи: <к╕сточка> <тека з asm_forms.pas ╕ asm_forms.hex>
set -eu
kistochka=$1; fixtures=$2
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
"$kistochka" -Tuefi -o "$work/forms.efi" "$fixtures/asm_forms.pas"
# Образ почина╓ться з jmp rel32 (5 байт╕в) у $200; дал╕ йде Raw.
expected=$(tr -d ' \n' < "$fixtures/asm_forms.hex")
length=$(( ${#expected} / 2 ))
actual=$(od -An -v -tx1 -j $((0x200 + 5)) -N "$length" "$work/forms.efi" | tr -d ' \n')
[ "$expected" = "$actual" ] || {
  echo "FAIL: байти асемблера не зб╕гаються з еталоном"
  echo "оч╕кувано: $expected"
  echo "отримано:  $actual"
  exit 1
}
echo "PASS: $length байт╕в вбудованого асемблера зб╕гаються з еталоном"
