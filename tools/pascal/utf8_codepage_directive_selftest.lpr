{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Проба директиви CODEPAGE UTF8: джерело, оголошене як UTF-8, читається
  побайтово без втрат і без перекодування. }
program utf8_codepage_directive_selftest;

{$mode objfpc}{$H+}
{$CODEPAGE UTF8}

uses
  cwstring;

const
  Utf8Expected: array[1..12] of Byte = (
    $D0, $9F, $D1, $80, $D0, $B8, $D0, $B2, $D1, $96, $D1, $82);

var
  Utf8Text: UTF8String;
  I: LongInt;

begin
  Utf8Text := 'Привіт';

  if StringCodePage(Utf8Text) <> 65001 then
    Halt(1);
  if Length(Utf8Text) <> Length(Utf8Expected) then
    Halt(2);
  for I := 1 to Length(Utf8Expected) do
    if Ord(Utf8Text[I]) <> Utf8Expected[I] then
      Halt(3);

  WriteLn('UTF8_CODEPAGE_DIRECTIVE_PASS');
end.
