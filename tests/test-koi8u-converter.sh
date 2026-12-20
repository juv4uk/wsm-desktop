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

# UTF-8 source fixture: "Привіт" is written as explicit UTF-8 bytes.
printf 'program fixture; { \320\237\321\200\320\270\320\262\321\226\321\202 }\nbegin end.\n' > "$work/utf8.pas"
# KOI8-U source fixture for the same text.
printf '\360\322\311\327\246\324\n' > "$work/raw.pas"
printf '\320\237\321\200\320\270\320\262\321\226\321\202\n' > "$work/expected.utf8"
cp "$work/raw.pas" "$work/raw.before"

iconv -f KOI8-U -t UTF-8 "$work/raw.pas" > "$work/raw.decoded"
cmp "$work/expected.utf8" "$work/raw.decoded"

report=$(sh "$converter" --report "$work")
printf '%s\n' "$report" | grep -F 'UNCLASSIFIED: ' >/dev/null
printf '%s\n' "$report" | grep -F 'convertible=1 unrepresentable=0 non_utf8_unclassified=1 failed=0' >/dev/null
if printf '%s\n' "$report" | grep -F 'already_koi8u=' >/dev/null; then
  echo 'FAIL: report classifies unverified non-UTF-8 bytes as KOI8-U' >&2
  exit 1
fi

before=$(sha256sum "$work/raw.pas" | cut -d' ' -f1)
check=$(sh "$converter" --check "$work/raw.pas")
after=$(sha256sum "$work/raw.pas" | cut -d' ' -f1)
printf '%s\n' "$check" | grep -F 'UNCLASSIFIED: ' >/dev/null
[ "$before" = "$after" ] || {
  echo 'FAIL: --check modified an unclassified file' >&2
  exit 1
}

echo 'KOI8U_CONVERTER_SELFTEST PASS'
