#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Scan every canonical Git text blob for known Ukrainian encoding corruption.
set -eu
LC_ALL=C
export LC_ALL
root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"
command -v git >/dev/null 2>&1 || { echo "ENCODING_SCAN_ERROR: git is required" >&2; exit 2; }
command -v fpc >/dev/null 2>&1 || { echo "ENCODING_SCAN_ERROR: Free Pascal is required" >&2; exit 2; }
[ -s tools/encoding/maps/koi8u-to-unicode.tsv ] || { echo "ENCODING_SCAN_ERROR: missing KOI8-U map" >&2; exit 2; }
[ -s tools/encoding/maps/koi8u-display-conflicts.tsv ] || { echo "ENCODING_SCAN_ERROR: missing display conflict map" >&2; exit 2; }

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

# Never report a clean result for a stale index snapshot.
if ! git diff --quiet --; then
  echo "ENCODING_SCAN_ERROR: tracked worktree differs from Git index; stage or restore changes first" >&2
  exit 2
fi
git ls-files --others --exclude-standard > "$tmp/untracked-paths"
if [ -s "$tmp/untracked-paths" ]; then
  echo "ENCODING_SCAN_ERROR: untracked, non-ignored files are outside the Git index:" >&2
  sed -n '1,80p' "$tmp/untracked-paths" >&2
  exit 2
fi

mkdir "$tmp/tree"
# Scan raw Git blobs. git archive/checkout may apply working-tree-encoding and
# would turn UTF-8 Markdown blobs into KOI8-U worktree bytes.
tree=$(git write-tree) || { echo "ENCODING_SCAN_ERROR: cannot snapshot Git index" >&2; exit 2; }
git ls-tree -r "$tree" > "$tmp/tree-list" || {
  echo "ENCODING_SCAN_ERROR: cannot list Git tree" >&2
  exit 2
}
tab=$(printf '\t')
while IFS="$tab" read -r header relative; do
  [ -n "$header" ] || continue
  mode=${header%% *}
  rest=${header#* }
  object_type=${rest%% *}
  object_sha=${rest#* }
  [ "$object_type" = blob ] || continue
  [ "$mode" = 120000 ] && continue
  destination="$tmp/tree/$relative"
  directory=${destination%/*}
  mkdir -p "$directory"
  git cat-file blob "$object_sha" > "$destination" || {
    echo "ENCODING_SCAN_ERROR: cannot read Git blob for $relative" >&2
    exit 2
  }
done < "$tmp/tree-list"

fpc -B -Mobjfpc -Sh -O2 -vewn -FE"$tmp" -FU"$tmp" \
  -o"$tmp/wsm-encoding-scan" tools/pascal/wsm_encoding_scan.pas
"$tmp/wsm-encoding-scan" "$tmp/tree" tools/encoding/maps/koi8u-to-unicode.tsv \
  tools/encoding/maps/koi8u-display-conflicts.tsv
