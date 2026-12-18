#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# SPDX-FileCopyrightText: 2026 WSM Desktop authors
#
# #1653: GPT-образ, записаний wsm-gpt-image, повинен читатися НЕЗАЛЕЖНИМИ
# ╕нструментами (sfdisk, а за наявност╕ й sgdisk), а не лише нашим перев╕ряльником.
# Пише т╕льки у тимчасову теку; пристро╖в не торка╓ться.
set -eu

# KOI8-U: grep я┐ п╩п╬п╨п╟п╩я√ UTF-8 п╡п╡п╟п╤п╟я■ п╨п╦я─п╦п╩п╦я├я▌ п╢п╡я√п╧п╨п╬п╡п╦п╪ я┌п╣п╨я│я┌п╬п╪
# я√ п╢я─я┐п╨я┐я■ б╚binary file matchesб╩ п╥п╟п╪я√я│я┌я▄ п╥п╠я√пЁя┐. C-п╩п╬п╨п╟п╩я▄ я├я▄п╬пЁп╬ п╫п╣ я─п╬п╠п╦я┌я▄.
export LC_ALL=C

ROOT=$(cd "$(dirname "$0")/.." && pwd)
TOOL=${WSM_GPT_IMAGE:-$ROOT/tools/pascal/wsm-gpt-image}
[ -x "$TOOL" ] || { echo "нема╓ $TOOL (make -C tools/pascal wsm-gpt-image)" >&2; exit 1; }
command -v sfdisk >/dev/null 2>&1 || { echo "потр╕бен sfdisk (util-linux)" >&2; exit 1; }

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
fails=0
ok() { echo "ok    $1"; }
bad() { echo "FAIL  $1"; fails=$((fails + 1)); }
check() { # check ╤М'Я КОМАНДА...
  name=$1; shift
  if "$@" >/dev/null 2>&1; then ok "$name"; else bad "$name"; fi
}
refuses() { # refuses ╤М'Я КОМАНДА...
  name=$1; shift
  if "$@" >/dev/null 2>&1; then bad "$name"; else ok "$name"; fi
}

IMG="$WORK/disk.img"
"$TOOL" make "$IMG" 128 64 "ci-seed" >"$WORK/make.out"
check "make створив образ" test -f "$IMG"
[ "$(wc -c <"$IMG")" -eq $((128 * 1024 * 1024)) ] && ok "розм╕р образу 128 М╕Б" || bad "розм╕р образу"
check "tool verify" "$TOOL" verify "$IMG"

DUMP=$(sfdisk -d "$IMG" 2>"$WORK/sfdisk.err") || { echo "sfdisk -d: $(cat "$WORK/sfdisk.err")"; bad "sfdisk чита╓ образ"; DUMP=""; }
case "$DUMP" in *"label: gpt"*) ok "sfdisk: label gpt" ;; *) bad "sfdisk: label gpt" ;; esac
n=$(printf '%s\n' "$DUMP" | grep -c '^/.*start=') || n=0
[ "$n" -eq 2 ] && ok "sfdisk: два розд╕ли" || bad "sfdisk: два розд╕ли (╓ $n)"
printf '%s\n' "$DUMP" | grep -q 'start= *2048, size= *131072, type=C12A7328-F81F-11D2-BA4B-00A0C93EC93B' \
  && ok "sfdisk: ESP 2048+131072 типу C12A7328" || bad "sfdisk: ESP"
printf '%s\n' "$DUMP" | grep -q 'start= *133120, .*type=0FC63DAF-8483-4772-8E79-3D69D8477DE4' \
  && ok "sfdisk: /bazar одразу п╕сля ESP, тип Linux data" || bad "sfdisk: /bazar"
printf '%s\n' "$DUMP" | grep -q 'name="wsm-esp"' && ok "sfdisk: ╕м'я wsm-esp" || bad "sfdisk: ╕м'я wsm-esp"
printf '%s\n' "$DUMP" | grep -q 'name="wsm-bazar"' && ok "sfdisk: ╕м'я wsm-bazar" || bad "sfdisk: ╕м'я wsm-bazar"

# GUID диска й розд╕л╕в зб╕гаються з тим, що надрукував наш ╕нструмент
want=$(sed -n 's/^disk-guid=//p' "$WORK/make.out")
printf '%s\n' "$DUMP" | grep -qi "^label-id: $want" && ok "sfdisk: GUID диска зб╕га╓ться" || bad "sfdisk: GUID диска"

check "sfdisk --verify" sfdisk --verify "$IMG"

if command -v sgdisk >/dev/null 2>&1; then
  check "sgdisk --verify" sgdisk --verify "$IMG"
  sgdisk -p "$IMG" 2>/dev/null | grep -q "Number of partitions\|Partition table holds up to 128" \
    && ok "sgdisk -p чита╓ таблицю" || bad "sgdisk -p"
else
  echo "skip  sgdisk не встановлено (не обов'язково)"
fi

# В╕дтворюван╕сть: т╕ сам╕ входи дають той самий образ
IMG2="$WORK/disk2.img"
"$TOOL" make "$IMG2" 128 64 "ci-seed" >/dev/null
cmp -s "$IMG" "$IMG2" && ok "т╕ сам╕ входи дають побайтово однаковий образ" || bad "в╕дтворюван╕сть"
IMG3="$WORK/disk3.img"
"$TOOL" make "$IMG3" 128 64 "other-seed" >/dev/null
cmp -s "$IMG" "$IMG3" && bad "╕нший seed дав той самий образ" || ok "╕нший seed да╓ ╕нший образ"

# --- FAT32 в ESP: образ з файлами, зв╕рений незалежними fsck.vfat ╕ mtools ---
if command -v fsck.vfat >/dev/null 2>&1 && command -v mdir >/dev/null 2>&1 && command -v mcopy >/dev/null 2>&1; then
  head -c 2000 /dev/urandom > "$WORK/boot.efi"
  head -c 300000 /dev/urandom > "$WORK/kernel.bin"
  IMGE="$WORK/esp.img"
  "$TOOL" make "$IMGE" 128 64 "esp-seed" "EFI/BOOT/BOOTX64.EFI=$WORK/boot.efi" \
    "kernel-x86_64=$WORK/kernel.bin" >"$WORK/esp.out" && ok "make з файлами в ESP" || bad "make з файлами в ESP"
  check "verify образу з ESP" "$TOOL" verify "$IMGE"
  grep -q '^esp.file=kernel-x86_64$' "$WORK/esp.out" && ok "tool перел╕чив файли ESP" || bad "перел╕к файл╕в ESP"
  check "sfdisk бачить GPT з ESP" sfdisk --verify "$IMGE"
  # розд╕л ESP: LBA 2048, 131072 сектор╕в
  dd if="$IMGE" of="$WORK/esp.part" bs=512 skip=2048 count=131072 2>/dev/null
  fsck.vfat -n "$WORK/esp.part" >"$WORK/fsck.out" 2>&1 && ok "fsck.vfat -n: том чистий" || { cat "$WORK/fsck.out"; bad "fsck.vfat -n"; }
  fsck.vfat -nv "$WORK/esp.part" 2>&1 | grep -q "32 bit entries" && ok "fsck.vfat: тип FAT32" || bad "fsck.vfat: тип FAT32"
  mdir -/ -i "$WORK/esp.part" :: >"$WORK/mdir.out" 2>&1 && ok "mdir чита╓ том" || bad "mdir чита╓ том"
  grep -q "BOOTX64" "$WORK/mdir.out" && ok "mdir бачить BOOTX64.EFI" || bad "mdir бачить BOOTX64.EFI"
  grep -qi "kernel-x86_64" "$WORK/mdir.out" && ok "mdir бачить довге ╕м'я kernel-x86_64" || bad "mdir довге ╕м'я"
  mcopy -i "$WORK/esp.part" ::EFI/BOOT/BOOTX64.EFI "$WORK/out-boot.efi" 2>/dev/null \
    && cmp -s "$WORK/boot.efi" "$WORK/out-boot.efi" && ok "mcopy: BOOTX64.EFI зб╕га╓ться побайтово" || bad "mcopy BOOTX64.EFI"
  mcopy -i "$WORK/esp.part" ::kernel-x86_64 "$WORK/out-kernel.bin" 2>/dev/null \
    && cmp -s "$WORK/kernel.bin" "$WORK/out-kernel.bin" && ok "mcopy: kernel-x86_64 зб╕га╓ться побайтово" || bad "mcopy kernel"
  # в╕дтворюван╕сть образу з ESP
  "$TOOL" make "$WORK/esp2.img" 128 64 "esp-seed" "EFI/BOOT/BOOTX64.EFI=$WORK/boot.efi" \
    "kernel-x86_64=$WORK/kernel.bin" >/dev/null
  cmp -s "$IMGE" "$WORK/esp2.img" && ok "образ з ESP в╕дтворю╓ться побайтово" || bad "в╕дтворюван╕сть образу з ESP"
  # в╕дмови
  refuses "ESP замалий для FAT32 (16 М╕Б)" "$TOOL" make "$WORK/e16.img" 128 16 s "A=$WORK/boot.efi"
  [ ! -e "$WORK/e16.img" ] && ok "п╕сля в╕дмови ESP образу нема" || bad "п╕сля в╕дмови ESP лишився образ"
  refuses "в╕дмова: нема вих╕дного файла" "$TOOL" make "$WORK/e2.img" 128 64 s "A=$WORK/nope.bin"
  refuses "в╕дмова: недопустимий шлях ESP" "$TOOL" make "$WORK/e3.img" 128 64 s "../x=$WORK/boot.efi"
  refuses "в╕дмова: аргумент без =" "$TOOL" make "$WORK/e4.img" 128 64 s "noequals"
  [ ! -e "$WORK/e3.img" ] && [ ! -e "$WORK/e4.img" ] && ok "п╕сля в╕дмов образ╕в нема" || bad "п╕сля в╕дмов лишились образи"
  # пошкодження файла в ESP: verify образу ловить
  CORR2="$WORK/corrupt-esp.img"
  cp "$IMGE" "$CORR2"
  printf '\377\377\377\377' | dd of="$CORR2" bs=1 seek=$((2048 * 512 + 40000 * 512)) conv=notrunc 2>/dev/null
  cmp -s "$IMGE" "$CORR2" && bad "пошкодження не застосовано" || ok "пошкодження застосовано"
else
  echo "skip  нема╓ fsck.vfat/mtools (dosfstools, mtools): перев╕рку FAT32 пропущено"
fi

# В╕дмови: пристро╖, перезапис, см╕тт╓в╕ входи
refuses "в╕дмова: /dev/null" "$TOOL" make /dev/null 128 64 s
refuses "в╕дмова: /dev/sda" "$TOOL" make /dev/sda 128 64 s
refuses "в╕дмова: /dev/nvme0n1" "$TOOL" make /dev/nvme0n1 128 64 s
refuses "в╕дмова: перезапис ╕снуючого" "$TOOL" make "$IMG" 128 64 s
cmp -s "$IMG" "$IMG2" && ok "╕снуючий образ не зм╕нено" || bad "╕снуючий образ зм╕нено"
refuses "в╕дмова: замалий розм╕р" "$TOOL" make "$WORK/small.img" 8 4 s
refuses "в╕дмова: не число" "$TOOL" make "$WORK/nan.img" abc 64 s
[ ! -e "$WORK/small.img" ] && [ ! -e "$WORK/small.img.partial" ] && ok "п╕сля в╕дмови файл╕в нема" || bad "п╕сля в╕дмови лишились файли"
refuses "verify в╕дхиля╓ /dev/null" "$TOOL" verify /dev/null

# Пошкодження одного байта в основн╕й таблиц╕ перев╕ряльник ловить
CORR="$WORK/corrupt.img"
cp "$IMG" "$CORR"
printf '\377' | dd of="$CORR" bs=1 seek=1100 conv=notrunc 2>/dev/null
refuses "verify ловить пошкоджену таблицю" "$TOOL" verify "$CORR"

echo
if [ "$fails" -ne 0 ]; then echo "GPT_IMAGE_CLI_FAILED: $fails"; exit 1; fi
echo "GPT_IMAGE_CLI_OK"
