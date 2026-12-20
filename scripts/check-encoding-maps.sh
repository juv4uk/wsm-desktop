#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Compare WSM-owned encoding tables against iconv and against each other.
set -eu
LC_ALL=C; export LC_ALL
root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
maps="$root/tools/encoding/maps"
koi="$maps/koi8u-to-unicode.tsv"; ascii="$maps/ascii7-to-unicode.tsv"; conflicts="$maps/koi8u-display-conflicts.tsv"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT HUP INT TERM
fail() { echo "ENCODING_MAP_FAIL: $*" >&2; exit 1; }
[ -s "$koi" ] || fail "missing KOI8-U table"
[ -s "$ascii" ] || fail "missing ASCII-7 table"
[ -s "$conflicts" ] || fail "missing display-conflict table"
check_map() {
  file=$1; encoding=$2; expected_count=$3; label=$4
  count=$(grep -Ec '^[0-9A-F]{2};U\+[0-9A-F]{4};[0-9A-F]+$' "$file" || true)
  [ "$count" -eq "$expected_count" ] || fail "$label: expected $expected_count rows, found $count"
  while IFS=';' read -r byte cp expected; do
    case "$byte" in ""|\#*) continue ;; esac
    value=$(printf '%d' "0x$byte")
    printf '%b' "\\$(printf '%03o' "$value")" > "$tmp/in"
    iconv -f "$encoding" -t UTF-8 "$tmp/in" > "$tmp/out" || fail "$label: iconv failed for byte $byte"
    actual=$(od -An -tx1 "$tmp/out" | tr -d ' \n' | tr 'a-f' 'A-F')
    [ "$actual" = "$expected" ] || fail "$label: byte $byte -> $cp: got $actual, expected $expected"
  done < "$file"
}
check_map "$koi" KOI8-U 256 KOI8-U
check_map "$ascii" US-ASCII 128 ASCII-7

# The project's own runtime decoder must implement the same 128 high bytes.
runtime="$root/ui/src/vy_text.pas"
[ -s "$runtime" ] || fail "missing runtime KOI8-U decoder: ui/src/vy_text.pas"
sed -n '/Koi8UHigh: array/,/);/p' "$runtime" |
  grep -oE '\$[0-9A-Fa-f]{4}' | cut -c2- | tr 'a-f' 'A-F' > "$tmp/runtime"
grep -E '^[89A-F][0-9A-F];' "$koi" |
  cut -d ';' -f2 | sed 's/^U+//' > "$tmp/expected"
runtime_count=$(wc -l < "$tmp/runtime" | tr -d ' ')
expected_count=$(wc -l < "$tmp/expected" | tr -d ' ')
[ "$runtime_count" -eq 128 ] || fail "runtime Koi8UHigh: expected 128 entries, found $runtime_count"
[ "$expected_count" -eq 128 ] || fail "KOI8-U table: expected 128 high-byte entries, found $expected_count"
if ! cmp -s "$tmp/expected" "$tmp/runtime"; then
  diff -u "$tmp/expected" "$tmp/runtime" >&2 || true
  fail "runtime Koi8UHigh differs from the project-owned KOI8-U table"
fi
while IFS=';' read -r b cp h; do case "$b" in ""|\#*) continue;; esac; grep -Fqx "$b;$cp;$h" "$koi" || fail "ASCII-7 byte $b differs from KOI8-U"; done < "$ascii"
count=$(grep -Ec '^[0-9A-F]{2};U\+[0-9A-F]{4};[0-9A-F]+;\\[0-7]{3}(\\[0-7]{3}){1,3};U\+[0-9A-F]{4};[0-9A-F]+;\\[0-7]{3}(\\[0-7]{3}){1,3}$' "$conflicts" || true)
[ "$count" -eq 8 ] || fail "expected 8 display conflicts, found $count"
while IFS=';' read -r b cp h octal wrongcp wronghex wrongoct; do
  case "$b" in ""|\#*) continue;; esac
  grep -Fqx "$b;$cp;$h" "$koi" || fail "KOI8-U byte $b does not map to $cp"
  printf '%b' "$octal" > "$tmp/expected"; got=$(od -An -tx1 "$tmp/expected" | tr -d ' \n' | tr 'a-f' 'A-F')
  [ "$got" = "$h" ] || fail "invalid expected UTF-8 signature for $cp"
  printf '%b' "$wrongoct" > "$tmp/wrong"; got=$(od -An -tx1 "$tmp/wrong" | tr -d ' \n' | tr 'a-f' 'A-F')
  [ "$got" = "$wronghex" ] || fail "invalid wrong-glyph signature for $wrongcp"
  value=$(printf '%d' "0x$b")
  printf '%b' "\\$(printf '%03o' "$value")" > "$tmp/input"
  iconv -f KOI8-R -t UTF-8 "$tmp/input" > "$tmp/koir" || fail "KOI8-R negative-control decode failed for byte $b"
  got=$(od -An -tx1 "$tmp/koir" | tr -d ' \n' | tr 'a-f' 'A-F')
  [ "$got" = "$wronghex" ] || fail "KOI8-R byte $b -> $wrongcp: got $got, expected $wronghex"
done < "$conflicts"
echo "ENCODING_MAP_PASS: KOI8-U=256 ASCII-7=128 runtime=128 KOI8-R-negative-control=8"
