#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Перевіряє, що не-UTF-8 файл лишається невизначеним, а не оголошується KOI8-U.
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
converter="$root/tools/encoding/koi8u-convert.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM

printf 'program fixture; { Привіт }\nbegin end.\n' > "$work/utf8.pas"
printf '\320\322\311\327\246\324\n' > "$work/raw.pas"
cp "$work/raw.pas" "$work/raw.before"

# Ці байти декодуються як KOI8-U, але невідповідність UTF-8 сама по собі
# не є доказом їхнього кодування.
iconv -f KOI8-U -t UTF-8 "$work/raw.pas" > "$work/raw.decoded"
grep -F 'Привіт' "$work/raw.decoded" >/dev/null

report=$(sh "$converter" --report "$work")
printf '%s\n' "$report" | grep -F 'UNCLASSIFIED: ' >/dev/null
printf '%s\n' "$report" | grep -F 'convertible=1 unrepresentable=0 non_utf8_unclassified=1 failed=0' >/dev/null
if printf '%s\n' "$report" | grep -F 'already_koi8u=' >/dev/null; then
  echo 'FAIL: звіт помилково оголошує не-UTF-8 файли перевіреним KOI8-U' >&2
  exit 1
fi

before=$(sha256sum "$work/raw.pas" | cut -d' ' -f1)
check=$(sh "$converter" --check "$work/raw.pas")
after=$(sha256sum "$work/raw.pas" | cut -d' ' -f1)
printf '%s\n' "$check" | grep -F 'UNCLASSIFIED: ' >/dev/null
[ "$before" = "$after" ] || {
  echo 'FAIL: --check змінив невизначений файл' >&2
  exit 1
}

echo 'KOI8U_CONVERTER_SELFTEST PASS'
