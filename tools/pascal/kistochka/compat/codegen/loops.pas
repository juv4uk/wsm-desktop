{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program loops;

{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}{$H-}{$J-}

var
  N, Divisor, Count: LongInt;
begin
  N := 2;
  Count := 0;
  while N < 200 do
  begin
    Divisor := 2;
    while (Divisor * Divisor <= N) do
    begin
      if N mod Divisor = 0 then
        Divisor := N
      else
        Divisor := Divisor + 1
    end;
    if Divisor * Divisor > N then
      if Divisor <> N then Count := Count + 1;
    N := N + 1
  end;
  Halt(Count)
end.
