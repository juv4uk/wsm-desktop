{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program koi8u_codepage_directive_selftest;

{$mode objfpc}{$H+}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  cwstring;

const
  RawExpected: array[1..6] of Byte = ($F0, $D2, $C9, $D7, $A6, $D4);
  Utf8Expected: array[1..12] of Byte = (
    $D0, $9F, $D1, $80, $D0, $B8, $D0, $B2, $D1, $96, $D1, $82);

var
  RawText: RawByteString;
  Utf8Text: UTF8String;
  I: LongInt;

begin
  RawText := 'Прив╕т';
  Utf8Text := 'Прив╕т';

  if StringCodePage(RawText) <> 21866 then
    Halt(1);
  if Length(RawText) <> Length(RawExpected) then
    Halt(2);
  for I := 1 to Length(RawExpected) do
    if Ord(RawText[I]) <> RawExpected[I] then
      Halt(3);

  if StringCodePage(Utf8Text) <> 65001 then
    Halt(4);
  if Length(Utf8Text) <> Length(Utf8Expected) then
    Halt(5);
  for I := 1 to Length(Utf8Expected) do
    if Ord(Utf8Text[I]) <> Utf8Expected[I] then
      Halt(6);

  WriteLn('KOI8U_CODEPAGE_DIRECTIVE_PASS');
end.