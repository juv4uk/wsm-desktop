#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
set -eu
LC_ALL=C; export LC_ALL
root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
map="$root/tools/encoding/maps/koi8u-display-conflicts.tsv"
[ -s "$map" ] || { echo "KOI8U_DISPLAY_GUARD_FAIL: немає контрольної таблиці" >&2; exit 2; }
bad=0; checked=0
for file in $(git ls-files '*.pas' '*.lpr' '*.pp'); do
  [ -f "$file" ] || continue
  head=$(sed -n '1,60p' "$file")
  if printf '%s\n' "$head" | grep -Eiq '\{\$CODEPAGE[[:space:]]*UTF8\}'; then
    if ! iconv -f UTF-8 -t UTF-8 "$file" >/dev/null 2>&1; then echo "KOI8U_DISPLAY_GUARD_FAIL: $file має невалідний UTF-8" >&2; bad=$((bad+1)); fi
    continue
  fi
  if ! printf '%s\n' "$head" | grep -Eiq 'CODEPAGE[[:space:]]*(21866|KOI8U)'; then continue; fi
  checked=$((checked+1)); file_bad=0
  while IFS=';' read -r byte good goodhex goodoct wrong wronghex wrongoct; do
    case "$byte" in ""|\#*) continue;; esac
    expected=$(printf '%b' "$goodoct"); glyph=$(printf '%b' "$wrongoct")
    if LC_ALL=C grep -Fq "$glyph" "$file"; then echo "KOI8U_DISPLAY_GUARD_FAIL: $file: байт $byte має бути $good, знайдено хибний гліф $wrong" >&2; file_bad=1; fi
    if LC_ALL=C grep -Fq "$expected" "$file"; then echo "KOI8U_DISPLAY_GUARD_FAIL: $file: $good збережено UTF-8-байтами замість KOI8-U байта $byte" >&2; file_bad=1; fi
  done < "$map"
  if [ "$file_bad" -eq 0 ] && LC_ALL=C grep -q '[^ -~	]' "$file" 2>/dev/null && iconv -f UTF-8 -t UTF-8 "$file" >/dev/null 2>&1; then
    echo "KOI8U_DISPLAY_GUARD_FAIL: $file оголошено KOI8-U, але не-ASCII байти є валідним UTF-8" >&2; file_bad=1
  fi
  [ "$file_bad" -eq 0 ] || bad=$((bad+1))
done
[ "$checked" -gt 0 ] || { echo "KOI8U_DISPLAY_GUARD_FAIL: не знайдено джерел KOI8-U" >&2; exit 2; }
[ "$bad" -eq 0 ] || { echo "KOI8U_DISPLAY_GUARD_FAIL: пошкоджено джерел: $bad" >&2; exit 1; }
echo "KOI8U_DISPLAY_GUARD_PASS: перевірено джерел KOI8-U: $checked"
