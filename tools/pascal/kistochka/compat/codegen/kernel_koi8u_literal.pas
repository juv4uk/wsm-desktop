{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Рядкові літерали й сталі масиви в KOI8-U: Кісточка мусить зберегти
  байти джерела без перекодування. Кожен байт перевіряємо через Ord(),
  тому програма не залежить від того, чим кодували файл - вона фіксує,
  що байти дійшли до виконання незміненими. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_koi8u_literal;

const
  Name: PChar = 'Україна';
  Parts: array[0..3] of PChar = ('і', 'ї', 'ґ', 'є');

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
  Same := 'Україна';
  if Ord(Same[4]) <> $A7 then Halt(9);
end.
