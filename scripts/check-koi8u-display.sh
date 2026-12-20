#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Reject corrupted Ukrainian glyphs and source/codepage mismatches.
set -euo pipefail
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

# Snapshot raw Git blobs in one cat-file batch. git archive applies
# working-tree-encoding, so its output is NOT the indexed blob byte stream.
tree=$(git write-tree) || fail "could not snapshot Git index"
mkdir -p "$tmp/sources"
git ls-files -z -- '*.pas' '*.lpr' '*.pp' > "$tmp/pascal-paths"
[ -s "$tmp/pascal-paths" ] || fail "no tracked Pascal source paths"
: > "$tmp/cat-file-queries"
: > "$tmp/pascal-path-list"
while IFS= read -r -d '' indexed_path; do
  printf '%s\n' "$tree:$indexed_path" >> "$tmp/cat-file-queries"
  printf '%s\0' "$indexed_path" >> "$tmp/pascal-path-list"
done < "$tmp/pascal-paths"
git cat-file --batch < "$tmp/cat-file-queries" > "$tmp/raw-blobs" \
  || fail "could not read raw Pascal Git blobs"
exec 3< "$tmp/raw-blobs"
while IFS= read -r -d '' indexed_path; do
  IFS=' ' read -r blob_oid blob_type blob_size <&3 \
    || fail "truncated git cat-file header for $indexed_path"
  [[ "$blob_type" == "blob" && "$blob_size" =~ ^[0-9]+$ ]] \
    || fail "invalid Git blob header for $indexed_path"
  source_path="$tmp/sources/$indexed_path"
  mkdir -p "$(dirname "$source_path")"
  blob_content=''
  if (( blob_size > 0 )); then
    IFS= read -r -N "$blob_size" blob_content <&3 \
      || fail "truncated Git blob content for $indexed_path"
  fi
  (( ${#blob_content} == blob_size )) \
    || fail "Git blob contains NUL or truncated data: $indexed_path"
  IFS= read -r blob_separator <&3 || fail "missing Git blob separator for $indexed_path"
  [[ -z "$blob_separator" ]] || fail "invalid Git blob separator for $indexed_path"
  printf '%s' "$blob_content" > "$source_path"
done < "$tmp/pascal-path-list"
exec 3<&-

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

while IFS= read -r -d '' source; do
  file=${source#"$tmp/sources/"}
  [ "$file" = "ui/src/vy_wm.pas" ] && continue
  check_file "$file"
done < <(find "$tmp/sources" -type f -print0)

[ "$checked" -gt 0 ] || fail "no KOI8-U Pascal sources found"
[ "$bad" -eq 0 ] || { echo "KOI8U_DISPLAY_GUARD_FAIL: rejected $bad source files" >&2; exit 1; }
echo "KOI8U_DISPLAY_GUARD_PASS: checked $checked KOI8-U sources"
