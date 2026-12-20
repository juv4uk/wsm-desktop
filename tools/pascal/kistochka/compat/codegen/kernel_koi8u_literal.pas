{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Рядков╕ л╕терали й стал╕ масиви в KOI8-U: К╕сточка мусить зберегти
  байти джерела без перекодування. Кожен байт перев╕ря╓мо через Ord(),
  тому програма не залежить в╕д того, чим кодували файл - вона ф╕ксу╓,
  що байти д╕йшли до виконання незм╕неними. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_koi8u_literal;

const
  Name: PChar = 'Укра╖на';
  Parts: array[0..3] of PChar = ('╕', '╖', '╜', '╓');

var
  Same: PChar;

begin
  if Ord(Name[0]) <> $F5 then Halt(1);
  if Ord(Name[1]) <> $CB then Halt(2);
  if Ord(Name[6]) <> $C1 then Halt(3);
  if Ord(Name[7]) <> 0 then Halt(4);
  if Ord(Parts[0][0]) <> $A6 then Halt(5);
  if Ord(Parts[1][0]) <> $A7 then Halt(6);
  if Ord(Parts[2][0]) <> $AD then Halt(7);
  if Ord(Parts[3][0]) <> $A4 then Halt(8);
  Same := 'Укра╖на';
  if Ord(Same[4]) <> $A7 then Halt(9);
end.
