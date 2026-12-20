{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program nested_calls;

{$mode objfpc}{$H-}{$J-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

var
  X: LongInt;

function Twice(V: LongInt): LongInt;
begin
  Twice := V * 2
end;

function Mix(A, B, C: LongInt): LongInt;
begin
  Mix := A * 16 + B * 4 + C
end;

procedure Inside(var V: LongInt);
var
  Local: LongInt;

  { коментар м╕ж оголошеннями }
begin
  Local := V;
  V := Mix(Twice(Local), Twice(Twice(1)), (Local))
end;

procedure Outer(var W: LongInt; V: LongInt);
begin
  Inside(W);
  Inside(V);
  W := W + V
end;

begin
  X := 1;
  Outer(X, 2);
  Halt(X)
end.
