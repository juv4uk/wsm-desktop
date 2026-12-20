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

# Snapshot the staged Git tree once. The archive preserves blob bytes exactly;
# unlike hundreds of per-file "git show" processes, this stays within CI limits.
tree=$(git write-tree) || fail "could not snapshot Git index"
mkdir "$tmp/sources"
git ls-files -z -- '*.pas' '*.lpr' '*.pp' > "$tmp/pascal-paths"
[ -s "$tmp/pascal-paths" ] || fail "no tracked Pascal source paths"
xargs -0 -r git archive --format=tar "$tree" -- < "$tmp/pascal-paths" > "$tmp/sources.tar" \
  || fail "could not export Pascal source blobs"
tar -xf "$tmp/sources.tar" -C "$tmp/sources"

check_file() {
  file=$1
  source="$tmp/sources/$file"
  file_bad=0
  [ -f "$source" ] || {
    echo "KOI8U_DISPLAY_GUARD_FAIL: $file is missing from Git tree snapshot" >&2
    bad=$((bad+1))
    return 0
  }

  # Raw bytes, not terminal glyphs or worktree conversions.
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

[ -f "$tmp/sources/ui/src/vy_wm.pas" ] || fail "missing ui/src/vy_wm.pas in Git tree"
check_file ui/src/vy_wm.pas

for source in $(find "$tmp/sources" -type f); do
  case "$source" in *.pas|*.lpr|*.pp) ;; *) continue ;; esac
  file=${source#"$tmp/sources/"}
  [ "$file" = "ui/src/vy_wm.pas" ] && continue
  check_file "$file"
done

[ "$checked" -gt 0 ] || fail "no KOI8-U Pascal sources found"
[ "$bad" -eq 0 ] || { echo "KOI8U_DISPLAY_GUARD_FAIL: rejected $bad source files" >&2; exit 1; }
echo "KOI8U_DISPLAY_GUARD_PASS: checked $checked KOI8-U sources"
