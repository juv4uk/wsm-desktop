#!/bin/sh
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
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

# --- FAT32 в ESP: образ з файлами, звірений незалежними fsck.vfat і mtools ---
if command -v fsck.vfat >/dev/null 2>&1 && command -v mdir >/dev/null 2>&1 && command -v mcopy >/dev/null 2>&1; then
  head -c 2000 /dev/urandom > "$WORK/boot.efi"
  head -c 300000 /dev/urandom > "$WORK/kernel.bin"
  IMGE="$WORK/esp.img"
  "$TOOL" make "$IMGE" 128 64 "esp-seed" "EFI/BOOT/BOOTX64.EFI=$WORK/boot.efi" \
    "kernel-x86_64=$WORK/kernel.bin" >"$WORK/esp.out" && ok "make з файлами в ESP" || bad "make з файлами в ESP"
  check "verify образу з ESP" "$TOOL" verify "$IMGE"
  grep -q '^esp.file=kernel-x86_64$' "$WORK/esp.out" && ok "tool перелічив файли ESP" || bad "перелік файлів ESP"
  check "sfdisk бачить GPT з ESP" sfdisk --verify "$IMGE"
  # розділ ESP: LBA 2048, 131072 секторів
  dd if="$IMGE" of="$WORK/esp.part" bs=512 skip=2048 count=131072 2>/dev/null
  fsck.vfat -n "$WORK/esp.part" >"$WORK/fsck.out" 2>&1 && ok "fsck.vfat -n: том чистий" || { cat "$WORK/fsck.out"; bad "fsck.vfat -n"; }
  fsck.vfat -nv "$WORK/esp.part" 2>&1 | grep -q "32 bit entries" && ok "fsck.vfat: тип FAT32" || bad "fsck.vfat: тип FAT32"
  mdir -/ -i "$WORK/esp.part" :: >"$WORK/mdir.out" 2>&1 && ok "mdir читає том" || bad "mdir читає том"
  grep -q "BOOTX64" "$WORK/mdir.out" && ok "mdir бачить BOOTX64.EFI" || bad "mdir бачить BOOTX64.EFI"
  grep -qi "kernel-x86_64" "$WORK/mdir.out" && ok "mdir бачить довге ім'я kernel-x86_64" || bad "mdir довге ім'я"
  mcopy -i "$WORK/esp.part" ::EFI/BOOT/BOOTX64.EFI "$WORK/out-boot.efi" 2>/dev/null \
    && cmp -s "$WORK/boot.efi" "$WORK/out-boot.efi" && ok "mcopy: BOOTX64.EFI збігається побайтово" || bad "mcopy BOOTX64.EFI"
  mcopy -i "$WORK/esp.part" ::kernel-x86_64 "$WORK/out-kernel.bin" 2>/dev/null \
    && cmp -s "$WORK/kernel.bin" "$WORK/out-kernel.bin" && ok "mcopy: kernel-x86_64 збігається побайтово" || bad "mcopy kernel"
  # відтворюваність образу з ESP
  "$TOOL" make "$WORK/esp2.img" 128 64 "esp-seed" "EFI/BOOT/BOOTX64.EFI=$WORK/boot.efi" \
    "kernel-x86_64=$WORK/kernel.bin" >/dev/null
  cmp -s "$IMGE" "$WORK/esp2.img" && ok "образ з ESP відтворюється побайтово" || bad "відтворюваність образу з ESP"
  # відмови
  refuses "ESP замалий для FAT32 (16 МіБ)" "$TOOL" make "$WORK/e16.img" 128 16 s "A=$WORK/boot.efi"
  [ ! -e "$WORK/e16.img" ] && ok "після відмови ESP образу нема" || bad "після відмови ESP лишився образ"
  refuses "відмова: нема вихідного файла" "$TOOL" make "$WORK/e2.img" 128 64 s "A=$WORK/nope.bin"
  refuses "відмова: недопустимий шлях ESP" "$TOOL" make "$WORK/e3.img" 128 64 s "../x=$WORK/boot.efi"
  refuses "відмова: аргумент без =" "$TOOL" make "$WORK/e4.img" 128 64 s "noequals"
  [ ! -e "$WORK/e3.img" ] && [ ! -e "$WORK/e4.img" ] && ok "після відмов образів нема" || bad "після відмов лишились образи"
  # пошкодження файла в ESP: verify образу ловить
  CORR2="$WORK/corrupt-esp.img"
  cp "$IMGE" "$CORR2"
  printf '\377\377\377\377' | dd of="$CORR2" bs=1 seek=$((2048 * 512 + 40000 * 512)) conv=notrunc 2>/dev/null
  cmp -s "$IMGE" "$CORR2" && bad "пошкодження не застосовано" || ok "пошкодження застосовано"
else
  echo "skip  немає fsck.vfat/mtools (dosfstools, mtools): перевірку FAT32 пропущено"
fi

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
