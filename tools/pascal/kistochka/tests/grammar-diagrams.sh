#!/bin/sh
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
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

# Ліві частини правил з блоку ```ebnf ... ``` у README. Тільки sed і grep:
# гард межі забороняє нові потокові мови розбору в ранерах.
sed -n '/^```ebnf/,/^```/p' "$readme" |
  grep -oE '^[a-z][a-z-]*' | sort -u >"$work/ebnf.txt"

# Імена, для яких є діаграма: рядок виду "ім'я ──>" або "ім'я ──┬─".
grep -oE '^[a-z][a-z-]* +──' "$diagrams" | cut -d' ' -f1 | sort -u >"$work/diagrams.txt"

# Імена, зняті з коду: дозволені, але мусять бути оголошені в документі.
sed -n '/^## Правила, зняті з коду/,$p' "$diagrams" |
  grep -E '^- [a-z][a-z-]*$' | sed 's/^- //' | sort -u >"$work/declared.txt"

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
