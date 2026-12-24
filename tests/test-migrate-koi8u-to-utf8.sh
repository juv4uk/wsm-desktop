#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Verify migration preserves UTF-8 lines in a mixed-encoding source file.
set -eu
LC_ALL=C
export LC_ALL
root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM
repo="$tmp/repo"
mkdir -p "$repo/scripts"
cp "$root/scripts/migrate-koi8u-to-utf8.sh" "$repo/scripts/"
git -C "$repo" init -q

printf '// UTF-8: \320\237\321\200\320\270\320\262\321\226\321\202\n// KOI8-U: ' > "$repo/mixed.pas"
printf '\362\305\244\323\324\322\n' >> "$repo/mixed.pas"
git -C "$repo" add mixed.pas
(cd "$repo" && sh scripts/migrate-koi8u-to-utf8.sh)

printf '// UTF-8: \320\237\321\200\320\270\320\262\321\226\321\202\n// KOI8-U: ' > "$tmp/expected"
printf '\362\305\244\323\324\322' | iconv -f KOI8-U -t UTF-8 >> "$tmp/expected"
printf '\n' >> "$tmp/expected"
cmp "$tmp/expected" "$repo/mixed.pas" || {
  echo "MIGRATE_KOI8U_UTF8_TEST_FAIL: mixed migration changed existing UTF-8 text" >&2
  exit 1
}
iconv -f UTF-8 -t UTF-8 "$repo/mixed.pas" >/dev/null

git -C "$repo" add mixed.pas
printf '// UTF-8: \320\237\321\200\320\270\320\262\321\226\321\202\n// KOI8-U: ' > "$repo/mixed.pas"
printf '\362\305\244\323\324\322\n' >> "$repo/mixed.pas"
(cd "$repo" && sh scripts/migrate-koi8u-to-utf8.sh --verify-index mixed.pas)
cmp "$tmp/expected" "$repo/mixed.pas" || {
  echo "MIGRATE_KOI8U_UTF8_TEST_FAIL: index-verified migration changed the staged text" >&2
  exit 1
}
echo "MIGRATE_KOI8U_UTF8_TEST_PASS: UTF-8 preserved, KOI8-U lines converted"