{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест bazar_hex: сп╕льн╕ перев╕рки ш╕стнадцяткового тексту.

  Тест навмисно перев╕ря╓ Р╤ЗНИЦЮ, яку кожен виклик збер╕га╓:
  IsHexLower не прийма╓ великих л╕тер, IsHexAny прийма╓,
  IsHexLen вимага╓ точно╖ довжини. Саме на ц╕й р╕зниц╕ ран╕ше
  розходилися чотири коп╕╖ циклу в модулях Базара. }
program bazar_hex_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  SysUtils, bazar_hex;

var
  Checks, Failures: Integer;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('  ok   ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('  FAIL ', Name);
  end;
end;

begin
  Check('порожн╕й рядок не ш╕стнадцятковий', not IsHexLower(''));
  Check('порожн╕й рядок не ш╕стнадцятковий (any)', not IsHexAny(''));
  Check('цифри приймаються', IsHexLower('0123456789'));
  Check('мал╕ л╕тери приймаються', IsHexLower('abcdef'));
  Check('велик╕ л╕тери в╕дхиляються строгим', not IsHexLower('ABCDEF'));
  Check('велик╕ л╕тери приймаються м''яким', IsHexAny('ABCDEF'));
  Check('зм╕шаний рег╕стр прийма╓ться м''яким', IsHexAny('aBcDeF'));
  Check('сторонн╕й символ в╕дхиля╓ться', not IsHexLower('abcg'));
  Check('проб╕л в╕дхиля╓ться', not IsHexLower('ab c'));
  Check('тире в╕дхиля╓ться', not IsHexLower('ab-c'));

  Check('довжина 64 прийма╓ться',
    IsHexLen(StringOfChar('a', 64), HexDigestLen, False));
  Check('довжина 63 в╕дхиля╓ться',
    not IsHexLen(StringOfChar('a', 63), HexDigestLen, False));
  Check('довжина 65 в╕дхиля╓ться',
    not IsHexLen(StringOfChar('a', 65), HexDigestLen, False));
  Check('строга довжина не прийма╓ великих',
    not IsHexLen(StringOfChar('A', 64), HexDigestLen, False));
  Check('м''яка довжина прийма╓ велик╕',
    IsHexLen(StringOfChar('A', 64), HexDigestLen, True));

  Check('IsHexDigit: мала цифра', IsHexDigit('f', False));
  Check('IsHexDigit: велика лише з дозволом', not IsHexDigit('F', False));
  Check('IsHexDigit: велика з дозволом', IsHexDigit('F', True));

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
    Halt(1);
end.
