{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самозб╕рка, ст╕на "ShortString": драйвер kistochka.lpr трима╓ шляхи й
  тексти в ShortString (OutputName, ModulePaths, LowerText), ╕ через це
  К╕сточка не збирала власний драйвер: тип був нев╕домий кодогенераторов╕.
  Розкладка та сама, що в FPC: 256 байт╕в, [0] - довжина, [1..255] - байти.
  Тут перев╕ряються присво╓ння л╕терала, Length, ╕ндексац╕я, передача
  параметром ╕ повернення функц╕╓ю через прихований вказ╕вник. Код виходу
  мусить зб╕гтися з FPC: 20. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_shortstring;

type
  TName = ShortString;

var
  S: TName;
  Empty: TName;

{ Нижн╕й рег╕стр для A..Z - та сама форма, що в LowerText драйвера. }
function Lower(const Value: ShortString): ShortString;
var
  K: LongInt;
begin
  Lower := Value;
  for K := 1 to Length(Value) do
    if (Value[K] >= 'A') and (Value[K] <= 'Z') then
      Lower[K] := Chr(Ord(Value[K]) + 32);
end;

begin
  Empty := '';
  if Length(Empty) <> 0 then
    Halt(200);
  S := 'AB';
  if Length(S) <> 2 then
    Halt(201);
  S := Lower(S);
  Halt(Length(S) * 10 + Ord(S[1]) - 97);
end.
