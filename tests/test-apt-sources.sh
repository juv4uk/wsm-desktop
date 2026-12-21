#!/usr/bin/env bash
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# Кожен `apt-get update` у .github/ мусить спершу прибрати джерела
# Microsoft. Інакше CDN Microsoft віддає 403 на адресу раннера, apt
# виходить з кодом 100 - і крок умирає до того, як запуститься наш код.
#
# Приклад падіння (PR #1687):
#   E: Failed to fetch .../noble/InRelease  403  Forbidden
#   E: The repository '...' is no longer signed.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd -P)
DROP=apt-drop-microsoft.sh
fail=0

# grep -rn дає "шлях:рядок:текст". Читаємо перші два поля через IFS,
# а решту рядка відкидаємо: текст теж містить двокрапки, і "до
# останньої" дало б текст замість номера.
while IFS=: read -r file line _rest; do
  [[ -n "${file:-}" ]] || continue
  file=${file#./}
  from=$(( line > 6 ? line - 6 : 1 ))
  if ! sed -n "${from},$((line - 1))p" "$ROOT/$file" | grep -q "$DROP"; then
    echo "FAIL $file:$line - apt-get update без $DROP"
    fail=1
  fi
done < <(cd "$ROOT" && grep -rn 'apt-get update' .github/)

[[ -f "$ROOT/scripts/$DROP" ]] || { echo "FAIL scripts/$DROP відсутній"; fail=1; }
[[ -x "$ROOT/scripts/$DROP" ]] || { echo "FAIL scripts/$DROP не виконуваний"; fail=1; }
grep -q 'set -euo pipefail' "$ROOT/scripts/$DROP" || { echo "FAIL $DROP без set -euo pipefail"; fail=1; }
grep -q 'нічого робити' "$ROOT/scripts/$DROP" || { echo "FAIL $DROP не ідемпотентний"; fail=1; }

if [[ "$fail" -eq 0 ]]; then
  echo "PASS: кожен apt-get update прибирає джерела Microsoft"
fi
exit "$fail"
