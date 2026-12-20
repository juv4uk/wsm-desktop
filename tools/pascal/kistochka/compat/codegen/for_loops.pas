{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program for_loops;
var
  I: LongInt; B: Byte; Sum, Count: LongInt; Q: QWord;
function Triangle(N: LongInt): LongInt;
var K, T: LongInt;
begin
  T := 0;
  for K := 1 to N do T := T + K;
  Triangle := T;
end;
begin
  Sum := 0;
  for I := 1 to 10 do Sum := Sum + I;                 { 55 }
  for I := 10 downto 1 do Sum := Sum + 1;             { +10 }
  for I := 5 to 1 do Sum := Sum + 1000;               { жодно╖ ╕терац╕╖ }
  Count := 0;
  for B := 250 to 255 do Count := Count + 1;          { Byte не переповню╓ться }
  if Count = 6 then Sum := Sum + 1;
  Count := 0;
  for B := 3 downto 0 do Count := Count + 1;
  if Count = 4 then Sum := Sum + 2;
  Count := 0;
  for Q := 0 to 4 do Count := Count + 1;
  if Count = 5 then Sum := Sum + 4;
  for I := 1 to 3 do
    for B := 1 to 3 do
      Sum := Sum + 1;                                  { +9 }
  Sum := Sum + Triangle(4);                            { +10 }
  Halt(Sum);
end.
