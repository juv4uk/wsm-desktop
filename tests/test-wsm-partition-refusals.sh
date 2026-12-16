#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 VOLNOSTI authors
#
# Відмови wsm-partition. Кожне правило ValidateTarget запускається окремо
# як підпроцес, бо Refuse() завершує виконання кодом 10.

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

expect_refusal() {
  name=$1
  code=$2
  shift 2
  checks=$((checks + 1))
  if out=$("$bin" "$@" 2>&1); then
    fail "$name — команда не відмовила"
    return
  else
    status=$?
  fi
  if [ "$status" -ne 10 ]; then
    fail "$name — код $status, а не 10"
    return
  fi
  case $out in
    *"refused:$code:"*) echo "  PASS  $name" ;;
    *) fail "$name — інша причина: $out" ;;
  esac
}

[ -x "$bin" ] || make -C tools/pascal wsm-partition >/dev/null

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

# Усі інші поля валідні. Відрізняється лише очікуваний розмір із
# попереднього огляду: 64 ГіБ проти 32 ГіБ, що перевищує tolerance.
expect_refusal 'розмір диска змінився після огляду' 'disk.size-drift' \
  --disk /dev/sda --size "$good_size" --firmware uefi --ack /dev/sda \
  --expected-size 34359738368

echo
echo "Перевірок: $checks, невдач: $fails"
if [ "$fails" -gt 0 ]; then
  echo 'Є невдачі' >&2
  exit 1
fi
echo 'усі перевірки пройдено'
