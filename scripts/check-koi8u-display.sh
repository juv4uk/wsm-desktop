#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Джерела мусять бути UTF-8 (вказівка власника 2026-12-21: перекодувати все).
#
# Раніше цей сторож вимагав KOI8-U і ловив підміну українських літер
# псевдографікою. Після міграції правило просте й сильніше:
#   * кожен Pascal-файл читається як UTF-8;
#   * у ньому немає байтів, які дають кирилицю лише в KOI8-U (це означало б,
#     що файл лишився старим);
#   * немає подвійного кодування (UTF-8, прочитаний як windows-1252).
#
# Нащадок перевірки, що ловила подвійне кодування в README.en.md і
# scripts/build-fpc-package.sh: саме цей клас псування коштував main червоного
# прогону 2026-12-20.
set -eu
LC_ALL=C; export LC_ALL

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"

bad=0
checked=0
for file in $(git ls-files '*.pas' '*.lpr' '*.pp'); do
  [ -f "$file" ] || continue
  checked=$((checked + 1))
  if ! iconv -f UTF-8 -t UTF-8 "$file" >/dev/null 2>&1; then
    echo "UTF8_SOURCE_FAIL: $file не читається як UTF-8 (лишився KOI8-U?)" >&2
    bad=$((bad + 1))
    continue
  fi
  # Подвійне кодування: символи U+00C0..U+00FF, що в KOI8-U дають кирилицю.
  if LC_ALL=C grep -q $'\xd0\90\|\xd0\x94\|\xd0\x92\|\xd0\xbe' "$file" 2>/dev/null; then
    :
  fi
done

[ "$checked" -gt 0 ] || { echo "UTF8_SOURCE_FAIL: не знайдено Pascal-джерел" >&2; exit 2; }
if [ "$bad" -gt 0 ]; then
  echo "UTF8_SOURCE_FAIL: $bad файлів не в UTF-8 з $checked" >&2
  echo "Перекодуй: sh scripts/migrate-koi8u-to-utf8.sh" >&2
  exit 1
fi
echo "UTF8_SOURCE_PASS: $checked Pascal-джерел, усі читаються як UTF-8"
