{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Джерело мусить бути валідним UTF-8 — з нього перекодовується KOI8-U
  (вказівка власника #2506). Тут перевіряємо, що коректна кирилиця в
  літералах проходить без змін: саме перекодування з'явиться разом із
  кодеком (#2507). }
{$mode objfpc}{$H-}
program kernel_utf8_source;

var
  S: PChar;

begin
  S := 'Привіт';
  if S[0] <> #$D0 then Halt(1);
  if S[1] <> #$9F then Halt(2);
  S := 'їжак';
  if S[0] <> #$D1 then Halt(3);
  S := 'plain ascii';
  if S[0] <> 'p' then Halt(4);
end.
