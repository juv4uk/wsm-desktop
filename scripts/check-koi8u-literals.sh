#!/bin/sh
# Байти, а не локаль: джерела й документи - KOI8-U, і grep у UTF-8
# локалі вважав би їх двійковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Ратчет UTF-8 у рядкових літералах системних джерел (вказівка власника #2506).
#
# Міряє tools/encoding/koi8u_literal_audit.pas - той самий лексер Кісточки,
# тож коментарі, документи й апострофи в словах ("ім'я") не рахуються.
# База - tools/encoding/koi8u-literals-baseline.txt.
#
# Правило: база лише зменшується. Перевищення - помилка. Якщо стало менше,
# скрипт не валить збірку, а просить знизити базу, щоб вона не брехала.
#
# Використання: check-koi8u-literals.sh ШЛЯХ_ДО_АУДИТУ [БАЗА]
set -eu

audit=${1:-}
baseline=${2:-}
if [ -z "$baseline" ]; then
  baseline=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)/tools/encoding/koi8u-literals-baseline.txt
fi

[ -n "$audit" ] || { echo "ПОМИЛКА: не вказано шлях до kistochka-koi8u-literals" >&2; exit 2; }
[ -x "$audit" ] || { echo "ПОМИЛКА: немає зібраного аудиту ($audit)" >&2; exit 2; }
[ -s "$baseline" ] || { echo "ПОМИЛКА: немає бази ($baseline)" >&2; exit 2; }

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"

base_line=$(grep -E '^KOI8U_LITERALS literals=[0-9]+ sequences=[0-9]+$' "$baseline" | tail -1)
[ -n "$base_line" ] || { echo "ПОМИЛКА: у базі немає рядка KOI8U_LITERALS" >&2; exit 2; }
base_literals=$(echo "$base_line" | sed 's/.*literals=\([0-9]*\).*/\1/')
base_sequences=$(echo "$base_line" | sed 's/.*sequences=\([0-9]*\).*/\1/')

literals=0
sequences=0
for dir in kernel/src ui/src tools/pascal/kistochka; do
  [ -d "$dir" ] || continue
  line=$("$audit" --quiet "$dir" | grep -E '^KOI8U_LITERALS ' | tail -1)
  l=$(echo "$line" | sed 's/.*literals=\([0-9]*\).*/\1/')
  s=$(echo "$line" | sed 's/.*sequences=\([0-9]*\).*/\1/')
  echo "  $dir: літералів $l, послідовностей $s"
  literals=$((literals + l))
  sequences=$((sequences + s))
done

echo "KOI8U_LITERALS literals=$literals sequences=$sequences (база $base_literals / $base_sequences)"

status=0
if [ "$literals" -gt "$base_literals" ]; then
  echo "FAIL: літералів з UTF-8 більше за базу на $((literals - base_literals))" >&2
  status=1
fi
if [ "$sequences" -gt "$base_sequences" ]; then
  echo "FAIL: UTF-8 послідовностей більше за базу на $((sequences - base_sequences))" >&2
  status=1
fi
if [ "$status" -eq 0 ] && { [ "$literals" -lt "$base_literals" ] || [ "$sequences" -lt "$base_sequences" ]; }; then
  echo "ПРОХАННЯ: стало менше, ніж у базі - знизь $baseline до $literals / $sequences"
fi
[ "$status" -eq 0 ] && echo "PASS: KOI8-U ратчет літералів не виріс"
exit "$status"
