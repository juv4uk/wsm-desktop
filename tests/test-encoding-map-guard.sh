#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Mutation test: a pseudo-graphic-style runtime mapping must fail against our table.
set -eu
LC_ALL=C; export LC_ALL
root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
mkdir -p "$tmp/scripts" "$tmp/tools/encoding/maps" "$tmp/ui/src"
cp "$root/scripts/check-encoding-maps.sh" "$tmp/scripts/"
cp "$root"/tools/encoding/maps/*.tsv "$tmp/tools/encoding/maps/"
cp "$root/ui/src/vy_text.pas" "$tmp/ui/src/"
(
  cd "$tmp"
  sh scripts/check-encoding-maps.sh
)
# A6 is KOI8-U lowercase Ukrainian i (U+0456), not pseudo-graphic box glyph U+2555.
sed 's/\$0456/\$2555/' "$tmp/ui/src/vy_text.pas" > "$tmp/ui/src/vy_text.pas.bad"
mv "$tmp/ui/src/vy_text.pas.bad" "$tmp/ui/src/vy_text.pas"
if (cd "$tmp" && sh scripts/check-encoding-maps.sh) > "$tmp/mutation.log" 2>&1; then
  echo "ENCODING_MAP_MUTATION_FAIL: incorrect runtime mapping was accepted" >&2
  exit 1
fi
if ! grep -q 'runtime Koi8UHigh differs' "$tmp/mutation.log"; then
  cat "$tmp/mutation.log" >&2
  echo "ENCODING_MAP_MUTATION_FAIL: failure did not identify the runtime mapping" >&2
  exit 1
fi
echo "ENCODING_MAP_MUTATION_PASS: pseudo-graphic-style runtime mapping rejected"
