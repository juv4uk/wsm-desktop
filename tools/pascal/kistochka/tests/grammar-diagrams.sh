#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Verify that the syntax diagrams cover the grammar in README.
set -eu

# The source is ASCII-only (and therefore valid KOI8-U); the docs stay UTF-8.
# Extract only ASCII production names, never match non-ASCII punctuation.
export LC_ALL=C

here=$(dirname "$0")
root=$here/..
readme=$root/README.md
diagrams=$root/GRAMMAR-DIAGRAMS.md

[ -f "$readme" ] || { echo "FAIL: missing $readme"; exit 1; }
[ -f "$diagrams" ] || { echo "FAIL: missing $diagrams"; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

sed -n '/^\x60\x60\x60ebnf/,/^\x60\x60\x60/p' "$readme" |
  grep -oE '^[a-z][a-z-]*' | sort -u >"$work/ebnf.txt"

# Diagram productions start with an ASCII rule name followed by whitespace.
grep -E '^[a-z][a-z-]*[[:space:]]' "$diagrams" |
  cut -d' ' -f1 | sort -u >"$work/diagrams.txt"

# Extra productions are allowed only when explicitly listed in the document.
grep -E '^- [a-z][a-z-]*$' "$diagrams" |
  sed 's/^- //' | sort -u >"$work/declared.txt"

missing=$(comm -23 "$work/ebnf.txt" "$work/diagrams.txt")
extra=$(comm -13 "$work/ebnf.txt" "$work/diagrams.txt" |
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
echo "GRAMMAR-DIAGRAMS-PASS: $(wc -l <"$work/ebnf.txt" | tr -d ' ') README rules have diagrams"
