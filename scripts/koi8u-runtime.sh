#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Розпізнавання KOI8-U на раннері: перевірка й підготовка середовища.
#
# Навіщо: внутрішній текст WSM зберігається в KOI8-U (RFC 2319, CP 21866),
# а раннери GitHub типово працюють у UTF-8. Тому кожен крок, що читає або
# друкує наш текст, мусить мати робочий перекодувач і (коли є) локаль
# uk_UA.KOI8-U. Скрипт ідемпотентний: повторний запуск нічого не ламає.
#
# Коди виходу:
#   0 — KOI8-U розпізнається: iconv знає сторінку, зворотне перетворення
#       збігається байт-у-байт; локаль згенерована або вже є;
#   1 — перекодування зіпсоване (це помилка, а не попередження).
set -eu

sample='привіт, ґанок, їжак, єнот'

fail() {
  echo "koi8u-runtime: $*" >&2
  exit 1
}

# 1. iconv мусить знати KOI8-U. Це частина glibc, не додатковий пакет.
if ! iconv -l | tr ' ' '\n' | grep -qx 'KOI8-U//'; then
  fail "iconv не знає KOI8-U — перекодування неможливе"
fi
echo "ok: iconv знає KOI8-U"

# 2. Зворотне перетворення мусить бути точним: UTF-8 → KOI8-U → UTF-8.
printf '%s' "$sample" | iconv -f UTF-8 -t KOI8-U > /tmp/koi8u-rt.bin \
  || fail "перекодування в KOI8-U не вдалося"
back=$(iconv -f KOI8-U -t UTF-8 < /tmp/koi8u-rt.bin) \
  || fail "зворотне перекодування не вдалося"
[ "$back" = "$sample" ] || fail "зворотне перетворення не збігається: '$back'"
bytes=$(wc -c < /tmp/koi8u-rt.bin | tr -d ' ')
chars=$(printf '%s' "$sample" | wc -m | tr -d ' ')
[ "$bytes" -eq "$chars" ] || fail "у KOI8-U очікували 1 байт на символ: $bytes ≠ $chars"
echo "ok: зворотне перетворення точне, $bytes байтів на $chars символів (1 байт/символ)"

# 3. Локаль uk_UA.KOI8-U — якщо в системі є таблиці локалей.
if [ -f /usr/share/i18n/charmaps/KOI8-U.gz ] || [ -f /usr/share/i18n/charmaps/KOI8-U ]; then
  if localedef -i uk_UA -f KOI8-U uk_UA.KOI8-U 2>/dev/null; then
    echo "ok: локаль uk_UA.KOI8-U згенеровано"
  else
    echo "warn: локаль uk_UA.KOI8-U не згенерувалася (не критично для перекодування)"
  fi
else
  echo "warn: таблиць локалей немає в системі — локаль пропущено, iconv працює"
fi

# 4. Чи приймає компілятор FPC кодову сторінку KOI8-U в джерелі?
#    FPC має одиницю cpkoi8_u у RTL (додана 2017 року, rtl/charmaps/cpkoi8_u.pas,
#    зареєстрована в cpall), але не кожна збірка компілятора вносить її до
#    таблиці {$codepage}. Тому не падаємо, а чесно повідомляємо стан.
if command -v fpc >/dev/null 2>&1; then
  probe=$(mktemp -d)
  printf 'program cpk;\n{$mode objfpc}{$codepage cpkoi8_u}\nbegin\nend.\n' > "$probe/cpk.pas"
  if fpc -Mobjfpc -FU"$probe" -FE"$probe" -o"$probe/cpk" "$probe/cpk.pas" >"$probe/log" 2>&1; then
    echo "ok: FPC приймає {\$codepage cpkoi8_u}"
  elif grep -q 'Unknown codepage' "$probe/log"; then
    echo "warn: ця збірка FPC не знає cpkoi8_u — джерела тримаємо в KOI8-U без директиви"
  else
    echo "warn: перевірка {\$codepage cpkoi8_u} не вдалася (див. лог вище)"
  fi
  rm -rf "$probe"
else
  echo "warn: fpc не встановлено — перевірку кодової сторінки пропущено"
fi

echo "KOI8U_RUNTIME_OK"
