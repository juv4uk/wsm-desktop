#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Reject corrupted Ukrainian glyphs and source/codepage mismatches.
set -eu
LC_ALL=C; export LC_ALL
root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
map="$root/tools/encoding/maps/koi8u-display-conflicts.tsv"
[ -s "$map" ] || { echo "KOI8U_DISPLAY_GUARD_FAIL: missing conflict table" >&2; exit 2; }
bad=0
checked=0
for file in $(git ls-files '*.pas' '*.lpr' '*.pp'); do
  [ -f "$file" ] || continue
  file_bad=0

  # The eight collision glyphs are forbidden in source text, regardless of
  # the declared codepage. UTF-8 does not make a corrupted label correct.
  while IFS=';' read -r byte good goodhex goodoct wrong wronghex wrongoct; do
    case "$byte" in ""|\#*) continue;; esac
    glyph=$(printf '%b' "$wrongoct")
    if LC_ALL=C grep -Fq "$glyph" "$file"; then
      echo "KOI8U_DISPLAY_GUARD_FAIL: $file contains wrong glyph $wrong; expected $good at KOI8-U byte $byte" >&2
      file_bad=1
    fi
  done < "$map"

  # A codepage written in a // comment is not an active compiler directive.
  active_header=$(sed -n '1,60p' "$file" | grep -vE '^[[:space:]]*//' || true)
  if printf '%s\n' "$active_header" | grep -Eiq '\{\$CODEPAGE[[:space:]]*UTF8\}'; then
    if ! iconv -f UTF-8 -t UTF-8 "$file" >/dev/null 2>&1; then
      echo "KOI8U_DISPLAY_GUARD_FAIL: $file declares UTF-8 but contains invalid bytes" >&2
      file_bad=1
    fi
  elif printf '%s\n' "$active_header" | grep -Eiq 'CODEPAGE[[:space:]]*(21866|KOI8U)'; then
    checked=$((checked+1))
    if LC_ALL=C grep -q '[^ -~	]' "$file" 2>/dev/null &&
       iconv -f UTF-8 -t UTF-8 "$file" >/dev/null 2>&1; then
      echo "KOI8U_DISPLAY_GUARD_FAIL: $file declares KOI8-U but non-ASCII content is stored as UTF-8" >&2
      file_bad=1
    fi
  elif LC_ALL=C grep -q '[^ -~	]' "$file" 2>/dev/null; then
    echo "KOI8U_DISPLAY_GUARD_FAIL: $file has non-ASCII content without an active codepage directive" >&2
    file_bad=1
  fi

  [ "$file_bad" -eq 0 ] || bad=$((bad+1))
done
[ "$checked" -gt 0 ] || { echo "KOI8U_DISPLAY_GUARD_FAIL: no KOI8-U Pascal sources found" >&2; exit 2; }
[ "$bad" -eq 0 ] || { echo "KOI8U_DISPLAY_GUARD_FAIL: rejected $bad source files" >&2; exit 1; }
echo "KOI8U_DISPLAY_GUARD_PASS: checked $checked KOI8-U sources"
