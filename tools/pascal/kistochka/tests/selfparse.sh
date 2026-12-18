#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Вартовий самозбору: К╕сточка мусить роз╕брати власн╕ джерела.
#
# Ця перев╕рка ловить поломку, яку не бачить жоден ╕нший тест: драйвер
# kistochka.lpr може перестати розбиратися власним парсером, хоч ус╕
# ф╕кстури й селфтести лишаються зеленими (саме так main став червоним
# п╕сля #2445 - зм╕нна з ╕менем вбудованого типу Word).
#
# Драйвер тягне решту модул╕в через uses, тож ~роз╕брано kistochka.lpr~
# означа╓ ~роз╕брано весь комп╕лятор~.
set -eu

# KOI8-U: grep я┐ п╩п╬п╨п╟п╩я√ UTF-8 п╡п╡п╟п╤п╟я■ п╨п╦я─п╦п╩п╦я├я▌ п╢п╡я√п╧п╨п╬п╡п╦п╪ я┌п╣п╨я│я┌п╬п╪
# я√ п╢я─я┐п╨я┐я■ б╚binary file matchesб╩ п╥п╟п╪я√я│я┌я▄ п╥п╠я√пЁя┐. C-п╩п╬п╨п╟п╩я▄ я├я▄п╬пЁп╬ п╫п╣ я─п╬п╠п╦я┌я▄.
export LC_ALL=C

kistochka=${1:-}
source_file=${2:-kistochka/kistochka.lpr}

if [ -z "$kistochka" ] || [ ! -x "$kistochka" ]; then
  echo "SKIP: нема╓ з╕брано╖ К╕сточки ($kistochka)"
  exit 0
fi

if [ ! -f "$source_file" ]; then
  echo "FAIL: нема╓ джерела для самозбору ($source_file)"
  exit 1
fi

output=$("$kistochka" "$source_file" 2>&1) || status=$?
status=${status:-0}

if [ "$status" -ne 0 ]; then
  echo "FAIL: саморозб╕р - К╕сточка не роз╕брала власне джерело $source_file (код $status)"
  echo "$output" | head -5
  exit 1
fi

if ! printf '%s\n' "$output" | grep -Fx 'Kistochka: syntax accepted' >/dev/null; then
  echo "FAIL: саморозб╕р - драйвер не п╕дтвердив прийняття $source_file"
  echo "$output" | head -5
  exit 1
fi

echo "PASS: саморозб╕р - $source_file роз╕брано власним парсером"
