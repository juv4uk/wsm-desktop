#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Ратчет: скільки Pascal-джерел ще в UTF-8 із не-ASCII (вказівка власника #2506).
#
# Міряє git ls-files '*.pas' '*.lpr' '*.pp', які (а) містять байти поза ASCII
# і (б) читаються як UTF-8. Це і є "ще не перекодовані": KOI8-U-файл як UTF-8
# не читається, тож у лічильник не потрапляє.
#
# Правило: база лише зменшується. KOI8-U виключається за Git working-tree-encoding, а не за евристикою байтів.
# Стало менше - скрипт просить знизити базу, щоб вона не брехала.
set -eu

root=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$root"
baseline=${1:-tools/encoding/koi8u-tree-baseline.txt}

[ -s "$baseline" ] || { echo "ПОМИЛКА: немає бази ($baseline)" >&2; exit 2; }
base=$(grep -E '^KOI8U_TREE utf8=[0-9]+$' "$baseline" | tail -1 | sed 's/.*utf8=//')
[ -n "$base" ] || { echo "ПОМИЛКА: у базі немає рядка KOI8U_TREE" >&2; exit 2; }

now=0
for f in $(git ls-files '*.pas' '*.lpr' '*.pp'); do
  [ -f "$f" ] || continue
  # A KOI8-U worktree can accidentally be valid UTF-8 byte-for-byte.
  # Trust Git's declared encoding instead of inferring UTF-8 from bytes alone.
  attr_line=$(git check-attr --cached working-tree-encoding -- "$f")
  working_tree_encoding=${attr_line##*: }
  case "$working_tree_encoding" in
    KOI8-U|KOI8U|CP21866) continue ;;
  esac
  LC_ALL=C grep -q '[^ -~\t]' "$f" 2>/dev/null || continue
  iconv -f UTF-8 -t UTF-8 "$f" >/dev/null 2>&1 || continue
  now=$((now + 1))
  printf 'KOI8U_TREE_UTF8_SOURCE=%s; working-tree-encoding=%s\n' "$f" "$working_tree_encoding"
done
echo "KOI8U_TREE utf8=$now база=$base"
if [ "$now" -gt "$base" ]; then
  echo "ПОМИЛКА: джерел у UTF-8 побільшало ($now > $base). Перекодуй: sh scripts/koi8u-convert.sh --write <шлях>" >&2
  exit 1
fi
if [ "$now" -lt "$base" ]; then
  echo "добре: стало менше. Зниж базу $baseline до utf8=$now"
fi
