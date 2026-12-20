{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Власне ім'я функції в тілі - те саме, що Result, і читати його можна.

  Це буквальний код kistochka_codegen.pas:721 -
  `NewDesc := DescCount; Inc(DescCount); Descs[NewDesc] := Descs[0];`.
  FPC приймає читання імені функції як виразу. Кісточка раніше
  відмовляла ceTypeMismatch на індексі: FindSymbol знав лише `Result`,
  а ім'я функції розпізнавалось тільки ліворуч від `:=`.
}
{$mode objfpc}{$H-}{$J-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_function_name_result;

var
  Descs: array[0..7] of LongInt;
  Sum: LongInt;

{ Ім'я як індекс масиву - випадок із кодогенератора. }
function NewDesc(Value: LongInt): LongInt;
begin
  NewDesc := Value;
  Descs[NewDesc] := Descs[0];
end;

{ Ім'я як операнд арифметики. }
function Twice(Value: LongInt): LongInt;
begin
  Twice := Value;
  Twice := Twice + Twice;
end;

{ Ім'я в порівнянні. }
function Bump(Value: LongInt): LongInt;
begin
  Bump := Value;
  if Bump > 3 then
    Bump := Bump + 1;
end;

begin
  Sum := 0;
  Descs[0] := 7;

  { Descs[3] := Descs[0] через власне ім'я як індекс. }
  if NewDesc(3) = 3 then
    Sum := Sum + 1;
  if Descs[3] = 7 then
    Sum := Sum + 2;

  { Twice := Twice + Twice над результатом 5 дає 10. }
  if Twice(5) = 10 then
    Sum := Sum + 4;

  { Bump читає своє ім'я в умові: 4 > 3, отже 5; а 2 > 3 хибне, отже 2. }
  if Bump(4) = 5 then
    Sum := Sum + 8;
  if Bump(2) = 2 then
    Sum := Sum + 16;

  if Sum <> 31 then
    Halt(1);
  Halt(0);
end.
