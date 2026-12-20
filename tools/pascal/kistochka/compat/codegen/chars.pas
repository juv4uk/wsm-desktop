{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}{$H-}
program chars;
var
  C: Char; N, Sum: LongInt;
function Up(X: Char): Char;
begin
  if (X >= 'a') and (X <= 'z') then
    Up := Chr(Ord(X) - 32)
  else
    Up := X;
end;
begin
  Sum := 0;
  C := 'q';
  if Up(C) = 'Q' then Sum := Sum + 1;
  if Up('7') = '7' then Sum := Sum + 2;
  N := Ord('A');
  if N = 65 then Sum := Sum + 4;
  C := Chr(200);
  if Ord(C) = 200 then Sum := Sum + 8;
  if 'a' < 'b' then Sum := Sum + 16;
  Halt(Sum);
end.
