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
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
check_file() {
  file=$1
  git cat-file -e ":$file" 2>/dev/null || {
    echo "KOI8U_DISPLAY_GUARD_FAIL: $file is missing from the Git index" >&2
    bad=$((bad+1))
    return 0
  }
  file_bad=0
  git show ":$file" | od -An -tx1 -v | tr -d ' \n' | tr 'a-f' 'A-F' > "$tmp/source.hex"

  # Compare raw Git-index byte signatures, not terminal glyphs or worktree conversions.
  while IFS=';' read -r byte good goodhex goodoct wrong wronghex wrongoct; do
    case "$byte" in ""|'#'*) continue;; esac
    if grep -Fq "$wronghex" "$tmp/source.hex"; then
      echo "KOI8U_DISPLAY_GUARD_FAIL: $file contains wrong UTF-8 glyph $wrong ($wronghex); expected $good at KOI8-U byte $byte" >&2
      file_bad=1
    fi
  done < "$map"

  active_header=$(git show ":$file" | sed -n '1,60p' | grep -vE '^[[:space:]]*//' || true)
  if printf '%s\n' "$active_header" | grep -Eiq '\{\$CODEPAGE[[:space:]]*UTF8\}'; then
    if ! git show ":$file" | iconv -f UTF-8 -t UTF-8 >/dev/null 2>&1; then
      echo "KOI8U_DISPLAY_GUARD_FAIL: $file declares UTF-8 but contains invalid bytes" >&2
      file_bad=1
    fi
  elif printf '%s\n' "$active_header" | grep -Eiq 'CODEPAGE[[:space:]]*(21866|KOI8U)'; then
    checked=$((checked+1))
    if git show ":$file" | LC_ALL=C grep -q '[^ -~	]' 2>/dev/null &&
       git show ":$file" | iconv -f UTF-8 -t UTF-8 >/dev/null 2>&1; then
      echo "KOI8U_DISPLAY_GUARD_FAIL: $file declares KOI8-U but non-ASCII content is stored as UTF-8" >&2
      file_bad=1
    fi
  elif git show ":$file" | LC_ALL=C grep -q '[^ -~	]' 2>/dev/null; then
    echo "KOI8U_DISPLAY_GUARD_FAIL: $file has non-ASCII content without an active codepage directive" >&2
    file_bad=1
  fi

  [ "$file_bad" -eq 0 ] || bad=$((bad+1))
}

git cat-file -e ":ui/src/vy_wm.pas" 2>/dev/null || {
  echo "KOI8U_DISPLAY_GUARD_FAIL: missing ui/src/vy_wm.pas in Git index" >&2
  exit 2
}
check_file ui/src/vy_wm.pas

for file in $(git ls-files); do
  case "$file" in *.pas|*.lpr|*.pp) ;; *) continue ;; esac
  [ "$file" = "ui/src/vy_wm.pas" ] && continue
  check_file "$file"
done

[ "$checked" -gt 0 ] || { echo "KOI8U_DISPLAY_GUARD_FAIL: no KOI8-U Pascal sources found" >&2; exit 2; }
[ "$bad" -eq 0 ] || { echo "KOI8U_DISPLAY_GUARD_FAIL: rejected $bad source files" >&2; exit 1; }
echo "KOI8U_DISPLAY_GUARD_PASS: checked $checked KOI8-U sources"
