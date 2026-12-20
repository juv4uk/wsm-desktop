#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Захищає текст Pascal від підміни українських літер псевдографікою та змішування кодових сторінок.
set -eu
LC_ALL=C; export LC_ALL
root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
map="$root/tools/encoding/maps/koi8u-display-conflicts.tsv"
[ -s "$map" ] || { echo "KOI8U_DISPLAY_GUARD_FAIL: немає контрольної таблиці" >&2; exit 2; }
bad=0
checked=0
for file in $(git ls-files '*.pas' '*.lpr' '*.pp'); do
  [ -f "$file" ] || continue
  file_bad=0

  # Неправильні гліфи заборонені незалежно від того, яку codepage
  # оголосили у файлі: UTF-8 саме по собі не робить спотворений текст правильним.
  while IFS=';' read -r byte good goodhex goodoct wrong wronghex wrongoct; do
    case "$byte" in ""|\#*) continue;; esac
    glyph=$(printf '%b' "$wrongoct")
    if LC_ALL=C grep -Fq "$glyph" "$file"; then
      echo "KOI8U_DISPLAY_GUARD_FAIL: $file: хибний гліф $wrong займає позицію KOI8-U байта $byte (очікується $good)" >&2
      file_bad=1
    fi
  done < "$map"

  # Не приймаємо директиви, заховані в однорядковому коментарі.
  active_header=$(sed -n '1,60p' "$file" | grep -vE '^[[:space:]]*//')
  if printf '%s\n' "$active_header" | grep -Eiq '\{\$CODEPAGE[[:space:]]*UTF8\}'; then
    if ! iconv -f UTF-8 -t UTF-8 "$file" >/dev/null 2>&1; then
      echo "KOI8U_DISPLAY_GUARD_FAIL: $file оголошено UTF-8, але вміст містить невалідні байти" >&2
      file_bad=1
    fi
  elif printf '%s\n' "$active_header" | grep -Eiq 'CODEPAGE[[:space:]]*(21866|KOI8U)'; then
    checked=$((checked+1))
    if LC_ALL=C grep -q '[^ -~	]' "$file" 2>/dev/null &&
       iconv -f UTF-8 -t UTF-8 "$file" >/dev/null 2>&1; then
      echo "KOI8U_DISPLAY_GUARD_FAIL: $file оголошено KOI8-U, але не-ASCII вміст збережено як UTF-8" >&2
      file_bad=1
    fi
  elif LC_ALL=C grep -q '[^ -~	]' "$file" 2>/dev/null; then
    echo "KOI8U_DISPLAY_GUARD_FAIL: $file має не-ASCII вміст без активної директиви кодування" >&2
    file_bad=1
  fi

  [ "$file_bad" -eq 0 ] || bad=$((bad+1))
done
[ "$checked" -gt 0 ] || { echo "KOI8U_DISPLAY_GUARD_FAIL: не знайдено джерел KOI8-U" >&2; exit 2; }
[ "$bad" -eq 0 ] || { echo "KOI8U_DISPLAY_GUARD_FAIL: пошкоджено джерел: $bad" >&2; exit 1; }
echo "KOI8U_DISPLAY_GUARD_PASS: перевірено джерел KOI8-U: $checked"
