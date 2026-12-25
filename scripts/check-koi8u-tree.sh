#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Ратчет: скільки Pascal-джерел ще в KOI8-U (вказівка власника 2026-12-21).
#
# Міряє git ls-files '*.pas' '*.lpr' '*.pp', які (а) містять байти поза ASCII
# і (б) НЕ читаються як UTF-8. Це і є "ще не перекодовані": після міграції таких
# має бути нуль, і ратчет стежить, щоб жоден новий KOI8-U-файл не повернувся.
#
# Правило: база лише зменшується. Перевищення - помилка збірки.
# Стало менше - скрипт просить знизити базу, щоб вона не брехала.
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"
baseline=${1:-tools/encoding/koi8u-tree-baseline.txt}

[ -s "$baseline" ] || { echo "ПОМИЛКА: немає бази ($baseline)" >&2; exit 2; }
base=$(grep -E '^KOI8U_TREE (utf8|koi8u)=[0-9]+$' "$baseline" | tail -1 | sed 's/.*=//')
[ -n "$base" ] || { echo "ПОМИЛКА: у базі немає рядка KOI8U_TREE" >&2; exit 2; }

now=0
for f in $(git ls-files '*.pas' '*.lpr' '*.pp'); do
  [ -f "$f" ] || continue
  LC_ALL=C grep -q '[^ -~	]' "$f" 2>/dev/null || continue
  iconv -f UTF-8 -t UTF-8 "$f" >/dev/null 2>&1 && continue
  now=$((now + 1))
done

echo "KOI8U_TREE koi8u=$now база=$base"
if [ "$now" -gt "$base" ]; then
  echo "ПОМИЛКА: KOI8-U-джерел побільшало ($now > $base). Перекодуй: sh scripts/migrate-koi8u-to-utf8.sh" >&2
  exit 1
fi
if [ "$now" -lt "$base" ]; then
  echo "добре: стало менше. Зниж базу $baseline до koi8u=$now"
fi
