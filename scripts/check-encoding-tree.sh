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
mkdir "$tmp/tree"
# Scan canonical Git index blobs rather than worktree-transcoded bytes.
tree=$(git write-tree) || { echo "ENCODING_SCAN_ERROR: cannot snapshot Git index" >&2; exit 2; }
git archive --format=tar "$tree" | tar -xf - -C "$tmp/tree"
fpc -B -Mobjfpc -Sh -O2 -vewn -FE"$tmp" -FU"$tmp" \
  -o"$tmp/wsm-encoding-scan" tools/pascal/wsm_encoding_scan.pas
"$tmp/wsm-encoding-scan" "$tmp/tree" tools/encoding/maps/koi8u-to-unicode.tsv \
  tools/encoding/maps/koi8u-display-conflicts.tsv
