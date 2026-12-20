{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}{$H-}
program named_constants;
const
  Ten = 10;
  Neg = -Ten;
  Big = 3000000000;
  Mask = 255 and (Ten * 2);
  Letter = 'A';
  Yes = True;
  Next = Ord(Letter) + 1;
var
  B: Byte; I: LongInt; C: Char; Sum: LongInt;
begin
  Sum := 0;
  B := Mask;
  if B = 20 then Sum := Sum + 1;
  I := Neg;
  if I = -10 then Sum := Sum + 2;
  if Big > 2999999999 then Sum := Sum + 4;
  C := Letter;
  if C = 'A' then Sum := Sum + 8;
  if Yes then Sum := Sum + 16;
  if Next = 66 then Sum := Sum + 32;
  C := Chr(Next);
  if C = 'B' then Sum := Sum + 64;
  Halt(Sum);
end.
