{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Проба директиви CODEPAGE UTF8: джерело, оголошене як UTF-8, читається
  побайтово без втрат і без перекодування.

  Раніше ця проба звалася koi8u_codepage_directive_selftest і перевіряла
  CP21866: після міграції дерева на UTF-8 її власне джерело теж стало
  UTF-8, тому StringCodePage(RawText) = 65001, і перевірка на 21866
  неодмінно валилася (Halt(1)) - саме через це
  scripts/bootstrap-local-fpc.sh виходив кодом 7.

  Долю CP21866 вирішено так: карта лишається (її ставить
  scripts/prepare-fpc-koi8u-codepage.sh), і її перевіряє ОКРЕМИЙ
  згенерований фікстур із директивою 21866 - його пише сам скрипт у
  тимчасову теку, бо KOI8-U-байти в дереві заборонені
  (scripts/check-koi8u-display.sh). А ця проба перевіряє те, що в дереві
  справді є: директиву UTF-8. }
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
