{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ KOI8-U RFC 2319 letters, checked as Pascal Char values at runtime. }
{ Файл уже записаний байтами KOI8-U, тому директива {$codepage koi8-u}
  тут не потрібна — і шкідлива: FPC 3.2.2 не знає такої назви кодової
  сторінки і валить збірку з «Unknown codepage», а без директиви байти
  проходять у PChar-константу незміненими на обох компіляторах. }
{$mode objfpc}{$H-}{$J-}
program kernel_koi8u_runtime;

const
  Ukrainian: PChar = '��������';

begin
  if Ukrainian[0] <> '�' then Halt(1);
  if Ukrainian[1] <> '�' then Halt(2);
  if Ukrainian[2] <> '�' then Halt(3);
  if Ukrainian[3] <> '�' then Halt(4);
  if Ukrainian[4] <> '�' then Halt(5);
  if Ukrainian[5] <> '�' then Halt(6);
  if Ukrainian[6] <> '�' then Halt(7);
  if Ukrainian[7] <> '�' then Halt(8);
  if Ukrainian[8] <> #0 then Halt(9);
  Halt(0);
end.
