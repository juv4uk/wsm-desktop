{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program bool_logic;
var
  A, B: Boolean; N: LongInt; Sum: LongInt;
function Touch(V: Boolean): Boolean;
begin
  N := N + 1;
  Touch := V;
end;
begin
  Sum := 0; N := 0;
  A := True; B := False;
  if A and not B then Sum := Sum + 1;
  if A or B then Sum := Sum + 2;
  if A xor B then Sum := Sum + 4;
  if not (A and B) then Sum := Sum + 8;
  if (A = True) and (B <> True) then Sum := Sum + 16;
  if B and Touch(True) then Sum := Sum + 100;   { короткого замикання: Touch не викликається }
  if A or Touch(True) then Sum := Sum + 32;
  if N = 0 then Sum := Sum + 64;
  B := (3 < 4) and (5 >= 5);
  if B then Sum := Sum + 128;
  Halt(Sum);
end.
