#!/bin/sh
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Перев╕ря╓, що завантажувач збер╕га╓ крапки в основ╕ ╕мен╕ файла модуля.
set -eu

# KOI8-U: grep я┐ п╩п╬п╨п╟п╩я√ UTF-8 п╡п╡п╟п╤п╟я■ п╨п╦я─п╦п╩п╦я├я▌ п╢п╡я√п╧п╨п╬п╡п╦п╪ я┌п╣п╨я│я┌п╬п╪
# я√ п╢я─я┐п╨я┐я■ б╚binary file matchesб╩ п╥п╟п╪я√я│я┌я▄ п╥п╠я√пЁя┐. C-п╩п╬п╨п╟п╩я▄ я├я▄п╬пЁп╬ п╫п╣ я─п╬п╠п╦я┌я▄.
export LC_ALL=C

kistochka=${1:?вкаж╕ть шлях до виконуваного файла К╕сточки}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM

for name in wsm wsm.memmap; do
  cat > "$work/$name.pas" <<'PASCAL'
program ModuleName;
var
  S: string;
begin
end.
PASCAL
  if "$kistochka" -o "$work/$name.elf" "$work/$name.pas" >"$work/$name.log" 2>&1; then
    echo "FAIL: генератор неспод╕вано прийняв неп╕дтриманий тип у $name.pas"
    exit 1
  fi
  grep -F "модуль $name" "$work/$name.log" >/dev/null || {
    cat "$work/$name.log"
    echo "FAIL: д╕агностика втратила повну назву $name.pas"
    exit 1
  }
  echo "PASS: назву $name.pas збережено як $name"
done

# Складене ╕м'я модуля - не в╕дмова: так звуться вс╕ модул╕ ядра ╕ власн╕
# модул╕ К╕сточки. Крапка мусить д╕йти до пошуку файла, а не обр╕затись.
cat > "$work/wsm.memmap.pas" <<'PASCAL'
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
cat > "$work/qualified.pas" <<'PASCAL'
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
  echo "FAIL: К╕сточка не з╕брала програму з╕ складеним ╕менем модуля"
  exit 1
fi
rc=0
"$work/qualified.elf" || rc=$?
[ "$rc" -eq 42 ] || {
  echo "FAIL: складене ╕м'я модуля дало код $rc зам╕сть 42"
  exit 1
}
echo "PASS: складене ╕м'я uses з╕брано й виконано (код 42)"
