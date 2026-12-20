#!/bin/sh
# Байти, а не локаль: джерела й документи - KOI8-U, і grep у UTF-8
# локалі вважав би їх двійковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Вартовий самозбору: Кісточка мусить розібрати власні джерела.
#
# Ця перевірка ловить поломку, яку не бачить жоден інший тест: драйвер
# kistochka.lpr може перестати розбиратися власним парсером, хоч усі
# фікстури й селфтести лишаються зеленими (саме так main став червоним
# після #2445 - змінна з іменем вбудованого типу Word).
#
# Драйвер тягне решту модулів через uses, тож "розібрано kistochka.lpr"
# означає "розібрано весь компілятор".
set -eu

kistochka=${1:-}
source_file=${2:-kistochka/kistochka.lpr}

if [ -z "$kistochka" ] || [ ! -x "$kistochka" ]; then
  echo "SKIP: немає зібраної Кісточки ($kistochka)"
  exit 0
fi

if [ ! -f "$source_file" ]; then
  echo "FAIL: немає джерела для самозбору ($source_file)"
  exit 1
fi

output=$("$kistochka" "$source_file" 2>&1) || status=$?
status=${status:-0}

if [ "$status" -ne 0 ]; then
  echo "FAIL: саморозбір - Кісточка не розібрала власне джерело $source_file (код $status)"
  echo "$output" | head -5
  exit 1
fi

if ! printf '%s\n' "$output" | grep -Fx 'Kistochka: syntax accepted' >/dev/null; then
  echo "FAIL: саморозбір - драйвер не підтвердив прийняття $source_file"
  echo "$output" | head -5
  exit 1
fi

echo "PASS: саморозбір - $source_file розібрано власним парсером"
