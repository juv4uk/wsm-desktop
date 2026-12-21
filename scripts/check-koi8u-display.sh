#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Джерела мусять бути UTF-8 (вказівка власника 2026-12-21: перекодувати все).
#
# Три перевірки, всі три — перенесені з попереднього сторожа KOI8-U, щоб
# міграція не послабила жодного негативного контролю:
#   1. файл читається як UTF-8 (інакше це лишок KOI8-U або побиті байти);
#   2. у перших 60 рядках є АКТИВНА директива кодової сторінки UTF-8
#      (директива в коментарі не рахується);
#   3. немає жодного з восьми псевдографічних підмін із
#      tools/encoding/maps/koi8u-display-conflicts.tsv — тих самих кодових
#      точок, які раніше ловилися як «українська літера підмінена рамкою».
set -eu
LC_ALL=C; export LC_ALL

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"

map="$root/tools/encoding/maps/koi8u-display-conflicts.tsv"
[ -s "$map" ] || { echo "UTF8_SOURCE_FAIL: немає таблиці конфліктів ($map)" >&2; exit 2; }

bad=0
checked=0
for file in $(git ls-files '*.pas' '*.lpr' '*.pp'); do
  [ -f "$file" ] || continue
  checked=$((checked + 1))

  active=$(sed -n '1,60p' "$file" | grep -vE '^[[:space:]]*//' || true)

  if ! iconv -f UTF-8 -t UTF-8 "$file" >/dev/null 2>&1; then
    if printf '%s\n' "$active" | grep -Eiq '\{\$CODEPAGE[[:space:]]*UTF8\}'; then
      echo "UTF8_SOURCE_FAIL: $file declares UTF-8 but contains invalid bytes" >&2
    else
      echo "UTF8_SOURCE_FAIL: $file не читається як UTF-8 (лишився KOI8-U?)" >&2
    fi
    bad=$((bad + 1))
    continue
  fi

  if ! printf '%s\n' "$active" | grep -Eiq '\{\$CODEPAGE[[:space:]]*UTF8\}'; then
    echo "UTF8_SOURCE_FAIL: $file lacks an active UTF-8 codepage directive" >&2
    bad=$((bad + 1))
    continue
  fi

  if ! LC_ALL=C grep -q '[^ -~	]' "$file"; then
    continue
  fi

  file_hex=$(od -An -tx1 -v "$file" | tr -d ' \n' | tr 'a-f' 'A-F')
  file_bad=0
  while IFS=';' read -r byte good goodhex goodoct wrong wronghex wrongoct; do
    case "$byte" in ""|'#'*) continue;; esac
    case "$file_hex" in
      *"$wronghex"*)
        echo "UTF8_SOURCE_FAIL: $file contains wrong glyph $wrong ($wronghex); expected $good at byte $byte" >&2
        file_bad=1
        ;;
    esac
  done < "$map"
  [ "$file_bad" -eq 0 ] || bad=$((bad + 1))
done

[ "$checked" -gt 0 ] || { echo "UTF8_SOURCE_FAIL: не знайдено Pascal-джерел" >&2; exit 2; }
if [ "$bad" -gt 0 ]; then
  echo "UTF8_SOURCE_FAIL: $bad файлів із $checked" >&2
  echo "Перекодуй: sh scripts/migrate-koi8u-to-utf8.sh" >&2
  exit 1
fi
echo "UTF8_SOURCE_PASS: $checked Pascal-джерел, усі UTF-8 із активною директивою"
