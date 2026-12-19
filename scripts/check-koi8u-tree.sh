#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Ратчет: ск╕льки Pascal-джерел ще в UTF-8 ╕з не-ASCII (вказ╕вка власника #2506).
#
# М╕ря╓ git ls-files '*.pas' '*.lpr' '*.pp', як╕ (а) м╕стять байти поза ASCII
# ╕ (б) читаються як UTF-8. Це ╕ ╓ "ще не перекодован╕": KOI8-U-файл як UTF-8
# не чита╓ться, тож у л╕чильник не потрапля╓.
#
# Правило: база лише зменшу╓ться. Перевищення - помилка зб╕рки.
# Стало менше - скрипт просить знизити базу, щоб вона не брехала.
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"
baseline=${1:-tools/encoding/koi8u-tree-baseline.txt}

[ -s "$baseline" ] || { echo "ПОМИЛКА: нема╓ бази ($baseline)" >&2; exit 2; }
base=$(grep -E '^KOI8U_TREE utf8=[0-9]+$' "$baseline" | tail -1 | sed 's/.*utf8=//')
[ -n "$base" ] || { echo "ПОМИЛКА: у баз╕ нема╓ рядка KOI8U_TREE" >&2; exit 2; }

now=0
for f in $(git ls-files '*.pas' '*.lpr' '*.pp'); do
  [ -f "$f" ] || continue
  LC_ALL=C grep -q '[^ -~	]' "$f" 2>/dev/null || continue
  iconv -f UTF-8 -t UTF-8 "$f" >/dev/null 2>&1 || continue
  now=$((now + 1))
done

echo "KOI8U_TREE utf8=$now база=$base"
if [ "$now" -gt "$base" ]; then
  echo "ПОМИЛКА: джерел у UTF-8 поб╕льшало ($now > $base). Перекодуй: sh scripts/koi8u-convert.sh --write <шлях>" >&2
  exit 1
fi
if [ "$now" -lt "$base" ]; then
  echo "добре: стало менше. Зниж базу $baseline до utf8=$now"
fi
