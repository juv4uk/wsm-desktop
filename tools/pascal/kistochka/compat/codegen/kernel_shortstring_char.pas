{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самозбірка, стіна "символьний літерал у ShortString": FPC приймає
  `S := 'a'` і `S := #97` як рядок з одного символа. Кісточка тримала
  таку сталу типом Char і відмовляла з "типи не збігаються", тож
  одновимвольні літерали в драйвері (kistochka.lpr) були недосяжні.
  Тут перевіряються обидві форми, Length, індексація і байт у [0].
  Код виходу мусить збігтися з FPC: 11. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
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
