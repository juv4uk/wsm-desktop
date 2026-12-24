#!/bin/sh
# UTF-8, а не C: джерела вже UTF-8 (docs/encoding/KOI8U-MIGRATION-MAP.md),
# тож C-локаль більше не захищає grep, а навпаки ламає вивід програм:
# cwstring під LC_ALL=C транслітерує кирилицю в латинку, і grep не знаходить
# українського тексту в діагностиці.
LC_ALL=C.UTF-8; export LC_ALL
# SPDX-License-Identifier: LicenseRef-VOLNOSTI
# Перевіряє, що завантажувач зберігає крапки в основі імені файла модуля.
set -eu

kistochka=${1:?вкажіть шлях до виконуваного файла Кісточки}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT HUP INT TERM

# Непідтриманий тип тут - Single: дійсні числа лишаються поза підмножиною в
# будь-якому режимі, і відмова приходить від генератора коду (AnsiString
# більше не відмова - див. kernel_ansistring_literal). Саме відмова
# генератора несе назву модуля в діагностиці, тож ім'я перевіряється як
# раніше.
for name in wsm wsm.memmap; do
  cat > "$work/$name.pas" <<'PASCAL'
program ModuleName;
var
  S: Single;
begin
end.
PASCAL
  if "$kistochka" -o "$work/$name.elf" "$work/$name.pas" >"$work/$name.log" 2>&1; then
    echo "FAIL: генератор несподівано прийняв непідтриманий тип у $name.pas"
    exit 1
  fi
  grep -F "модуль $name" "$work/$name.log" >/dev/null || {
    cat "$work/$name.log"
    echo "FAIL: діагностика втратила повну назву $name.pas"
    exit 1
  }
  echo "PASS: назву $name.pas збережено як $name"
done

# Складене ім'я модуля - не відмова: так звуться всі модулі ядра і власні
# модулі Кісточки. Крапка мусить дійти до пошуку файла, а не обрізатись.
cat > "$work/wsm.memmap.pas" <<'PASCAL'
{$mode fpc}{$H-}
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
  echo "FAIL: Кісточка не зібрала програму зі складеним іменем модуля"
  exit 1
fi
rc=0
"$work/qualified.elf" || rc=$?
[ "$rc" -eq 42 ] || {
  echo "FAIL: складене ім'я модуля дало код $rc замість 42"
  exit 1
}
echo "PASS: складене ім'я uses зібрано й виконано (код 42)"
