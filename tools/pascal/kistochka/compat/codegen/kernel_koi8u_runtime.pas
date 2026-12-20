{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ KOI8-U RFC 2319 letters, checked as Pascal Char values at runtime. }
{$mode objfpc}{$H-}{$J-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_koi8u_runtime;

const
  Ukrainian: PChar = '´¶·½¤¦§­';

begin
  if Ukrainian[0] <> '´' then Halt(1);
  if Ukrainian[1] <> '¶' then Halt(2);
  if Ukrainian[2] <> '·' then Halt(3);
  if Ukrainian[3] <> '½' then Halt(4);
  if Ukrainian[4] <> '¤' then Halt(5);
  if Ukrainian[5] <> '¦' then Halt(6);
  if Ukrainian[6] <> '§' then Halt(7);
  if Ukrainian[7] <> '­' then Halt(8);
  if Ukrainian[8] <> #0 then Halt(9);
  Halt(0);
end.
