#!/bin/sh
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 VOLNOSTI authors
#
# Відмови wsm-partition.
#
# ValidateTarget - це остання брама перед заміною таблиці розділів. Кожна
# її відмова мусить спрацьовувати ОКРЕМО: якщо зламається одна, решта
# мовчки пропустить небезпечну ціль.
#
# Refuse() завершує процес кодом 10, тож усередині самотесту це не
# перевірити - запускаємо програму як підпроцес.
#
# Запуск: sh tests/test-wsm-partition-refusals.sh

set -eu

repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
cd "$repo"

bin=./tools/pascal/wsm-partition
fails=0
checks=0

fail() {
  echo "  FAIL  $*" >&2
  fails=$((fails + 1))
}

# Чекаємо відмову з конкретним кодом. Код відмови важливіший за текст:
# саме за ним розрізняють, ЯКА перевірка спрацювала.
expect_refusal() {
  name=$1
  code=$2
  shift 2
  checks=$((checks + 1))
  if out=$("$bin" "$@" 2>&1); then
    fail "$name - команда не відмовила"
    return
  else
    # Захоплюємо статус саме невдалої команди. Після fi статус compound
    # if може бути нульовим, навіть коли умова була хибною.
    status=$?
  fi
  if [ "$status" -ne 10 ]; then
    fail "$name - код $status, а не 10"
    return
  fi
  case $out in
    *"refused:$code:"*) echo "  PASS  $name" ;;
    *) fail "$name - інша причина: $out" ;;
  esac
}

[ -x "$bin" ] || make -C tools/pascal wsm-partition >/dev/null

# Ціла ціль, від якої відмовляємось по одному правилу за раз.
good_size=68719476736   # 64 ГіБ

expect_refusal 'розділ замість диска' 'disk.path' \
  --disk /dev/sda1 --size "$good_size" --firmware uefi --ack /dev/sda1

expect_refusal 'невідома прошивка' 'disk.firmware' \
  --disk /dev/sda --size "$good_size" --firmware coreboot --ack /dev/sda

expect_refusal 'диск тримає робочу систему' 'disk.running-system' \
  --disk /dev/sda --size "$good_size" --firmware uefi --ack /dev/sda \
  --holds-running-system

expect_refusal 'замалий диск' 'disk.too-small' \
  --disk /dev/sda --size 1073741824 --firmware uefi --ack /dev/sda

expect_refusal 'підтвердження не називає диск' 'disk.acknowledgement' \
  --disk /dev/sda --size "$good_size" --firmware uefi --ack /dev/sdb

# Розмір, прошивка й підтвердження валідні, але фактичний розмір
# відрізняється від того, який було зафіксовано під час попереднього огляду.
# 64 ГіБ проти 32 ГіБ - навмисно більше за дозволений відсоток дрейфу.
expect_refusal 'розмір диска змінився після огляду' 'disk.size-drift' \
  --disk /dev/sda --size "$good_size" --firmware uefi --ack /dev/sda \
  --expected-size 34359738368

expect_acceptance() {
  name=$1
  shift
  checks=$((checks + 1))
  if out=$("$bin" "$@" 2>&1); then
    case $out in
      *'"executed":false'*) echo "  PASS  $name" ;;
      *) fail "$name - очікувався план без виконання: $out" ;;
    esac
  else
    status=$?
    fail "$name - команда відмовила з кодом $status: $out"
  fi
}

# 1 TB witness: 2% від 1000204886016 байтів не є цілим числом.
# Перша ціла різниця нижче порога приймається, наступний байт уже відхиляється.
one_tb=1000204886016
two_percent_floor=$((one_tb / 50))
below_limit=$((one_tb + two_percent_floor))
above_limit=$((below_limit + 1))

expect_acceptance '1 TB: дрейф на цілу частину 2% лишається допустимим' \
  --disk /dev/sda --size "$below_limit" --firmware uefi --ack /dev/sda \
  --expected-size "$one_tb"

expect_refusal '1 TB: перший байт понад 2% відхиляється' 'disk.size-drift' \
  --disk /dev/sda --size "$above_limit" --firmware uefi --ack /dev/sda \
  --expected-size "$one_tb"

expect_usage_refusal() {
  name=$1
  shift
  checks=$((checks + 1))
  if out=$($bin "$@" 2>&1); then
    fail "$name - команда не відмовила"
    return
  else
    status=$?
  fi
  if [ "$status" -ne 2 ]; then
    fail "$name - код $status, а не 2"
    return
  fi
  case $out in
    *"must be a positive decimal integer"*) echo "  PASS  $name" ;;
    *) fail "$name - інша причина: $out" ;;
  esac
}

expect_usage_refusal 'нечисловий очікуваний розмір' \
  --disk /dev/sda --size "$good_size" --firmware uefi --ack /dev/sda \
  --expected-size definitely-not-a-number

expect_usage_refusal 'нульовий очікуваний розмір' \
  --disk /dev/sda --size "$good_size" --firmware uefi --ack /dev/sda \
  --expected-size 0

echo
echo "Перевірок: $checks, невдач: $fails"
if [ "$fails" -gt 0 ]; then
  echo 'Є невдачі' >&2
  exit 1
fi
echo 'усі перевірки пройдено'
