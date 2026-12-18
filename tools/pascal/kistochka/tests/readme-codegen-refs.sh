#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Verify commit references in the Kistochka code-generation table.
set -eu

# This source is ASCII-only (valid KOI8-U); README remains UTF-8.
export LC_ALL=C

here=$(dirname "$0")
repo=$(cd "$here/../../../.." && pwd)
readme=$here/../README.md
[ -f "$readme" ] || { echo "FAIL: missing README"; exit 1; }

# The committed table rows are the README table rows containing backtick SHAs.
tick=$(printf '\140')
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
grep '^|' "$readme" |
  grep -E "${tick}[0-9a-f]{7,40}${tick}" >"$work/rows.txt" || true

[ -s "$work/rows.txt" ] || { echo "FAIL: code-generation reference table not found"; exit 1; }

# A shallow CI clone cannot prove historical commits exist; it can still check row shape.
shallow=0
if [ "$(git -C "$repo" rev-parse --is-shallow-repository 2>/dev/null || echo false)" = true ]; then
  shallow=1
fi

fail=0
count=0
while IFS= read -r row; do
  count=$((count + 1))
  refs=$(printf '%s' "$row" | grep -oE "${tick}[0-9a-f]{7,40}${tick}" | tr -d "$tick" || true)
  if [ -z "$refs" ]; then
    echo "FAIL: table row has no commit reference"
    fail=1
    continue
  fi
  [ "$shallow" = 0 ] || continue
  for r in $refs; do
    if ! git -C "$repo" cat-file -e "$r^{commit}" 2>/dev/null; then
      echo "FAIL: referenced commit is absent from history: $r"
      fail=1
      continue
    fi
    if ! git -C "$repo" show --name-only --format= "$r" |
         grep -qE '^tools/pascal/kistochka/'; then
      echo "FAIL: referenced commit does not touch tools/pascal/kistochka/: $r"
      fail=1
    fi
  done
done <"$work/rows.txt"

[ "$fail" = 0 ] || exit 1
if [ "$shallow" = 1 ]; then
  echo "README-CODEGEN-REFS-PARTIAL: $count rows have valid shape; history is shallow"
else
  echo "README-CODEGEN-REFS-PASS: $count rows point to live Kistochka commits"
fi
