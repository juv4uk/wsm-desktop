#!/bin/sh
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Межа пулу арен: ланцюг uses, довший за місткість пулу, має відмовляти
# зрозумілою діагностикою, а не писати за межу Visiting[].
#
# Кожен розібраний модуль уже взяв арену з пулу, тож місткість рахується
# як "завершені модулі + ті, що зараз у стеку обходу". Тут будується
# ланцюг із 20 модулів: 16 арен не вистачає, і драйвер мусить відмовити
# кодом 2 зі словами про пул арен.
set -eu

kistochka=${1:-}
if [ -z "$kistochka" ] || [ ! -x "$kistochka" ]; then
  echo "SKIP: немає зібраної Кісточки ($kistochka)"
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
  echo "FAIL: Кісточка зібрала ланцюг із $chain модулів понад місткість пулу"
  sed -n '1,5p' "$work/out.txt"
  exit 1
fi

if [ "$rc" -ne 2 ]; then
  echo "FAIL: очікували код 2 (межа ресурсу), отримали $rc"
  sed -n '1,5p' "$work/out.txt"
  exit 1
fi

if ! grep -q 'забагато модулів для пулу арен' "$work/out.txt"; then
  echo "FAIL: відмова без зрозумілої причини про пул арен"
  sed -n '1,5p' "$work/out.txt"
  exit 1
fi

echo "PASS: ланцюг із $chain модулів відхилено межею пулу арен (код 2)"
