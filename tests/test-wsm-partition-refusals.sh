#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 VOLNOSTI authors
#
# В╕дмови wsm-partition.
#
# ValidateTarget - це остання брама перед зам╕ною таблиц╕ розд╕л╕в. Кожна
# ╖╖ в╕дмова мусить спрацьовувати ОКРЕМО: якщо злама╓ться одна, решта
# мовчки пропустить небезпечну ц╕ль.
#
# Refuse() завершу╓ процес кодом 10, тож усередин╕ самотесту це не
# перев╕рити - запуска╓мо програму як п╕дпроцес.
#
# Запуск: sh tests/test-wsm-partition-refusals.sh

set -eu

# KOI8-U: grep я┐ п╩п╬п╨п╟п╩я√ UTF-8 п╡п╡п╟п╤п╟я■ п╨п╦я─п╦п╩п╦я├я▌ п╢п╡я√п╧п╨п╬п╡п╦п╪ я┌п╣п╨я│я┌п╬п╪
# я√ п╢я─я┐п╨я┐я■ б╚binary file matchesб╩ п╥п╟п╪я√я│я┌я▄ п╥п╠я√пЁя┐. C-п╩п╬п╨п╟п╩я▄ я├я▄п╬пЁп╬ п╫п╣ я─п╬п╠п╦я┌я▄.
export LC_ALL=C

repo=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)
cd "$repo"

bin=./tools/pascal/wsm-partition
fails=0
checks=0

fail() {
  echo "  FAIL  $*" >&2
  fails=$((fails + 1))
}

# Чека╓мо в╕дмову з конкретним кодом. Код в╕дмови важлив╕ший за текст:
# саме за ним розр╕зняють, ЯКА перев╕рка спрацювала.
expect_refusal() {
  name=$1
  code=$2
  shift 2
  checks=$((checks + 1))
  if out=$("$bin" "$@" 2>&1); then
    fail "$name - команда не в╕дмовила"
    return
  else
    # Захоплю╓мо статус саме невдало╖ команди. П╕сля fi статус compound
    # if може бути нульовим, нав╕ть коли умова була хибною.
    status=$?
  fi
  if [ "$status" -ne 10 ]; then
    fail "$name - код $status, а не 10"
    return
  fi
  case $out in
    *"refused:$code:"*) echo "  PASS  $name" ;;
    *) fail "$name - ╕нша причина: $out" ;;
  esac
}

[ -x "$bin" ] || make -C tools/pascal wsm-partition >/dev/null

# Ц╕ла ц╕ль, в╕д яко╖ в╕дмовля╓мось по одному правилу за раз.
good_size=68719476736   # 64 Г╕Б

expect_refusal 'розд╕л зам╕сть диска' 'disk.path' \
  --disk /dev/sda1 --size "$good_size" --firmware uefi --ack /dev/sda1

expect_refusal 'нев╕дома прошивка' 'disk.firmware' \
  --disk /dev/sda --size "$good_size" --firmware coreboot --ack /dev/sda

expect_refusal 'диск трима╓ робочу систему' 'disk.running-system' \
  --disk /dev/sda --size "$good_size" --firmware uefi --ack /dev/sda \
  --holds-running-system

expect_refusal 'замалий диск' 'disk.too-small' \
  --disk /dev/sda --size 1073741824 --firmware uefi --ack /dev/sda

expect_refusal 'п╕дтвердження не назива╓ диск' 'disk.acknowledgement' \
  --disk /dev/sda --size "$good_size" --firmware uefi --ack /dev/sdb

# Розм╕р, прошивка й п╕дтвердження вал╕дн╕, але фактичний розм╕р
# в╕др╕зня╓ться в╕д того, який було заф╕ксовано п╕д час попереднього огляду.
# 64 Г╕Б проти 32 Г╕Б - навмисно б╕льше за дозволений в╕дсоток дрейфу.
expect_refusal 'розм╕р диска зм╕нився п╕сля огляду' 'disk.size-drift' \
  --disk /dev/sda --size "$good_size" --firmware uefi --ack /dev/sda \
  --expected-size 34359738368

expect_usage_refusal() {
  name=$1
  shift
  checks=$((checks + 1))
  if out=$($bin "$@" 2>&1); then
    fail "$name - команда не в╕дмовила"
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
    *) fail "$name - ╕нша причина: $out" ;;
  esac
}

expect_usage_refusal 'нечисловий оч╕куваний розм╕р' \
  --disk /dev/sda --size "$good_size" --firmware uefi --ack /dev/sda \
  --expected-size definitely-not-a-number

expect_usage_refusal 'нульовий оч╕куваний розм╕р' \
  --disk /dev/sda --size "$good_size" --firmware uefi --ack /dev/sda \
  --expected-size 0

echo
echo "Перев╕рок: $checks, невдач: $fails"
if [ "$fails" -gt 0 ]; then
  echo '╢ невдач╕' >&2
  exit 1
fi
echo 'ус╕ перев╕рки пройдено'
