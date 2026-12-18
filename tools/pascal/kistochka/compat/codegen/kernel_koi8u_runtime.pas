{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ The source is KOI8-U; assertions run against Pascal Char values at runtime. }
{$mode objfpc}{$H-}{$J-}{$codepage koi8-u}
program kernel_koi8u_runtime;

const
  Greeting: PChar = 'Прив╕т ╜анок';

begin
  if Greeting[0] <> 'П' then Halt(1);
  if Greeting[1] <> 'р' then Halt(2);
  if Greeting[2] <> 'и' then Halt(3);
  if Greeting[3] <> 'в' then Halt(4);
  if Greeting[4] <> '╕' then Halt(5);
  if Greeting[5] <> 'т' then Halt(6);
  if Greeting[6] <> ' ' then Halt(7);
  if Greeting[7] <> '╜' then Halt(8);
  if Greeting[8] <> 'а' then Halt(9);
  if Greeting[9] <> '{7' then Halt(10);
  if Greeting[10] <> 'о' then Halt(11);
  if Greeting[11] <> 'С' then Halt(12);
  if Greeting[12] <> #0 then Halt(13);
  Halt(0);
end.
