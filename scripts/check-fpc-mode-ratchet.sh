#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 AHAPXICT
# Ратчет FPC mode (#3413): перелік файлів у {$mode objfpc} може лише коротшати.
#
# База — docs/compilers/fpc-mode-ratchet.txt: шлях на рядок, відсортовано
# (рядки з '#' — коментарі). Джерело правди для поточного стану — той самий
# перелік, що й для інвентарю #3414: `sh scripts/fpc-mode-inventory.sh`.
#
#   новий {$mode objfpc}, якого немає в базі        → FPC_MODE_RATCHET_NEW
#   файл із бази, який уже не {$mode objfpc}       → FPC_MODE_RATCHET_STALE
#   усе збігається                                  → FPC_MODE_RATCHET_PASS
#
# Другий бік важливий так само: перевів файл — прибери його з бази тим самим
# PR, інакше ратчет не звузиться й перевірка буде червоною.
#
# Змінні для самоперевірки (типово не задані):
#   FPC_MODE_RATCHET_BASE       інший шлях до бази (відносно кореня)
#   FPC_MODE_RATCHET_INVENTORY  готовий TSV інвентарю замість запуску скрипта
set -eu
LC_ALL=C
export LC_ALL

root=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
cd "$root"

base=${FPC_MODE_RATCHET_BASE:-docs/compilers/fpc-mode-ratchet.txt}
if [ ! -f "$base" ]; then
  echo "FPC_MODE_RATCHET_FAIL: немає бази $base" >&2
  exit 1
fi

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT HUP INT TERM

if [ -n "${FPC_MODE_RATCHET_INVENTORY:-}" ]; then
  cat "$FPC_MODE_RATCHET_INVENTORY"
else
  sh scripts/fpc-mode-inventory.sh
fi | awk -F'\t' '$4 == "objfpc" { print $1 }' | sort -u > "$tmp/now"

sed -e 's/#.*//' -e 's/[[:space:]]*$//' "$base" | grep -v '^$' | sort -u > "$tmp/base"

comm -23 "$tmp/now" "$tmp/base" > "$tmp/new"
comm -13 "$tmp/now" "$tmp/base" > "$tmp/stale"

status=0
while IFS= read -r path; do
  echo "FPC_MODE_RATCHET_NEW: $path — новий {\$mode objfpc}; пиши {\$mode fpc} або додай файл у $base свідомо" >&2
  status=1
done < "$tmp/new"

while IFS= read -r path; do
  echo "FPC_MODE_RATCHET_STALE: $path — уже не {\$mode objfpc}; прибери рядок із $base" >&2
  status=1
done < "$tmp/stale"

if [ "$status" -ne 0 ]; then
  exit 1
fi

count=$(wc -l < "$tmp/now" | tr -d ' ')
echo "FPC_MODE_RATCHET_PASS: objfpc=$count (база $base)"
