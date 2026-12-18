#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Ратчет UTF-8 у рядкових л╕тералах системних джерел (вказ╕вка власника #2506).
#
# М╕ря╓ tools/encoding/koi8u_literal_audit.pas - той самий лексер К╕сточки,
# тож коментар╕, документи й апострофи в словах (~╕м'я~) не рахуються.
# База - tools/encoding/koi8u-literals-baseline.txt.
#
# Правило: база лише зменшу╓ться. Перевищення - помилка. Якщо стало менше,
# скрипт не валить зб╕рку, а просить знизити базу, щоб вона не брехала.
#
# Використання: check-koi8u-literals.sh ШЛЯХ_ДО_АУДИТУ [БАЗА]
set -eu

audit=${1:-}
baseline=${2:-}
if [ -z "$baseline" ]; then
  baseline=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)/tools/encoding/koi8u-literals-baseline.txt
fi

[ -n "$audit" ] || { echo "ПОМИЛКА: не вказано шлях до kistochka-koi8u-literals" >&2; exit 2; }
[ -x "$audit" ] || { echo "ПОМИЛКА: нема╓ з╕браного аудиту ($audit)" >&2; exit 2; }
[ -s "$baseline" ] || { echo "ПОМИЛКА: нема╓ бази ($baseline)" >&2; exit 2; }

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"

base_line=$(grep -E '^KOI8U_LITERALS literals=[0-9]+ sequences=[0-9]+$' "$baseline" | tail -1)
[ -n "$base_line" ] || { echo "ПОМИЛКА: у баз╕ нема╓ рядка KOI8U_LITERALS" >&2; exit 2; }
mode=$(sed -n 's/^MODE=\([a-z]*\)$/\1/p' "$baseline" | tail -1)
[ -n "$mode" ] || mode=strict
base_literals=$(echo "$base_line" | sed 's/.*literals=\([0-9]*\).*/\1/')
base_sequences=$(echo "$base_line" | sed 's/.*sequences=\([0-9]*\).*/\1/')

literals=0
sequences=0
for dir in kernel/src ui/src tools/pascal/kistochka; do
  [ -d "$dir" ] || continue
  line=$("$audit" --quiet "$dir" | grep -E '^KOI8U_LITERALS ' | tail -1)
  l=$(echo "$line" | sed 's/.*literals=\([0-9]*\).*/\1/')
  s=$(echo "$line" | sed 's/.*sequences=\([0-9]*\).*/\1/')
  echo "  $dir: л╕терал╕в $l, посл╕довностей $s"
  literals=$((literals + l))
  sequences=$((sequences + s))
done

echo "KOI8U_LITERALS literals=$literals sequences=$sequences (база $base_literals / $base_sequences)"

status=0
if [ "$literals" -gt "$base_literals" ]; then
  echo "FAIL: л╕терал╕в з UTF-8 б╕льше за базу на $((literals - base_literals))" >&2
  status=1
fi
if [ "$sequences" -gt "$base_sequences" ]; then
  echo "FAIL: UTF-8 посл╕довностей б╕льше за базу на $((sequences - base_sequences))" >&2
  status=1
fi
if [ "$status" -ne 0 ] && [ "$mode" = advisory ]; then
  echo "режим advisory: не валимо зб╕рку, але база ма╓ наздогнати" >&2
  status=0
fi
if [ "$status" -eq 0 ] && { [ "$literals" -lt "$base_literals" ] || [ "$sequences" -lt "$base_sequences" ]; }; then
  echo "ПРОХАННЯ: стало менше, н╕ж у баз╕ - знизь $baseline до $literals / $sequences"
fi
[ "$status" -eq 0 ] && echo "PASS: KOI8-U ратчет л╕терал╕в не вир╕с"
exit "$status"
