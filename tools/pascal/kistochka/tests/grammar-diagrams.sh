#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Чи не розійшлися синтаксичні діаграми Вірта з граматикою в README.
#
# Діаграми мають сенс, лише поки описують ту саму мову, що й EBNF. Цей
# вартовий ловить саме розходження: правило, яке є в README, але не має
# діаграми, і діаграму, що описує правило, якого в README немає.

set -eu

here=$(dirname "$0")
root=$here/..
readme=$root/README.md
diagrams=$root/GRAMMAR-DIAGRAMS.md

[ -f "$readme" ] || { echo "FAIL: немає $readme"; exit 1; }
[ -f "$diagrams" ] || { echo "FAIL: немає $diagrams"; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Ліві частини правил з блоку ```ebnf ... ``` у README.
awk '/^```ebnf/{on=1;next} /^```/{on=0} on' "$readme" |
  grep -oE '^[a-z][a-z-]*' | sort -u >"$work/ebnf.txt"

# Імена, для яких є діаграма: рядок виду "ім'я ──▶" або "ім'я ──┬─".
grep -oE '^[a-z][a-z-]* +──' "$diagrams" | awk '{print $1}' | sort -u >"$work/diagrams.txt"

# Імена, зняті з коду: дозволені, але мусять бути оголошені в документі.
awk '/^## Правила, зняті з коду/{on=1;next} on && /^```$/{if(seen){exit}else{seen=1;next}} on' \
  "$diagrams" | tr ' ' '\n' | grep -E '^[a-z]' | sort -u >"$work/declared.txt"

missing=$(comm -23 "$work/ebnf.txt" "$work/diagrams.txt")
extra=$(comm -13 "$work/ebnf.txt" "$work/diagrams.txt" | comm -23 - "$work/declared.txt")

fail=0
if [ -n "$missing" ]; then
  echo "FAIL: правила є в README, але без діаграми:"
  echo "$missing" | sed 's/^/  /'
  fail=1
fi
if [ -n "$extra" ]; then
  echo "FAIL: діаграми описують правила, яких немає в README:"
  echo "$extra" | sed 's/^/  /'
  fail=1
fi

[ "$fail" = 0 ] || exit 1
echo "GRAMMAR-DIAGRAMS-PASS: $(wc -l <"$work/ebnf.txt" | tr -d ' ') правил README мають діаграми"
