{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program functions;

{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}{$H-}{$J-}

var
  Calls, N: LongInt;

function Factorial(N: LongInt): LongInt;
begin
  if N < 2 then Exit(1);
  Factorial := N * Factorial(N - 1)
end;

function Fibonacci(N: LongInt): LongInt;
begin
  if N < 2 then
    Fibonacci := N
  else
    Fibonacci := Fibonacci(N - 1) + Fibonacci(N - 2)
end;

function Gcd(A, B: LongInt): LongInt;
begin
  while B <> 0 do
  begin
    Gcd := A mod B;
    A := B;
    B := Gcd
  end;
  Gcd := A
end;

function Seven: LongInt;
begin
  Calls := Calls + 1;
  Seven := 7
end;

function Count(var Depth: LongInt; Left: LongInt): LongInt;
var
  Mine: LongInt;
begin
  Mine := Left;
  Count := 0;
  if Left > 0 then
  begin
    Depth := Depth + 1;
    Count := Count(Depth, Left - 1)
  end;
  Count := Count + Mine
end;

begin
  if Factorial(7) <> 5040 then Halt(1);
  if Fibonacci(15) <> 610 then Halt(2);
  if Gcd(1071, 462) <> 21 then Halt(3);
  N := Seven;
  N := N + Seven();
  Seven;
  if Calls <> 3 then Halt(4);
  if N <> 14 then Halt(5);
  N := 0;
  if Count(N, 4) <> 10 then Halt(6);
  if N <> 4 then Halt(7);
  if N = 4 then Halt(77);
  Exit;
  Halt(99)
end.
