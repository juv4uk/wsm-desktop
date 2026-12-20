#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Reject corrupted Ukrainian glyphs and source/codepage mismatches.
set -eu
LC_ALL=C; export LC_ALL
root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"
map="$root/tools/encoding/maps/koi8u-display-conflicts.tsv"
[ -s "$map" ] || { echo "KOI8U_DISPLAY_GUARD_FAIL: missing conflict table" >&2; exit 2; }
bad=0
checked=0
check_file() {
  file=$1
  [ -f "$file" ] || return 0
  file_bad=0
  source_hex=$(od -An -tx1 -v "$file" | tr -d ' \\n' | tr 'a-f' 'A-F')

  # Compare raw byte signatures, not terminal glyphs or locale-dependent text.
  while IFS=';' read -r byte good goodhex goodoct wrong wronghex wrongoct; do
    case "$byte" in ""|\\#*) continue;; esac
    case "$source_hex" in
      *"$wronghex"*)
        echo "KOI8U_DISPLAY_GUARD_FAIL: $file contains wrong UTF-8 glyph $wrong ($wronghex); expected $good at KOI8-U byte $byte" >&2
        file_bad=1
        ;;
    esac
  done < "$map"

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
}

# This production renderer owns user-visible desktop labels. Keep it as an
# explicit sentinel as well as part of the general tracked-source scan.
[ -f ui/src/vy_wm.pas ] || { echo "KOI8U_DISPLAY_GUARD_FAIL: missing ui/src/vy_wm.pas" >&2; exit 2; }
check_file ui/src/vy_wm.pas

for file in $(git ls-files); do
  case "$file" in *.pas|*.lpr|*.pp) ;; *) continue ;; esac
  [ "$file" = "ui/src/vy_wm.pas" ] && continue
  check_file "$file"
done

[ "$checked" -gt 0 ] || { echo "KOI8U_DISPLAY_GUARD_FAIL: no KOI8-U Pascal sources found" >&2; exit 2; }
[ "$bad" -eq 0 ] || { echo "KOI8U_DISPLAY_GUARD_FAIL: rejected $bad source files" >&2; exit 1; }
echo "KOI8U_DISPLAY_GUARD_PASS: checked $checked KOI8-U sources"
