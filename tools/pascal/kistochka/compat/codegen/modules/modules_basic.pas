{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program modules_basic;

uses kmod_counter, kmod_geometry;

var
  A, B: TPoint;
  Q: PPoint;
  Sum: LongInt;

begin
  A.X := 1; A.Y := 2;
  B.X := 10; B.Y := -4;
  Shift(A, 2, 3);
  Q := @B;
  Shift(Q^, -1, 0);
  Sum := Manhattan(A, B);              { |3-9| + |5+4| = 15 }
  Bump(10);
  Sum := Sum + Total;                  { Total: 5 + 5 + 23 = 33 }
  Sum := Sum + Calls * 10 + Step;      { три виклики: 30 + 3 }
  Halt(Sum);
end.
