{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_record_result;

{ Запис як результат функц╕╖. У System V ABI запис понад 16 байт╕в
  поверта╓ться через прихований вказ╕вник; тут його передано як ще
  один аргумент у рамц╕. Саме так лексер К╕сточки робить MakeToken. }

{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}{$H-}{$J-}

type
  TToken = record
    Kind: LongInt;
    Offset: LongInt;
    Length: LongInt;
    Number: QWord;
  end;

function MakeToken(Kind, Offset, Length: LongInt; Number: QWord): TToken;
begin
  MakeToken.Kind := Kind;
  MakeToken.Offset := Offset;
  MakeToken.Length := Length;
  MakeToken.Number := Number;
end;

{ Результат-запис можна передати дал╕ в ╕ншу функц╕ю. }
function Doubled(Kind: LongInt): TToken;
begin
  Doubled := MakeToken(Kind, Kind * 2, Kind * 3, Kind * 4);
end;

var
  T: TToken;
  Code: LongInt;
begin
  T := MakeToken(1, 10, 20, 30);
  Code := 0;
  if T.Kind = 1 then
    Code := Code + 1;
  if T.Offset = 10 then
    Code := Code + 2;
  if T.Length = 20 then
    Code := Code + 4;
  if T.Number = 30 then
    Code := Code + 8;

  T := Doubled(5);
  if T.Kind = 5 then
    Code := Code + 16;
  if T.Offset = 10 then
    Code := Code + 32;
  if T.Length = 15 then
    Code := Code + 64;
  if T.Number = 20 then
    Code := Code + 128;

  Halt(Code);
end.
