#!/usr/bin/env bash
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Кожен `apt-get update` у .github/ мусить спершу прибрати джерела
# Microsoft. Інакше CDN Microsoft віддає 403 на адресу раннера, apt
# виходить з кодом 100 — і крок умирає до того, як запуститься наш код.
#
# Приклад падіння (PR #1687):
#   E: Failed to fetch .../noble/InRelease  403  Forbidden
#   E: The repository '...' is no longer signed.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd -P)
DROP=apt-drop-microsoft.sh
fail=0

# grep -rn дає «шлях:рядок:текст», а текст теж містить двокрапки —
# тому ріжемо рівно на перших двох полях, а не «до останньої».
while read -r file line; do
  [[ -n "$file" ]] || continue
  from=$(( line > 6 ? line - 6 : 1 ))
  if ! sed -n "${from},$((line - 1))p" "$ROOT/$file" | grep -q "$DROP"; then
    echo "FAIL $file:$line — apt-get update без $DROP"
    fail=1
  fi
done < <(cd "$ROOT" && grep -rn 'apt-get update' .github/ \
         | sed 's|^\./||' | awk -F: '{print $1, $2}')

[[ -f "$ROOT/scripts/$DROP" ]] || { echo "FAIL scripts/$DROP відсутній"; fail=1; }
[[ -x "$ROOT/scripts/$DROP" ]] || { echo "FAIL scripts/$DROP не виконуваний"; fail=1; }
grep -q 'set -euo pipefail' "$ROOT/scripts/$DROP" || { echo "FAIL $DROP без set -euo pipefail"; fail=1; }
grep -q 'нічого робити' "$ROOT/scripts/$DROP" || { echo "FAIL $DROP не ідемпотентний"; fail=1; }

if [[ "$fail" -eq 0 ]]; then
  echo "PASS: кожен apt-get update прибирає джерела Microsoft"
fi
exit "$fail"
