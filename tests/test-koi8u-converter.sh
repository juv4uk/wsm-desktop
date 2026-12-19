#!/bin/sh
# Байти, а не локаль: джерела й документи - KOI8-U, ╕ grep у UTF-8
# локал╕ вважав би ╖х дв╕йковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Перев╕ря╓, що не-UTF-8 файл лиша╓ться невизначеним, а не оголошу╓ться KOI8-U.
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
converter="$root/tools/encoding/koi8u-convert.sh"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM

printf 'program fixture; { Прив╕т }\nbegin end.\n' > "$work/utf8.pas"
printf '\320\322\311\327\246\324\n' > "$work/raw.pas"
cp "$work/raw.pas" "$work/raw.before"

# Ц╕ байти декодуються як KOI8-U, але нев╕дпов╕дн╕сть UTF-8 сама по соб╕
# не ╓ доказом ╖хнього кодування.
iconv -f KOI8-U -t UTF-8 "$work/raw.pas" > "$work/raw.decoded"
grep -F 'Прив╕т' "$work/raw.decoded" >/dev/null

report=$(sh "$converter" --report "$work")
printf '%s\n' "$report" | grep -F 'UNCLASSIFIED: ' >/dev/null
printf '%s\n' "$report" | grep -F 'convertible=1 unrepresentable=0 non_utf8_unclassified=1 failed=0' >/dev/null
if printf '%s\n' "$report" | grep -F 'already_koi8u=' >/dev/null; then
  echo 'FAIL: зв╕т помилково оголошу╓ не-UTF-8 файли перев╕реним KOI8-U' >&2
  exit 1
fi

before=$(sha256sum "$work/raw.pas" | cut -d' ' -f1)
check=$(sh "$converter" --check "$work/raw.pas")
after=$(sha256sum "$work/raw.pas" | cut -d' ' -f1)
printf '%s\n' "$check" | grep -F 'UNCLASSIFIED: ' >/dev/null
[ "$before" = "$after" ] || {
  echo 'FAIL: --check зм╕нив невизначений файл' >&2
  exit 1
}

echo 'KOI8U_CONVERTER_SELFTEST PASS'
