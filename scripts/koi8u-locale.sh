#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Вмикає KOI8-U на ранері: генерує локаль uk_UA.KOI8-U і виставляє її
# типовою для поточного кроку.
#
# Навіщо: джерела й вивід інструментів у нас у KOI8-U, а типові ранери
# мають лише C.UTF-8. У UTF-8 локалі sed/grep/sort трактують байти ≥ $80
# як некоректні послідовності й мовчки не зіставляють нічого — саме на
# цьому падали перевірки (#2620, #2656).
#
# Використання у кроці:
#   . scripts/koi8u-locale.sh
set -eu

if command -v localedef >/dev/null 2>&1; then
  :
else
  (sudo apt-get update -qq && sudo apt-get install -y --no-install-recommends locales) >/dev/null 2>&1 || true
fi

if command -v localedef >/dev/null 2>&1; then
  sudo localedef -i uk_UA -f KOI8-U uk_UA.KOI8-U 2>/dev/null \
    || localedef -i uk_UA -f KOI8-U uk_UA.KOI8-U 2>/dev/null || true
fi

if locale -a 2>/dev/null | grep -qix 'uk_UA.koi8-u'; then
  LC_ALL=uk_UA.KOI8-U
  LANG=uk_UA.KOI8-U
  export LC_ALL LANG
  echo "koi8u-locale: увімкнено uk_UA.KOI8-U"
else
  # Запасний шлях: KOI8-U — 8-бітна таблиця, тож C-локаль теж байто-прозора.
  LC_ALL=C
  LANG=C
  export LC_ALL LANG
  echo "koi8u-locale: uk_UA.KOI8-U недоступна, працюємо в C (байто-прозоро)"
fi
