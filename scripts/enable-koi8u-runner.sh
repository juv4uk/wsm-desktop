#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Розп╕знавання KOI8-U на ранер╕: локаль, iconv ╕ перев╕рка, що байти
# читаються саме як KOI8-U, а не як щось ╕нше.
#
# Нав╕що: у локал╕ C.UTF-8 grep ╕ sed вважають байти >= 0x80 некоректною
# посл╕довн╕стю ╕ ТИХО н╕чого не знаходять - саме так падали
# install-fpc-package.sh (не бачив рядка "встановлено: ...") ╕
# README-вартовий К╕сточки (бачив 1 рядок таблиц╕ зам╕сть 34).
#
# Скрипт ╕демпотентний ╕ не пада╓, якщо локаль згенерувати не вдалося:
# тод╕ в╕н чесно каже, що працю╓ в побайтовому режим╕ LC_ALL=C.
set -eu

export LC_ALL=C

say() { printf '%s\n' "$*"; }

# 1. Локаль uk_UA.KOI8-U, якщо ╓ можлив╕сть (на ранерах ╓ sudo).
locale_ok=0
if command -v locale-gen >/dev/null 2>&1; then
  if ! locale -a 2>/dev/null | grep -qix 'uk_UA\.koi8-u'; then
    if command -v sudo >/dev/null 2>&1 && sudo -n true 2>/dev/null; then
      sudo locale-gen uk_UA.KOI8-U >/dev/null 2>&1 || true
    else
      locale-gen uk_UA.KOI8-U >/dev/null 2>&1 || true
    fi
  fi
  if locale -a 2>/dev/null | grep -qix 'uk_UA\.koi8-u'; then
    locale_ok=1
  fi
fi

if [ "$locale_ok" = 1 ]; then
  say "KOI8U-RUNNER locale=uk_UA.KOI8-U"
  target_locale=uk_UA.KOI8-U
else
  say "KOI8U-RUNNER locale=C (побайтовий режим: uk_UA.KOI8-U згенерувати не вдалося)"
  target_locale=C
fi

# 2. iconv мусить знати KOI8-U - це перев╕рена реал╕зац╕я таблиц╕.
iconv -l 2>/dev/null | grep -qi 'KOI8-U' || {
  say "ПОМИЛКА: iconv не зна╓ KOI8-U" >&2
  exit 1
}

# 3. Перев╕рка насправд╕: слово Прив╕т у KOI8-U = F0 D2 C9 D7 A6 D4.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
printf '\360\322\311\327\246\324' > "$work/koi8u.bin"
printf '\320\237\321\200\320\270\320\262\321\226\321\202' | iconv -f UTF-8 -t KOI8-U > "$work/from_utf8.bin"
cmp -s "$work/koi8u.bin" "$work/from_utf8.bin" || {
  say "ПОМИЛКА: iconv да╓ не т╕ байти для Прив╕т" >&2
  exit 1
}
printf '\320\237\321\200\320\270\320\262\321\226\321\202' > "$work/expect.txt"
iconv -f KOI8-U -t UTF-8 "$work/koi8u.bin" | cmp -s - "$work/expect.txt" || {
  say "ПОМИЛКА: зворотне перекодування не зб╕га╓ться" >&2
  exit 1
}

# 4. Для наступних крок╕в у GitHub Actions - через GITHUB_ENV.
if [ -n "${GITHUB_ENV:-}" ]; then
  {
    echo "LC_ALL=$target_locale"
    echo "LANG=$target_locale"
    echo "KOI8U_RUNNER=1"
  } >> "$GITHUB_ENV"
  say "KOI8U-RUNNER exported LC_ALL=$target_locale"
fi

say "KOI8U-RUNNER-PASS iconv=ok roundtrip=ok"
