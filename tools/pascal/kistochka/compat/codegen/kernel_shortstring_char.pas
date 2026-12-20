{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самозб╕рка, ст╕на "символьний л╕терал у ShortString": FPC прийма╓
  `S := 'a'` ╕ `S := #97` як рядок з одного символа. К╕сточка тримала
  таку сталу типом Char ╕ в╕дмовляла з "типи не зб╕гаються", тож
  одновимвольн╕ л╕терали в драйвер╕ (kistochka.lpr) були недосяжн╕.
  Тут перев╕ряються обидв╕ форми, Length, ╕ндексац╕я ╕ байт у [0].
  Код виходу мусить зб╕гтися з FPC: 11. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
program kernel_shortstring_char;

var
  S: ShortString;

begin
  S := 'a';
  if Length(S) <> 1 then
    Halt(201);
  if S[1] <> 'a' then
    Halt(202);
  S := #98;
  if Length(S) <> 1 then
    Halt(203);
  if S[1] <> 'b' then
    Halt(204);
  Halt(Length(S) * 10 + Ord(S[1]) - 97);
end.
