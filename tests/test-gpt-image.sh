#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 WSM Desktop authors
#
# #1653: GPT-образ, записаний wsm-gpt-image, повинен читатися НЕЗАЛЕЖНИМИ
# інструментами (sfdisk, а за наявності й sgdisk), а не лише нашим перевіряльником.
# Пише тільки у тимчасову теку; пристроїв не торкається.
set -eu

ROOT=$(cd "$(dirname "$0")/.." && pwd)
TOOL=${WSM_GPT_IMAGE:-$ROOT/tools/pascal/wsm-gpt-image}
[ -x "$TOOL" ] || { echo "немає $TOOL (make -C tools/pascal wsm-gpt-image)" >&2; exit 1; }
command -v sfdisk >/dev/null 2>&1 || { echo "потрібен sfdisk (util-linux)" >&2; exit 1; }

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
fails=0
ok() { echo "ok    $1"; }
bad() { echo "FAIL  $1"; fails=$((fails + 1)); }
check() { # check ІМ'Я КОМАНДА...
  name=$1; shift
  if "$@" >/dev/null 2>&1; then ok "$name"; else bad "$name"; fi
}
refuses() { # refuses ІМ'Я КОМАНДА...
  name=$1; shift
  if "$@" >/dev/null 2>&1; then bad "$name"; else ok "$name"; fi
}

IMG="$WORK/disk.img"
"$TOOL" make "$IMG" 128 64 "ci-seed" >"$WORK/make.out"
check "make створив образ" test -f "$IMG"
[ "$(wc -c <"$IMG")" -eq $((128 * 1024 * 1024)) ] && ok "розмір образу 128 МіБ" || bad "розмір образу"
check "tool verify" "$TOOL" verify "$IMG"

DUMP=$(sfdisk -d "$IMG" 2>"$WORK/sfdisk.err") || { echo "sfdisk -d: $(cat "$WORK/sfdisk.err")"; bad "sfdisk читає образ"; DUMP=""; }
case "$DUMP" in *"label: gpt"*) ok "sfdisk: label gpt" ;; *) bad "sfdisk: label gpt" ;; esac
n=$(printf '%s\n' "$DUMP" | grep -c '^/.*start=') || n=0
[ "$n" -eq 2 ] && ok "sfdisk: два розділи" || bad "sfdisk: два розділи (є $n)"
printf '%s\n' "$DUMP" | grep -q 'start= *2048, size= *131072, type=C12A7328-F81F-11D2-BA4B-00A0C93EC93B' \
  && ok "sfdisk: ESP 2048+131072 типу C12A7328" || bad "sfdisk: ESP"
printf '%s\n' "$DUMP" | grep -q 'start= *133120, .*type=0FC63DAF-8483-4772-8E79-3D69D8477DE4' \
  && ok "sfdisk: /bazar одразу після ESP, тип Linux data" || bad "sfdisk: /bazar"
printf '%s\n' "$DUMP" | grep -q 'name="wsm-esp"' && ok "sfdisk: ім'я wsm-esp" || bad "sfdisk: ім'я wsm-esp"
printf '%s\n' "$DUMP" | grep -q 'name="wsm-bazar"' && ok "sfdisk: ім'я wsm-bazar" || bad "sfdisk: ім'я wsm-bazar"

# GUID диска й розділів збігаються з тим, що надрукував наш інструмент
want=$(sed -n 's/^disk-guid=//p' "$WORK/make.out")
printf '%s\n' "$DUMP" | grep -qi "^label-id: $want" && ok "sfdisk: GUID диска збігається" || bad "sfdisk: GUID диска"

check "sfdisk --verify" sfdisk --verify "$IMG"

if command -v sgdisk >/dev/null 2>&1; then
  check "sgdisk --verify" sgdisk --verify "$IMG"
  sgdisk -p "$IMG" 2>/dev/null | grep -q "Number of partitions\|Partition table holds up to 128" \
    && ok "sgdisk -p читає таблицю" || bad "sgdisk -p"
else
  echo "skip  sgdisk не встановлено (не обов'язково)"
fi

# Відтворюваність: ті самі входи дають той самий образ
IMG2="$WORK/disk2.img"
"$TOOL" make "$IMG2" 128 64 "ci-seed" >/dev/null
cmp -s "$IMG" "$IMG2" && ok "ті самі входи дають побайтово однаковий образ" || bad "відтворюваність"
IMG3="$WORK/disk3.img"
"$TOOL" make "$IMG3" 128 64 "other-seed" >/dev/null
cmp -s "$IMG" "$IMG3" && bad "інший seed дав той самий образ" || ok "інший seed дає інший образ"

# Відмови: пристрої, перезапис, сміттєві входи
refuses "відмова: /dev/null" "$TOOL" make /dev/null 128 64 s
refuses "відмова: /dev/sda" "$TOOL" make /dev/sda 128 64 s
refuses "відмова: /dev/nvme0n1" "$TOOL" make /dev/nvme0n1 128 64 s
refuses "відмова: перезапис існуючого" "$TOOL" make "$IMG" 128 64 s
cmp -s "$IMG" "$IMG2" && ok "існуючий образ не змінено" || bad "існуючий образ змінено"
refuses "відмова: замалий розмір" "$TOOL" make "$WORK/small.img" 8 4 s
refuses "відмова: не число" "$TOOL" make "$WORK/nan.img" abc 64 s
[ ! -e "$WORK/small.img" ] && [ ! -e "$WORK/small.img.partial" ] && ok "після відмови файлів нема" || bad "після відмови лишились файли"
refuses "verify відхиляє /dev/null" "$TOOL" verify /dev/null

# Пошкодження одного байта в основній таблиці перевіряльник ловить
CORR="$WORK/corrupt.img"
cp "$IMG" "$CORR"
printf '\377' | dd of="$CORR" bs=1 seek=1100 conv=notrunc 2>/dev/null
refuses "verify ловить пошкоджену таблицю" "$TOOL" verify "$CORR"

echo
if [ "$fails" -ne 0 ]; then echo "GPT_IMAGE_CLI_FAILED: $fails"; exit 1; fi
echo "GPT_IMAGE_CLI_OK"
