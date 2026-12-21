{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ UTF-8 is tested through PAnsiChar: its indexing is explicitly byte-oriented
  even when FPC is built with UNICODERTL and PChar aliases PWideChar. }
{$mode fpc}{$CODEPAGE UTF8}{$H-}{$J-}
program kernel_koi8u_runtime;

const
  Ukrainian: PAnsiChar = 'ЄІЇҐєіїґ';

begin
  if Ord(Ukrainian[0]) <> $D0 then Halt(1);
  if Ord(Ukrainian[1]) <> $84 then Halt(2);
  if Ord(Ukrainian[2]) <> $D0 then Halt(3);
  if Ord(Ukrainian[3]) <> $86 then Halt(4);
  if Ord(Ukrainian[4]) <> $D0 then Halt(5);
  if Ord(Ukrainian[5]) <> $87 then Halt(6);
  if Ord(Ukrainian[6]) <> $D2 then Halt(7);
  if Ord(Ukrainian[7]) <> $90 then Halt(8);
  if Ord(Ukrainian[8]) <> $D1 then Halt(9);
  if Ord(Ukrainian[9]) <> $94 then Halt(10);
  if Ord(Ukrainian[10]) <> $D1 then Halt(11);
  if Ord(Ukrainian[11]) <> $96 then Halt(12);
  if Ord(Ukrainian[12]) <> $D1 then Halt(13);
  if Ord(Ukrainian[13]) <> $97 then Halt(14);
  if Ord(Ukrainian[14]) <> $D2 then Halt(15);
  if Ord(Ukrainian[15]) <> $91 then Halt(16);
  if Ord(Ukrainian[16]) <> 0 then Halt(17);
  Halt(0);
end.
