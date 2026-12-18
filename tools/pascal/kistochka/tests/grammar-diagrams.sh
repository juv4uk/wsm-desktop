#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Чи не роз╕йшлися синтаксичн╕ д╕аграми В╕рта з граматикою в README.
#
# Д╕аграми мають сенс, лише поки описують ту саму мову, що й EBNF. Цей
# вартовий ловить саме розходження: правило, яке ╓ в README, але не ма╓
# д╕аграми, ╕ д╕аграму, що опису╓ правило, якого в README нема╓.

set -eu

# KOI8-U: grep я┐ п╩п╬п╨п╟п╩я√ UTF-8 п╡п╡п╟п╤п╟я■ п╨п╦я─п╦п╩п╦я├я▌ п╢п╡я√п╧п╨п╬п╡п╦п╪ я┌п╣п╨я│я┌п╬п╪
# я√ п╢я─я┐п╨я┐я■ б╚binary file matchesб╩ п╥п╟п╪я√я│я┌я▄ п╥п╠я√пЁя┐. C-п╩п╬п╨п╟п╩я▄ я├я▄п╬пЁп╬ п╫п╣ я─п╬п╠п╦я┌я▄.
export LC_ALL=C

here=$(dirname "$0")
root=$here/..
readme=$root/README.md
diagrams=$root/GRAMMAR-DIAGRAMS.md

[ -f "$readme" ] || { echo "FAIL: нема╓ $readme"; exit 1; }
[ -f "$diagrams" ] || { echo "FAIL: нема╓ $diagrams"; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Л╕в╕ частини правил з блоку ```ebnf ... ``` у README. Т╕льки sed ╕ grep:
# гард меж╕ забороня╓ нов╕ потоков╕ мови розбору в ранерах.
sed -n '/^```ebnf/,/^```/p' "$readme" |
  grep -oE '^[a-z][a-z-]*' | sort -u >"$work/ebnf.txt"

# ╤мена, для яких ╓ д╕аграма: рядок виду "╕м'я ──>" або "╕м'я ──┬─".
grep -oE '^[a-z][a-z-]* +──' "$diagrams" | cut -d' ' -f1 | sort -u >"$work/diagrams.txt"

# ╤мена, знят╕ з коду: дозволен╕, але мусять бути оголошен╕ в документ╕.
sed -n '/^## Правила, знят╕ з коду/,$p' "$diagrams" |
  grep -E '^- [a-z][a-z-]*$' | sed 's/^- //' | sort -u >"$work/declared.txt"

missing=$(comm -23 "$work/ebnf.txt" "$work/diagrams.txt")
extra=$(comm -13 "$work/ebnf.txt" "$work/diagrams.txt" | comm -23 - "$work/declared.txt")

fail=0
if [ -n "$missing" ]; then
  echo "FAIL: правила ╓ в README, але без д╕аграми:"
  echo "$missing" | sed 's/^/  /'
  fail=1
fi
if [ -n "$extra" ]; then
  echo "FAIL: д╕аграми описують правила, яких нема╓ в README:"
  echo "$extra" | sed 's/^/  /'
  fail=1
fi

[ "$fail" = 0 ] || exit 1
echo "GRAMMAR-DIAGRAMS-PASS: $(wc -l <"$work/ebnf.txt" | tr -d ' ') правил README мають д╕аграми"
