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
fail() { echo "KOI8U_DISPLAY_GUARD_FAIL: $*" >&2; exit 2; }
cp "$map" "$tmp/conflicts.tsv"

# Git stores selected KOI8-U sources as canonical UTF-8. Git's working-tree-encoding
# converts them back to native KOI8-U before this check and before FPC sees them.
# Inspect the checked-out bytes: the worktree is the compiler's real input.
git ls-files -- '*.pas' '*.lpr' '*.pp' > "$tmp/pascal-paths"
[ -s "$tmp/pascal-paths" ] || fail "no tracked Pascal source paths"

check_file() {
  file=$1
  source="$root/$file"
  file_bad=0
  [ -f "$source" ] || {
    echo "KOI8U_DISPLAY_GUARD_FAIL: $file is missing from worktree" >&2
    bad=$((bad+1))
    return 0
  }

  source_hex=$(od -An -tx1 -v "$source" | tr -d ' \n' | tr 'a-f' 'A-F')

  # The eight pseudo-graphic outputs are a negative control, never valid UI letters.
  while IFS=';' read -r byte good goodhex goodoct wrong wronghex wrongoct; do
    case "$byte" in ""|'#'*) continue;; esac
    case "$source_hex" in
      *"$wronghex"*)
        echo "KOI8U_DISPLAY_GUARD_FAIL: $file contains wrong UTF-8 glyph $wrong ($wronghex); expected $good at KOI8-U byte $byte" >&2
        file_bad=1
        ;;
    esac
  done < "$tmp/conflicts.tsv"

  active_header=$(sed -n '1,60p' "$source" | grep -vE '^[[:space:]]*//' || true)
  working_tree_encoding=$(git check-attr working-tree-encoding -- "$file" | sed 's/^.*: //')
  if printf '%s\\n' "$active_header" | grep -Eiq '\\{\\$CODEPAGE[[:space:]]*UTF8\\}'; then
    if [ "$working_tree_encoding" = "KOI8-U" ]; then
      echo "KOI8U_DISPLAY_GUARD_FAIL: $file declares UTF-8 but Git would transcode it as KOI8-U" >&2
      file_bad=1
    fi
  elif printf '%s\\n' "$active_header" | grep -Eiq 'CODEPAGE[[:space:]]*(21866|KOI8U)'; then
    if [ "$working_tree_encoding" != "KOI8-U" ]; then
      echo "KOI8U_DISPLAY_GUARD_FAIL: $file declares KOI8-U but lacks working-tree-encoding=KOI8-U for GitHub display" >&2
      file_bad=1
    fi
  fi
  if printf '%s\n' "$active_header" | grep -Eiq '\{\$CODEPAGE[[:space:]]*UTF8\}'; then
    if ! iconv -f UTF-8 -t UTF-8 "$source" >/dev/null 2>&1; then
      echo "KOI8U_DISPLAY_GUARD_FAIL: $file declares UTF-8 but contains invalid bytes" >&2
      file_bad=1
    fi
  elif printf '%s\n' "$active_header" | grep -Eiq 'CODEPAGE[[:space:]]*(21866|KOI8U)'; then
    checked=$((checked+1))
    if LC_ALL=C grep -q '[^ -~\t]' "$source" 2>/dev/null &&
       iconv -f UTF-8 -t UTF-8 "$source" >/dev/null 2>&1; then
      echo "KOI8U_DISPLAY_GUARD_FAIL: $file declares KOI8-U but non-ASCII content is stored as UTF-8" >&2
      file_bad=1
    fi
  elif LC_ALL=C grep -q '[^ -~\t]' "$source" 2>/dev/null; then
    echo "KOI8U_DISPLAY_GUARD_FAIL: $file has non-ASCII content without an active codepage directive" >&2
    file_bad=1
  fi

  [ "$file_bad" -eq 0 ] || bad=$((bad+1))
}

[ -f "$root/ui/src/vy_wm.pas" ] || fail "missing ui/src/vy_wm.pas in worktree"
check_file ui/src/vy_wm.pas

while IFS= read -r file; do
  [ "$file" = "ui/src/vy_wm.pas" ] && continue
  check_file "$file"
done < "$tmp/pascal-paths"

[ "$checked" -gt 0 ] || fail "no KOI8-U Pascal sources found"
[ "$bad" -eq 0 ] || { echo "KOI8U_DISPLAY_GUARD_FAIL: rejected $bad source files" >&2; exit 1; }
echo "KOI8U_DISPLAY_GUARD_PASS: checked $checked KOI8-U sources"
