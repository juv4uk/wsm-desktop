{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}{$H-}
program static_arrays;
const N = 5;
type
  TRow = array[1..3] of LongInt;
  TGrid = array[1..2, 1..3] of Byte;
var
  A: array[0..N - 1] of LongInt;
  B: array[-2..2] of Int64;
  C: array[0..3] of Char;
  G: TGrid;
  H: array[1..2] of TRow;
  I, J, Sum: LongInt;
procedure Fill(var X: TRow; V: LongInt);
var K: LongInt;
begin
  for K := 1 to 3 do X[K] := V * K;
end;
function Total(var X: TRow): LongInt;
begin
  Total := X[1] + X[2] + X[3];
end;
begin
  Sum := 0;
  for I := 0 to N - 1 do A[I] := I * I;
  for I := 0 to N - 1 do Sum := Sum + A[I];          { 30 }
  for I := -2 to 2 do B[I] := I;
  Sum := Sum + B[-2] + B[2] + 10;                    { +10 }
  C[0] := 'a'; C[3] := Chr(Ord(C[0]) + 3);
  if C[3] = 'd' then Sum := Sum + 1;
  for I := 1 to 2 do
    for J := 1 to 3 do G[I, J] := I * 10 + J;
  Sum := Sum + G[2, 3];                              { +23 }
  Fill(H[1], 2); Fill(H[2], 3);
  Sum := Sum + Total(H[1]) + Total(H[2]);            { 12 + 18 }
  H[1] := H[2];
  Sum := Sum + H[1][3];                              { +9 }
  Inc(A[2]); Inc(A[2], 5); Dec(A[3], 2);
  Sum := Sum + A[2] + A[3];                          { 10 + 7 }
  Halt(Sum);
end.
