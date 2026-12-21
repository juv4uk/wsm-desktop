#!/bin/sh
# Байти, а не локаль: джерела й документи - KOI8-U, і grep у UTF-8
# локалі вважав би їх двійковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Кодування вбудованого асемблера: байти підпрограми Raw з asm_forms.pas мають
# збігатися з еталоном (еталон звірено з дизасемблером objdump -M intel).
# Аргументи: <кісточка> <тека з asm_forms.pas і asm_forms.hex>
set -eu
kistochka=$1; fixtures=$2
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
"$kistochka" -Tuefi -o "$work/forms.efi" "$fixtures/asm_forms.pas"
# Образ починається з jmp rel32 (5 байтів) у $200; далі йде Raw.
expected=$(tr -d ' \n' < "$fixtures/asm_forms.hex")
length=$(( ${#expected} / 2 ))
actual=$(od -An -v -tx1 -j $((0x200 + 5)) -N "$length" "$work/forms.efi" | tr -d ' \n')
[ "$expected" = "$actual" ] || {
  echo "FAIL: байти асемблера не збігаються з еталоном"
  echo "очікувано: $expected"
  echo "отримано:  $actual"
  exit 1
}
echo "PASS: $length байтів вбудованого асемблера збігаються з еталоном"
