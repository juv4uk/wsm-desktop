{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ UTF-8-джерело з явними KOI8-U байтами даних. Кісточка має зберегти їх
  без декодування та повторного кодування. }
{$mode fpc}{$CODEPAGE UTF8}{$H-}
program kernel_koi8u_literal;

const
  Name: PChar = #$F5#$CB#$D2#$C1#$A7#$CE#$C1;
  Parts: array[0..3] of PChar = (#$A6, #$A7, #$AD, #$A4);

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
  Same := #$F5#$CB#$D2#$C1#$A7#$CE#$C1;
  if Ord(Same[4]) <> $A7 then Halt(9);
end.
