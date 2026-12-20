{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ KOI8-U RFC 2319 letters, checked as Pascal Char values at runtime. }
{$mode objfpc}{$H-}{$J-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_koi8u_runtime;

const
  Ukrainian: PChar = 'ЄІЇҐєіїґ';

begin
  if Ukrainian[0] <> 'Є' then Halt(1);
  if Ukrainian[1] <> 'І' then Halt(2);
  if Ukrainian[2] <> 'Ї' then Halt(3);
  if Ukrainian[3] <> 'Ґ' then Halt(4);
  if Ukrainian[4] <> 'є' then Halt(5);
  if Ukrainian[5] <> 'і' then Halt(6);
  if Ukrainian[6] <> 'ї' then Halt(7);
  if Ukrainian[7] <> 'ґ' then Halt(8);
  if Ukrainian[8] <> #0 then Halt(9);
  Halt(0);
end.
