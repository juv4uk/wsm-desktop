#!/bin/sh
# Байти, а не локаль: джерела й документи - KOI8-U, ╕ grep у UTF-8
# локал╕ вважав би ╖х дв╕йковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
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
