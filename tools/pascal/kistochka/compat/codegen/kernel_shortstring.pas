{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самозбірка, стіна "ShortString": драйвер kistochka.lpr тримає шляхи й
  тексти в ShortString (OutputName, ModulePaths, LowerText), і через це
  Кісточка не збирала власний драйвер: тип був невідомий кодогенераторові.
  Розкладка та сама, що в FPC: 256 байтів, [0] - довжина, [1..255] - байти.
  Тут перевіряються присвоєння літерала, Length, індексація, передача
  параметром і повернення функцією через прихований вказівник. Код виходу
  мусить збігтися з FPC: 20. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_shortstring;

type
  TName = ShortString;

var
  S: TName;
  Empty: TName;

{ Нижній регістр для A..Z - та сама форма, що в LowerText драйвера. }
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
