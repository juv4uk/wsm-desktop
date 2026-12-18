#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Verify that module filename identity is retained in rejection diagnostics.
set -eu

kistochka=${1:?Kistochka binary path is required}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM

for name in wsm wsm.memmap; do
  cat >"$work/$name.pas" <<'PASCAL'
program ModuleName;
var
  S: string;
begin
end.
PASCAL
  if "$kistochka" -o "$work/$name.elf" "$work/$name.pas" >"$work/$name.log" 2>&1; then
    echo "FAIL: unsupported string type was accepted in $name.pas"
    exit 1
  fi
  grep -Fq "KISTOCHKA_MODULE_ERROR name=$name" "$work/$name.log" || {
    cat "$work/$name.log"
    echo "FAIL: diagnostic did not retain complete module name $name.pas"
    exit 1
  }
  echo "PASS: module name $name.pas was retained"
done

cat >"$work/wsm.memmap.pas" <<'PASCAL'
{$mode objfpc}{$H-}
unit wsm.memmap;

interface

function MemmapValue: LongInt;

implementation

function MemmapValue: LongInt;
begin
  MemmapValue := 42;
end;

end.
PASCAL
cat >"$work/qualified.pas" <<'PASCAL'
program Qualified;
uses wsm.memmap;
begin
  if MemmapValue <> 42 then
    Halt(1);
  Halt(42);
end.
PASCAL
if ! "$kistochka" -Fu"$work" -o "$work/qualified.elf" "$work/qualified.pas" >"$work/qualified.log" 2>&1; then
  cat "$work/qualified.log"
  echo "FAIL: qualified module program did not compile"
  exit 1
fi
rc=0
"$work/qualified.elf" || rc=$?
[ "$rc" -eq 42 ] || {
  echo "FAIL: qualified module program exited $rc instead of 42"
  exit 1
}
echo "PASS: qualified uses module compiled and executed (exit 42)"
