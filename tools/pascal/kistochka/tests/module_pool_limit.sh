#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Verify that a long uses chain is rejected at the static arena-pool limit.
set -eu

export LC_ALL=C

kistochka=${1:-}
if [ -z "$kistochka" ] || [ ! -x "$kistochka" ]; then
  echo "SKIP: Kistochka binary is unavailable"
  exit 0
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM

chain=20
i=1
while [ "$i" -le "$chain" ]; do
  next=$((i + 1))
  if [ "$i" -eq "$chain" ]; then
    printf 'unit kpool%d;\ninterface\nimplementation\nend.\n' "$i" >"$work/kpool$i.pas"
  else
    printf 'unit kpool%d;\ninterface\nuses kpool%d;\nimplementation\nend.\n' \
      "$i" "$next" >"$work/kpool$i.pas"
  fi
  i=$next
done
printf 'program kpool_main;\nuses kpool1;\nbegin\nend.\n' >"$work/kpool_main.pas"

set +e
"$kistochka" -o "$work/kpool_main" "$work/kpool_main.pas" >"$work/out.txt" 2>&1
rc=$?
set -e

if [ "$rc" -eq 0 ]; then
  echo "FAIL: Kistochka accepted a $chain-module chain beyond the arena pool"
  sed -n '1,5p' "$work/out.txt"
  exit 1
fi

if [ "$rc" -ne 2 ]; then
  echo "FAIL: expected resource-limit exit code 2, got $rc"
  sed -n '1,5p' "$work/out.txt"
  exit 1
fi

if ! grep -Fq 'KISTOCHKA_ARENA_POOL_LIMIT' "$work/out.txt"; then
  echo "FAIL: rejection did not report the arena-pool limit"
  sed -n '1,5p' "$work/out.txt"
  exit 1
fi

echo "PASS: $chain-module chain rejected at the arena-pool limit (exit 2)"
