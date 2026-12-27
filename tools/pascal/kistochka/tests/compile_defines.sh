#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Перевірити, що FPC і Кісточка однаково застосовують -dWSM_KERNEL.
set -eu
LC_ALL=C
export LC_ALL

kistochka=$1
fpc=$2
source=$3
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM

mkdir -p "$work/fpc-kernel-units" "$work/fpc-host-units"
"$fpc" -FU"$work/fpc-kernel-units" -FE"$work" -o"$work/fpc-kernel" \
  -dWSM_KERNEL "$source"
"$fpc" -FU"$work/fpc-host-units" -FE"$work" -o"$work/fpc-host" "$source"

"$kistochka" -dWSM_KERNEL -o "$work/kistochka-kernel" "$source"
"$kistochka" -o "$work/kistochka-host" "$source"

check_output() {
  executable=$1
  expected=$2
  actual=$("$executable")
  if [ "$actual" != "$expected" ]; then
    printf 'FAIL: %s: очікувався <%s>, отримано <%s>\n' \
      "$executable" "$expected" "$actual" >&2
    exit 1
  fi
  printf 'PASS: %s -> %s\n' "$executable" "$actual"
}

check_output "$work/fpc-kernel" KERNEL
check_output "$work/fpc-host" HOST
check_output "$work/kistochka-kernel" KERNEL
check_output "$work/kistochka-host" HOST
echo 'KISTOCHKA-DEFINE-DIFFERENTIAL-PASS'
