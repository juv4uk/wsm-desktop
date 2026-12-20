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
# Scan canonical Git index blobs, including staged changes, not worktree-transcoded bytes.
tree=$(git write-tree) || { echo "ENCODING_SCAN_ERROR: cannot snapshot Git index" >&2; exit 2; }
git archive --format=tar "$tree" | tar -xf - -C "$tmp/tree"

fpc -B -Mobjfpc -Sh -O2 -vewn -FE"$tmp" -FU"$tmp" \
  -o"$tmp/wsm-encoding-scan" tools/pascal/wsm_encoding_scan.pas
"$tmp/wsm-encoding-scan" "$tmp/tree" tools/encoding/maps/koi8u-to-unicode.tsv \
  tools/encoding/maps/koi8u-display-conflicts.tsv
