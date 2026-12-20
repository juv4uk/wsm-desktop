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

  # Inspect Git's declared worktree encoding for this exact indexed path.
  attr_line=$(git check-attr --cached working-tree-encoding -- "$file") ||
    fail "could not inspect working-tree-encoding for $file"
  working_tree_encoding=$(printf '%s\n' "$attr_line" | sed 's/.*: //')

  # The conflict map contains UTF-8 byte signatures. Scan the Git blob before
  # applying any working-tree conversion so damaged glyphs remain detectable.
  source_hex=$(od -An -tx1 -v "$source" | tr -d ' \n' | tr 'a-f' 'A-F')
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
    if [ "$working_tree_encoding" = "KOI8-U" ]; then
      echo "KOI8U_DISPLAY_GUARD_FAIL: $file declares UTF-8 but Git checkout forces KOI8-U" >&2
      file_bad=1
    elif ! iconv -f UTF-8 -t UTF-8 "$source" >/dev/null 2>&1; then
      echo "KOI8U_DISPLAY_GUARD_FAIL: $file declares UTF-8 but contains invalid bytes" >&2
      file_bad=1
    fi
  elif printf '%s\n' "$active_header" | grep -Eiq 'CODEPAGE[[:space:]]*(21866|KOI8U)'; then
    checked=$((checked+1))
    case "$working_tree_encoding" in
      KOI8-U|KOI8U|CP21866)
        # Git blob is UTF-8; prove the actual KOI8-U checkout conversion is lossless.
        koi8_source="$tmp/koi8u/$file"
        mkdir -p "$(dirname "$koi8_source")"
        if ! iconv -f UTF-8 -t KOI8-U "$source" > "$koi8_source" 2>/dev/null; then
          echo "KOI8U_DISPLAY_GUARD_FAIL: $file Git blob cannot be represented in KOI8-U" >&2
          file_bad=1
        elif ! iconv -f KOI8-U -t UTF-8 "$koi8_source" | cmp -s - "$source"; then
          echo "KOI8U_DISPLAY_GUARD_FAIL: $file UTF-8 <-> KOI8-U checkout is not lossless" >&2
          file_bad=1
        fi
        ;;
      unspecified|unset)
        # Raw KOI8-U blob: do not infer UTF-8 just because a byte pair is valid UTF-8.
        ;;
      *)
        echo "KOI8U_DISPLAY_GUARD_FAIL: $file has unsupported working-tree-encoding '$working_tree_encoding'" >&2
        file_bad=1
        ;;
    esac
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
