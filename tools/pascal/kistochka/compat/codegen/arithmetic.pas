{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program arithmetic;

{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}{$H-}{$J-}

var
  A, B, C: LongInt;
begin
  A := 17;
  B := (A + 5) * 3 - 4;
  C := -B div 7 + B mod 7;
  if C <> -2 then Halt(1);
  if -A mod 5 <> -2 then Halt(2);
  if A div -4 <> -4 then Halt(3);
  A := (A + 1) * (A - (2 - A)) + -(3 - A) * +2;
  if A <> 604 then Halt(4);
  if (A - 4) div (2 * 3) <> 100 then Halt(5);
  Halt((B))
end.
