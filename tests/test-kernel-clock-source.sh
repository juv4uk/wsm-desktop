#!/usr/bin/env bash
# Байти, а не локаль: джерела й документи - KOI8-U, ╕ grep у UTF-8
# локал╕ вважав би ╖х дв╕йковими (docs/encoding/KOI8U-MIGRATION-MAP.md).
LC_ALL=C; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
#
# У ядр╕ мусить бути ОДНЕ джерело часу.
#
# Було два: wsm.desktop.ClockNowString читав CMOS напряму, а vy_clock
# ╕шов через OsClockNow -> хук. Вони могли роз╕йтися - ╕ тод╕ маркер у
# сер╕ал╕ показував одне, а на екран╕ було ╕нше.
#
# Тепер RTC чита╓ лише KernelClock у wsm.entry, а ст╕л бере час через
# шар. Тест не да╓ повернути другий шлях.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd -P)
fail=0

# 1. Пряме читання RTC дозволене лише в одному м╕сц╕.
while IFS=: read -r file line _rest; do
  [[ -n "${file:-}" ]] || continue
  file=${file#./}
  case "$file" in
    kernel/src/wsm.rtc.pas) continue ;;      # сам драйвер
    kernel/src/wsm.entry.pas) continue ;;    # ╓диний споживач
  esac
  # Згадка в коментар╕ - не читання.
  if sed -n "${line}p" "$ROOT/$file" | grep -qE '^\s*\{'; then continue; fi
  echo "FAIL $file:$line - пряме читання RTC поза wsm.entry"
  fail=1
done < <(cd "$ROOT" && grep -rn 'WsmRtcRead' kernel/src/ --include=*.pas)

# 2. Ст╕л мусить брати час через шар, а не сво╖м шляхом.
if ! grep -q 'ClockNowText' "$ROOT/kernel/src/wsm.desktop.pas"; then
  echo "FAIL wsm.desktop не кличе ClockNowText - час ╕де повз шар"
  fail=1
fi

# 3. Маркер у сер╕ал╕ опису╓ той самий шлях, що й малювання.
if ! grep -q 'WSM-K1 CLOCK source=rtc' "$ROOT/kernel/src/wsm.entry.pas"; then
  echo "FAIL нема╓ маркера WSM-K1 CLOCK у KMain"
  fail=1
fi
if ! grep -q 'WSM-K1 CLOCK source=rtc' "$ROOT/kernel/run-qemu.sh"; then
  echo "FAIL приймальня не вимага╓ маркера годинника"
  fail=1
fi

if [[ "$fail" -eq 0 ]]; then
  echo "PASS: у ядр╕ одне джерело часу - шар, ╕ воно ж перев╕ря╓ться в QEMU"
fi
exit "$fail"
