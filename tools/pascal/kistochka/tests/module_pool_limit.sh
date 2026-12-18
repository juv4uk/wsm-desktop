#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Межа пулу арен: ланцюг uses, довший за м╕стк╕сть пулу, ма╓ в╕дмовляти
# зрозум╕лою д╕агностикою, а не писати за межу Visiting[].
#
# Кожен роз╕браний модуль уже взяв арену з пулу, тож м╕стк╕сть раху╓ться
# як ~завершен╕ модул╕ + т╕, що зараз у стеку обходу~. Тут буду╓ться
# ланцюг ╕з 20 модул╕в: 16 арен не вистача╓, ╕ драйвер мусить в╕дмовити
# кодом 2 з╕ словами про пул арен.
set -eu

# KOI8-U: grep я┐ п╩п╬п╨п╟п╩я√ UTF-8 п╡п╡п╟п╤п╟я■ п╨п╦я─п╦п╩п╦я├я▌ п╢п╡я√п╧п╨п╬п╡п╦п╪ я┌п╣п╨я│я┌п╬п╪
# я√ п╢я─я┐п╨я┐я■ б╚binary file matchesб╩ п╥п╟п╪я√я│я┌я▄ п╥п╠я√пЁя┐. C-п╩п╬п╨п╟п╩я▄ я├я▄п╬пЁп╬ п╫п╣ я─п╬п╠п╦я┌я▄.
export LC_ALL=C

kistochka=${1:-}
if [ -z "$kistochka" ] || [ ! -x "$kistochka" ]; then
  echo "SKIP: нема╓ з╕брано╖ К╕сточки ($kistochka)"
  exit 0
fi

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM

chain=20
i=1
while [ "$i" -le "$chain" ]; do
  next=$((i + 1))
  if [ "$i" -eq "$chain" ]; then
    printf 'unit kpool%d;\ninterface\nimplementation\nend.\n' "$i" \
      >"$work/kpool$i.pas"
  else
    printf 'unit kpool%d;\ninterface\nuses kpool%d;\nimplementation\nend.\n' \
      "$i" "$next" >"$work/kpool$i.pas"
  fi
  i=$next
done
printf 'program kpool_main;\nuses kpool1;\nbegin\nend.\n' >"$work/kpool_main.pas"

set +e
"$kistochka" -o "$work/kpool_main" "$work/kpool_main.pas" \
  >"$work/out.txt" 2>&1
rc=$?
set -e

if [ "$rc" -eq 0 ]; then
  echo "FAIL: К╕сточка з╕брала ланцюг ╕з $chain модул╕в понад м╕стк╕сть пулу"
  sed -n '1,5p' "$work/out.txt"
  exit 1
fi

if [ "$rc" -ne 2 ]; then
  echo "FAIL: оч╕кували код 2 (межа ресурсу), отримали $rc"
  sed -n '1,5p' "$work/out.txt"
  exit 1
fi

if ! grep -q 'забагато модул╕в для пулу арен' "$work/out.txt"; then
  echo "FAIL: в╕дмова без зрозум╕ло╖ причини про пул арен"
  sed -n '1,5p' "$work/out.txt"
  exit 1
fi

echo "PASS: ланцюг ╕з $chain модул╕в в╕дхилено межею пулу арен (код 2)"
