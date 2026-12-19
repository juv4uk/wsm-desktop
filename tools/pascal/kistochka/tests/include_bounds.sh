#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Межі розгорнутого джерела: включення не можуть вивести запис за MaxSourceBytes.
set -eu

# Вивід Кісточки в KOI8-U, шаблони тут у UTF-8: перевіряємо обидва подання.
koi8u_both() { cat "$1"; iconv -f koi8-u -t utf-8 < "$1" 2>/dev/null; }

kistochka=$1
if [ -z "$kistochka" ] || [ ! -x "$kistochka" ]; then
  echo "SKIP: немає зібраної Кісточки ($kistochka)"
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
echo "PASS: розгорнуте джерело рівно 1 MiB завершується NUL поза межею тексту"

head -c "$tail_padding" /dev/zero | tr '\000' ' ' > "$work/tail.inc"
printf '%s{$I tail.inc} ' "$program" > "$work/tail-one.pas"
if ! "$kistochka" -o "$work/tail-one.elf" "$work/tail-one.pas" > "$work/tail-one.log" 2>&1; then
  echo "FAIL: один байт хвоста мав вкластися у межу 1 MiB"
  cat "$work/tail-one.log"
  exit 1
fi
test -s "$work/tail-one.elf"
echo "PASS: один байт після майже повного include вкладається у межу"

printf '%s{$I tail.inc}  ' "$program" > "$work/tail-two.pas"
if "$kistochka" -o "$work/tail-two.elf" "$work/tail-two.pas" > "$work/tail-two.log" 2>&1; then
  echo "FAIL: два байти після include перевищили межу, але файл зібрався"
  exit 1
else
  rc=$?
  [ "$rc" -eq 2 ] || { echo "FAIL: очікували код 2, отримали $rc"; cat "$work/tail-two.log"; exit 1; }
fi
koi8u_both "$work/tail-two.log" | grep -F 'після включень текст більший за межу 1 MiB' >/dev/null
test ! -e "$work/tail-two.elf"
echo "PASS: перевищення на один байт контрольовано відхилено без ELF"

long_name=
i=0
while [ "$i" -lt 256 ]; do
  long_name=$long_name'x'
  i=$((i + 1))
done
printf 'program IncludeLongName; begin end.{$I %s.inc}' "$long_name" > "$work/long-name.pas"
if "$kistochka" -o "$work/long-name.elf" "$work/long-name.pas" > "$work/long-name.log" 2>&1; then
  echo "FAIL: ім'я include понад 255 байтів прийнято"
  exit 1
else
  rc=$?
  [ "$rc" -eq 2 ] || { echo "FAIL: очікували код 2 для довгого імені, отримали $rc"; cat "$work/long-name.log"; exit 1; }
fi
koi8u_both "$work/long-name.log" | grep -F "ім'я включення довше за 255 байтів" >/dev/null
test ! -e "$work/long-name.elf"
echo "PASS: наддовге ім'я include відхилено до запису у ShortString"
