{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Власне ╕м'я функц╕╖ в т╕л╕ - те саме, що Result, ╕ читати його можна.

  Це буквальний код kistochka_codegen.pas:721 -
  `NewDesc := DescCount; Inc(DescCount); Descs[NewDesc] := Descs[0];`.
  FPC прийма╓ читання ╕мен╕ функц╕╖ як виразу. К╕сточка ран╕ше
  в╕дмовляла ceTypeMismatch на ╕ндекс╕: FindSymbol знав лише `Result`,
  а ╕м'я функц╕╖ розп╕знавалось т╕льки л╕воруч в╕д `:=`.
}
{$mode objfpc}{$H-}{$J-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_function_name_result;

var
  Descs: array[0..7] of LongInt;
  Sum: LongInt;

{ ╤м'я як ╕ндекс масиву - випадок ╕з кодогенератора. }
function NewDesc(Value: LongInt): LongInt;
begin
  NewDesc := Value;
  Descs[NewDesc] := Descs[0];
end;

{ ╤м'я як операнд арифметики. }
function Twice(Value: LongInt): LongInt;
begin
  Twice := Value;
  Twice := Twice + Twice;
end;

{ ╤м'я в пор╕внянн╕. }
function Bump(Value: LongInt): LongInt;
begin
  Bump := Value;
  if Bump > 3 then
    Bump := Bump + 1;
end;

begin
  Sum := 0;
  Descs[0] := 7;

  { Descs[3] := Descs[0] через власне ╕м'я як ╕ндекс. }
  if NewDesc(3) = 3 then
    Sum := Sum + 1;
  if Descs[3] = 7 then
    Sum := Sum + 2;

  { Twice := Twice + Twice над результатом 5 да╓ 10. }
  if Twice(5) = 10 then
    Sum := Sum + 4;

  { Bump чита╓ сво╓ ╕м'я в умов╕: 4 > 3, отже 5; а 2 > 3 хибне, отже 2. }
  if Bump(4) = 5 then
    Sum := Sum + 8;
  if Bump(2) = 2 then
    Sum := Sum + 16;

  if Sum <> 31 then
    Halt(1);
  Halt(0);
end.
