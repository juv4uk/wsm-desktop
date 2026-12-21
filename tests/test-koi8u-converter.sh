#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# ASCII-only fixtures keep this test independent of the runner locale.
LC_ALL=C
export LC_ALL
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
converter="$root/tools/encoding/koi8u-convert.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM

# UTF-8 legacy-data fixture: "Привіт" is written as explicit UTF-8 bytes.
mkdir -p "$work/data"
printf '\320\237\321\200\320\270\320\262\321\226\321\202\n' > "$work/data/utf8.txt"
# KOI8-U legacy-data fixture for the same text.
printf '\360\322\311\327\246\324\n' > "$work/data/raw.txt"
printf '\320\237\321\200\320\270\320\262\321\226\321\202\n' > "$work/expected.utf8"
cp "$work/data/raw.txt" "$work/raw.before"

iconv -f KOI8-U -t UTF-8 "$work/data/raw.txt" > "$work/raw.decoded"
cmp "$work/expected.utf8" "$work/raw.decoded"

report=$(sh "$converter" --report "$work/data")
printf '%s\n' "$report" | grep -F 'UNCLASSIFIED: ' >/dev/null
printf '%s\n' "$report" | grep -F 'convertible=1 unrepresentable=0 non_utf8_unclassified=1 failed=0' >/dev/null
if printf '%s\n' "$report" | grep -F 'already_koi8u=' >/dev/null; then
  echo 'FAIL: report classifies unverified non-UTF-8 bytes as KOI8-U' >&2
  exit 1
fi

before=$(sha256sum "$work/data/raw.txt" | cut -d' ' -f1)
check=$(sh "$converter" --check "$work/data/raw.txt")
after=$(sha256sum "$work/data/raw.txt" | cut -d' ' -f1)
printf '%s\n' "$check" | grep -F 'UNCLASSIFIED: ' >/dev/null
[ "$before" = "$after" ] || {
  echo 'FAIL: --check modified an unclassified file' >&2
  exit 1
}

mkdir -p "$work/source"
printf 'program fixture; { \320\237\321\200\320\270\320\262\321\226\321\202 }\nbegin end.\n' > "$work/source/utf8.pas"
if sh "$converter" --write "$work/source/utf8.pas" > "$work/source.out" 2>&1; then
  echo 'FAIL: converter allowed writing a Pascal source as KOI8-U' >&2
  exit 1
fi
grep -F 'REFUSED:' "$work/source.out" >/dev/null
if sh "$converter" --check --with-directive "$work/data/utf8.txt" > "$work/directive.out" 2>&1; then
  echo 'FAIL: converter accepted the retired KOI8-U source directive option' >&2
  exit 1
fi
grep -F -- '--with-directive застарів' "$work/directive.out" >/dev/null

if sh "$root/scripts/koi8u-convert.sh" --write > "$work/repo-convert.out" 2>&1; then
  echo 'FAIL: retired repository-wide KOI8-U conversion was allowed' >&2
  exit 1
fi
grep -F 'KOI8U_CONVERT_REFUSED' "$work/repo-convert.out" >/dev/null

echo 'KOI8U_CONVERTER_SELFTEST PASS'
