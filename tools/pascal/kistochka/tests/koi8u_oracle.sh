#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Еталон KOI8-U мусить бути повним і несуперечливим.
#
# Таблиця згенерована з наявної реалізації (кодек koi8_u у Python), а не
# написана з голови. Цей вартовий ловить те, що можна перевірити без
# самої Кісточки: чи всі 256 байтів описані, чи нижня половина — ASCII
# identity, і чи жодна кодова точка не повторюється.

set -eu

here=$(dirname "$0")
oracle=$here/../../../pascal/koi8_u_oracle.txt
[ -f "$oracle" ] || { echo "FAIL: немає $oracle"; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

grep -E '^[0-9A-F]{2} [0-9A-F]{4}$' "$oracle" >"$work/pairs.txt"

n=$(wc -l <"$work/pairs.txt" | tr -d ' ')
[ "$n" = "256" ] || { echo "FAIL: у таблиці $n рядків, треба 256"; exit 1; }

fail=0

# Нижня половина: байт == кодова точка.
bad_low=$(awk '$1 != $2' "$work/pairs.txt" | awk '{ if (strtonum("0x" $1) < 128) print }' 2>/dev/null || true)
if [ -z "$bad_low" ]; then
  # awk без strtonum: перевіряємо через порівняння шістнадцяткових рядків
  bad_low=$(grep -E '^(0[0-7][0-9A-F]) ' "$work/pairs.txt" | awk '$1 != $2')
fi
if [ -n "$bad_low" ]; then
  echo "FAIL: нижня половина не ASCII identity:"
  echo "$bad_low" | head -3
  fail=1
fi

# Кожен байт рівно один раз.
dup=$(cut -d' ' -f1 "$work/pairs.txt" | sort | uniq -d)
[ -z "$dup" ] || { echo "FAIL: байти повторюються: $dup"; fail=1; }

# Кожна кодова точка рівно один раз (крім керівних 00-1F, які можуть
# збігатися лише з собою).
dupc=$(cut -d' ' -f2 "$work/pairs.txt" | sort | uniq -d)
[ -z "$dupc" ] || { echo "FAIL: кодові точки повторюються: $dupc"; fail=1; }

[ "$fail" = 0 ] || exit 1
echo "KOI8U-ORACLE-PASS: 256 байтів, нижня половина ASCII identity, повторів немає"
