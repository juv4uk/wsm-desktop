#!/usr/bin/env bash
# Байти, а не локаль: джерела й документи - KOI8-U, ╕ grep у UTF-8
# локал╕ вважав би ╖х дв╕йковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Кожен `apt-get update` у .github/ мусить спершу прибрати джерела
# Microsoft. ╤накше CDN Microsoft в╕дда╓ 403 на адресу раннера, apt
# виходить з кодом 100 - ╕ крок умира╓ до того, як запуститься наш код.
#
# Приклад пад╕ння (PR #1687):
#   E: Failed to fetch .../noble/InRelease  403  Forbidden
#   E: The repository '...' is no longer signed.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd -P)
DROP=apt-drop-microsoft.sh
fail=0

# grep -rn да╓ "шлях:рядок:текст". Чита╓мо перш╕ два поля через IFS,
# а решту рядка в╕дкида╓мо: текст теж м╕стить двокрапки, ╕ "до
# останньо╖" дало б текст зам╕сть номера.
while IFS=: read -r file line _rest; do
  [[ -n "${file:-}" ]] || continue
  file=${file#./}
  from=$(( line > 6 ? line - 6 : 1 ))
  if ! sed -n "${from},$((line - 1))p" "$ROOT/$file" | grep -q "$DROP"; then
    echo "FAIL $file:$line - apt-get update без $DROP"
    fail=1
  fi
done < <(cd "$ROOT" && grep -rn 'apt-get update' .github/)

[[ -f "$ROOT/scripts/$DROP" ]] || { echo "FAIL scripts/$DROP в╕дсутн╕й"; fail=1; }
[[ -x "$ROOT/scripts/$DROP" ]] || { echo "FAIL scripts/$DROP не виконуваний"; fail=1; }
grep -q 'set -euo pipefail' "$ROOT/scripts/$DROP" || { echo "FAIL $DROP без set -euo pipefail"; fail=1; }
grep -q 'н╕чого робити' "$ROOT/scripts/$DROP" || { echo "FAIL $DROP не ╕демпотентний"; fail=1; }

if [[ "$fail" -eq 0 ]]; then
  echo "PASS: кожен apt-get update прибира╓ джерела Microsoft"
fi
exit "$fail"
