#!/bin/sh
# Байти, а не локаль: джерела й документи - KOI8-U, ╕ grep у UTF-8
# локал╕ вважав би ╖х дв╕йковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Меж╕ розгорнутого джерела: включення не можуть вивести запис за MaxSourceBytes.
set -eu

kistochka=$1
if [ -z "$kistochka" ] || [ ! -x "$kistochka" ]; then
  echo "SKIP: нема╓ з╕брано╖ К╕сточки ($kistochka)"
  exit 0
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM
limit=1048576
program='program IncludeBounds; begin end.'
program_bytes=$(printf '%s' "$program" | wc -c)
exact_padding=$((limit - program_bytes))
tail_padding=$((limit - program_bytes - 1))

head -c "$exact_padding" /dev/zero | tr '\000' ' ' > "$work/exact.inc"
printf '%s{$I exact.inc}' "$program" > "$work/exact.pas"
if ! "$kistochka" -o "$work/exact.elf" "$work/exact.pas" > "$work/exact.log" 2>&1; then
  echo "FAIL: точне розгортання 1 MiB мало пройти"
  cat "$work/exact.log"
  exit 1
fi
test -s "$work/exact.elf"
echo "PASS: розгорнуте джерело р╕вно 1 MiB завершу╓ться NUL поза межею тексту"

head -c "$tail_padding" /dev/zero | tr '\000' ' ' > "$work/tail.inc"
printf '%s{$I tail.inc} ' "$program" > "$work/tail-one.pas"
if ! "$kistochka" -o "$work/tail-one.elf" "$work/tail-one.pas" > "$work/tail-one.log" 2>&1; then
  echo "FAIL: один байт хвоста мав вкластися у межу 1 MiB"
  cat "$work/tail-one.log"
  exit 1
fi
test -s "$work/tail-one.elf"
echo "PASS: один байт п╕сля майже повного include вклада╓ться у межу"

printf '%s{$I tail.inc}  ' "$program" > "$work/tail-two.pas"
if "$kistochka" -o "$work/tail-two.elf" "$work/tail-two.pas" > "$work/tail-two.log" 2>&1; then
  echo "FAIL: два байти п╕сля include перевищили межу, але файл з╕брався"
  exit 1
else
  rc=$?
  [ "$rc" -eq 2 ] || { echo "FAIL: оч╕кували код 2, отримали $rc"; cat "$work/tail-two.log"; exit 1; }
fi
grep -F 'п╕сля включень текст б╕льший за межу 1 MiB' "$work/tail-two.log" >/dev/null
test ! -e "$work/tail-two.elf"
echo "PASS: перевищення на один байт контрольовано в╕дхилено без ELF"

long_name=
i=0
while [ "$i" -lt 256 ]; do
  long_name=$long_name'x'
  i=$((i + 1))
done
printf 'program IncludeLongName; begin end.{$I %s.inc}' "$long_name" > "$work/long-name.pas"
if "$kistochka" -o "$work/long-name.elf" "$work/long-name.pas" > "$work/long-name.log" 2>&1; then
  echo "FAIL: ╕м'я include понад 255 байт╕в прийнято"
  exit 1
else
  rc=$?
  [ "$rc" -eq 2 ] || { echo "FAIL: оч╕кували код 2 для довгого ╕мен╕, отримали $rc"; cat "$work/long-name.log"; exit 1; }
fi
grep -F "╕м'я включення довше за 255 байт╕в" "$work/long-name.log" >/dev/null
test ! -e "$work/long-name.elf"
echo "PASS: наддовге ╕м'я include в╕дхилено до запису у ShortString"
