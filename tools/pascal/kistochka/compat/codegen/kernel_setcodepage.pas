{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `SetCodePage(S, CP, False)` і сталі кодової сторінки FPC (`CP_UTF8`,
  `CP_NONE`, `CP_ACP`, `CP_ASCII`). У Кісточки заголовка кодової сторінки
  немає, тож Convert = False - нічим не шкодить (нічого не робить), а
  Convert = True (перекодування) - відмова, стереже
  refuse_setcodepage_convert.

  Стіна: ui/src/vy_fat.pas:350 `SetCodePage(R, CP_UTF8, False)` - і
  `SetCodePage`, і `CP_UTF8` були невідомими іменами (ceUnknownName).

  Що перевіряється:

  - `SetCodePage(R, CP_UTF8, False)` і `SetCodePage(S, CP_NONE, False)` для
    RawByteString - байти рядка не змінюються (у FPC перший параметр саме
    `var RawByteString`, AnsiString туди не йде);
  - значення сталих: 65001, 65535, 0, 20127;
  - стала як звичайне число (`WriteLn(CP_UTF8)`), у виразі й у присвоєнні;
  - усе порівнюється з FPC побайтно (stdout і код виходу). }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_setcodepage;

var
  R: RawByteString;
  S: RawByteString;
  N: LongWord;
begin
  R := 'abc';
  SetCodePage(R, CP_UTF8, False);
  WriteLn(R);
  WriteLn(Length(R));
  S := 'Україна';
  SetCodePage(S, CP_NONE, False);
  WriteLn(Length(S));
  WriteLn(Ord(S[1]));
  WriteLn(CP_UTF8);
  WriteLn(CP_NONE);
  WriteLn(CP_ACP);
  WriteLn(CP_ASCII);
  N := CP_UTF8 - 65000;
  WriteLn(N);
end.
