#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Одна локаль на hosted-раннері: UTF-8, і жодного перекодування лог-потоку.
#
# Історія. До міграції 2026-12-21 дерево було в KOI8-U, і цей скрипт ставив
# LC_CTYPE=uk_UA.KOI8-U, а кожен потік stdout/stderr завертав у
# `iconv -f KOI8-U -t UTF-8`, щоб GitHub показував український текст. Після
# міграції виробники друкують UTF-8, і те саме перекодування стало дефектом:
# iconv на UTF-8-виводі псує кожну кириличну літеру (`U+00D0 U+201D U+00D0 U+00BE …`
# замість «Доводимо»), а сирі байти островів (клітинки, слоти CP437 у драйвері
# fp, розкладка клавіатури) тихо переписує в інше кодування.
#
# Тому робота скрипта тепер така:
#   1. вибрати UTF-8-локаль: uk_UA.UTF-8, якщо образ має джерела uk_UA
#      (генеруємо так само, як раніше генерували uk_UA.KOI8-U), інакше C.UTF-8,
#      який Ubuntu 24.04 має завжди;
#   2. довести, що локаль справді UTF-8 і що grep бачить український текст;
#   3. НЕ чіпати байти лог-потоку: фільтра-перекодувальника більше немає.
#
# Назва файла лишається історичною: на неї посилаються
# scripts/check-runner-runtime.sh і tests/test-koi8u-runner-log-boundary.sh.
set -eu

: "${RUNNER_TEMP:?RUNNER_TEMP is required}"
: "${GITHUB_ENV:?GITHUB_ENV is required}"

fail() {
  printf 'UTF8_LOG_BOUNDARY_FAIL: %s\n' "$*" >&2
  exit 1
}

command -v iconv >/dev/null 2>&1 || fail 'iconv is missing'
command -v locale >/dev/null 2>&1 || fail 'locale is missing'

# charmap_of ЛОКАЛЬ - яка кодова сторінка в цієї локалі; порожньо, якщо локалі немає.
charmap_of() {
  env -u LC_ALL -u LANG LC_CTYPE="$1" locale charmap 2>/dev/null || true
}

# Джерела uk_UA дає пакет locales; ставимо його лише коли справді немає.
ensure_uk_ua_sources() {
  [ -r /usr/share/i18n/locales/uk_UA ] && return 0
  command -v apt-get >/dev/null 2>&1 || return 1
  command -v sudo >/dev/null 2>&1 || return 1
  # Політика репозиторію: джерела Microsoft прибираються перед кожним
  # оновленням списків пакетів (tests/test-apt-sources.sh).
  log="$RUNNER_TEMP/apt-drop-microsoft.log"
  scripts/apt-drop-microsoft.sh >"$log" 2>&1 || { cat "$log" >&2; return 1; }
  sudo apt-get update -qq || return 1
  sudo apt-get install -y -qq --no-install-recommends locales || return 1
  [ -r /usr/share/i18n/locales/uk_UA ]
}

# generate_uk_ua_utf8 - зібрати uk_UA.UTF-8 з джерел, як раніше збирали KOI8-U.
generate_uk_ua_utf8() {
  command -v localedef >/dev/null 2>&1 || return 1
  if command -v sudo >/dev/null 2>&1; then
    sudo localedef -i uk_UA -f UTF-8 uk_UA.UTF-8 >/dev/null 2>&1 || return 1
  else
    localedef -i uk_UA -f UTF-8 uk_UA.UTF-8 >/dev/null 2>&1 || return 1
  fi
  [ "$(charmap_of uk_UA.UTF-8)" = UTF-8 ]
}

target_locale=
if [ "$(charmap_of uk_UA.UTF-8)" = UTF-8 ]; then
  target_locale=uk_UA.UTF-8
elif ensure_uk_ua_sources && generate_uk_ua_utf8; then
  target_locale=uk_UA.UTF-8
else
  # Образ без джерел uk_UA: C.UTF-8 є в Ubuntu 24.04 завжди і є UTF-8.
  for candidate in C.UTF-8 C.utf8; do
    if [ "$(charmap_of "$candidate")" = UTF-8 ]; then
      target_locale=$candidate
      break
    fi
  done
fi
[ -n "$target_locale" ] || fail 'no UTF-8 locale in the image (neither uk_UA.UTF-8 nor C.UTF-8)'

# Старі змінні KOI8-U-локалі не мають пережити цей крок.
unset LC_ALL
export LANG=C
export LC_CTYPE="$target_locale"
charmap=$(locale charmap)
[ "$charmap" = UTF-8 ] || fail "expected UTF-8 charmap, got $charmap ($target_locale)"

# Дві проби. Перша: український текст у UTF-8 переживає iconv байт у байт
# (перекодування більше не потрібне і не робиться). Друга: у цій локалі grep
# бачить українську літеру як текст - саме це ламалося в KOI8-U-локалі.
probe="$RUNNER_TEMP/utf8-locale-probe.txt"
printf '\320\237\321\200\320\270\320\262\321\226\321\202' > "$probe"
iconv -f UTF-8 -t UTF-8 < "$probe" | cmp -s - "$probe" \
  || fail 'UTF-8 probe does not survive iconv unchanged'
grep -qF "$(printf '\320\270')" "$probe" \
  || fail 'grep cannot match Ukrainian text in the selected UTF-8 locale'

{
  printf '%s\n' 'LC_ALL='
  printf '%s\n' 'LANG=C'
  printf "LC_CTYPE=$target_locale\n"
} >> "$GITHUB_ENV"

printf '%s\n' "UTF8_LOG_BOUNDARY_READY: LC_CTYPE=$target_locale (UTF-8); GitHub log output is not transcoded"
