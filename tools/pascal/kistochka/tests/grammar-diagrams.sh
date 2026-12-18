#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Verify that the syntax diagrams cover the grammar in README.
set -eu

# ASCII-only source is valid KOI8-U. The documentation remains UTF-8.
export LC_ALL=C

here=$$(dirname "$0")
root=$here/..
readme=$root/README.md
diagrams=$root/GRAMMAR-DIAGRAMS.md
fence=$$(printf '\140\140\140')

[ -f "$readme" ] || { echo "FAIL: missing $readme"; exit 1; }
[ -f "$diagrams" ] || { echo "FAIL: missing $diagrams"; exit 1; }

work=$$(mktemp -d)
trap 'rm -rf "$work"' EXIT

sed -n "/^${fence}ebnf/,/^${fence}/p" "$readme" |
  grep -oE '^[a-z][a-z-]*' | sort -u >"$work/ebnf.txt"

# Diagram productions start with an ASCII rule name and whitespace.
grep -E '^[a-z][a-z-]*[[:space:]]' "$diagrams" |
  cut -d' ' -f1 | sort -u >"$work/diagrams.txt"

# Extra productions are allowed only when explicitly listed in the document.
grep -E '^- [a-z][a-z-]*$' "$diagrams" |
  sed 's/^- //' | sort -u >"$work/declared.txt"

missing=$$(comm -23 "$work/ebnf.txt" "$work/diagrams.txt")
extra=$$(comm -13 "$work/ebnf.txt" "$work/diagrams.txt" |
  comm -23 - "$work/declared.txt")

fail=0
if [ -n "$missing" ]; then
  echo "FAIL: README rules without diagrams:"
  echo "$missing" | sed 's/^/  /'
  fail=1
fi
if [ -n "$extra" ]; then
  echo "FAIL: undeclared diagrams without README rules:"
  echo "$extra" | sed 's/^/  /'
  fail=1
fi

[ "$fail" = 0 ] || exit 1
echo "GRAMMAR-DIAGRAMS-PASS: $$(wc -l <"$work/ebnf.txt" | tr -d ' ') README rules have diagrams"
