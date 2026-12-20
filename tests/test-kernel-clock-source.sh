#!/usr/bin/env bash
# Байти, а не локаль: джерела й документи - KOI8-U, і grep у UTF-8
# локалі вважав би їх двійковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# У ядрі мусить бути ОДНЕ джерело часу.
#
# Було два: wsm.desktop.ClockNowString читав CMOS напряму, а vy_clock
# ішов через OsClockNow -> хук. Вони могли розійтися - і тоді маркер у
# серіалі показував одне, а на екрані було інше.
#
# Тепер RTC читає лише KernelClock у wsm.entry, а стіл бере час через
# шар. Тест не дає повернути другий шлях.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd -P)
fail=0

# 1. Пряме читання RTC дозволене лише в одному місці.
while IFS=: read -r file line _rest; do
  [[ -n "${file:-}" ]] || continue
  file=${file#./}
  case "$file" in
    kernel/src/wsm.rtc.pas) continue ;;      # сам драйвер
    kernel/src/wsm.entry.pas) continue ;;    # єдиний споживач
  esac
  # Згадка в коментарі - не читання.
  if sed -n "${line}p" "$ROOT/$file" | grep -qE '^\s*\{'; then continue; fi
  echo "FAIL $file:$line - пряме читання RTC поза wsm.entry"
  fail=1
done < <(cd "$ROOT" && grep -rn 'WsmRtcRead' kernel/src/ --include=*.pas)

# 2. Стіл мусить брати час через шар, а не своїм шляхом.
if ! grep -q 'ClockNowText' "$ROOT/kernel/src/wsm.desktop.pas"; then
  echo "FAIL wsm.desktop не кличе ClockNowText - час іде повз шар"
  fail=1
fi

# 3. Маркер у серіалі описує той самий шлях, що й малювання.
if ! grep -q 'WSM-K1 CLOCK source=rtc' "$ROOT/kernel/src/wsm.entry.pas"; then
  echo "FAIL немає маркера WSM-K1 CLOCK у KMain"
  fail=1
fi
if ! grep -q 'WSM-K1 CLOCK source=rtc' "$ROOT/kernel/run-qemu.sh"; then
  echo "FAIL приймальня не вимагає маркера годинника"
  fail=1
fi

if [[ "$fail" -eq 0 ]]; then
  echo "PASS: у ядрі одне джерело часу - шар, і воно ж перевіряється в QEMU"
fi
exit "$fail"
