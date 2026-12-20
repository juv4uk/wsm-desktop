{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест bazar_hex: спільні перевірки шістнадцяткового тексту.

  Тест навмисно перевіряє РІЗНИЦЮ, яку кожен виклик зберігає:
  IsHexLower не приймає великих літер, IsHexAny приймає,
  IsHexLen вимагає точної довжини. Саме на цій різниці раніше
  розходилися чотири копії циклу в модулях Базара. }
program bazar_hex_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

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
  Check('порожній рядок не шістнадцятковий', not IsHexLower(''));
  Check('порожній рядок не шістнадцятковий (any)', not IsHexAny(''));
  Check('цифри приймаються', IsHexLower('0123456789'));
  Check('малі літери приймаються', IsHexLower('abcdef'));
  Check('великі літери відхиляються строгим', not IsHexLower('ABCDEF'));
  Check('великі літери приймаються м''яким', IsHexAny('ABCDEF'));
  Check('змішаний регістр приймається м''яким', IsHexAny('aBcDeF'));
  Check('сторонній символ відхиляється', not IsHexLower('abcg'));
  Check('пробіл відхиляється', not IsHexLower('ab c'));
  Check('тире відхиляється', not IsHexLower('ab-c'));

  Check('довжина 64 приймається',
    IsHexLen(StringOfChar('a', 64), HexDigestLen, False));
  Check('довжина 63 відхиляється',
    not IsHexLen(StringOfChar('a', 63), HexDigestLen, False));
  Check('довжина 65 відхиляється',
    not IsHexLen(StringOfChar('a', 65), HexDigestLen, False));
  Check('строга довжина не приймає великих',
    not IsHexLen(StringOfChar('A', 64), HexDigestLen, False));
  Check('м''яка довжина приймає великі',
    IsHexLen(StringOfChar('A', 64), HexDigestLen, True));

  Check('IsHexDigit: мала цифра', IsHexDigit('f', False));
  Check('IsHexDigit: велика лише з дозволом', not IsHexDigit('F', False));
  Check('IsHexDigit: велика з дозволом', IsHexDigit('F', True));

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
    Halt(1);
end.
