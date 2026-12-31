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

# Target conditional symbols follow -T, not the Linux OS that hosts Kistochka.
cat > "$work/target-linux.pas" <<'PASCAL'
{$mode fpc}{$H-}
{$IFDEF UNIX}
program target_linux;
begin
  WriteLn('LINUX');
end.
{$ELSE}
program target_linux;
var Broken: LongInt = ;
begin
end.
{$ENDIF}
PASCAL

cat > "$work/target-uefi.pas" <<'PASCAL'
{$mode fpc}{$H-}
{$IFDEF UNIX}
program target_uefi;
var Broken: LongInt = ;
begin
end.
{$ELSE}
program target_uefi;
begin
end.
{$ENDIF}
PASCAL

"$kistochka" -Tlinux -o "$work/kistochka-linux" "$work/target-linux.pas"
check_output "$work/kistochka-linux" LINUX
"$kistochka" -Tuefi -o "$work/kistochka-uefi" "$work/target-uefi.pas"
pe_magic=$(od -An -tx1 -N2 "$work/kistochka-uefi" | tr -d ' \n')
if [ "$pe_magic" != "4d5a" ]; then
  printf 'FAIL: UEFI target did not produce PE32+ (MZ); magic=%s\n' "$pe_magic" >&2
  exit 1
fi
if "$kistochka" -Tlinux -o "$work/wrong-linux" "$work/target-uefi.pas" >/dev/null 2>&1; then
  echo 'FAIL: Linux target accepted the UEFI-only IFDEF branch'
  exit 1
fi
if "$kistochka" -Tuefi -o "$work/wrong-uefi" "$work/target-linux.pas" >/dev/null 2>&1; then
  echo 'FAIL: UEFI target accepted the UNIX-only IFDEF branch'
  exit 1
fi
echo 'KISTOCHKA-TARGET-CONDITIONAL-PASS'
