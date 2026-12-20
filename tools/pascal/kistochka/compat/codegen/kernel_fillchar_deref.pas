{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `FillChar(P^, N, V)` заповнює ціль, а не змінну-вказівник. Дві форми:
  типізований вказівник і голий `Pointer` (розіменування без типу, як у
  `FillChar(Block^, SizeOf(Block^), 0)` у ядрі). }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_fillchar_deref;

var
  A: array[0..3] of Byte;
  B: array[0..3] of Byte;
  P: PByte;
  Block: Pointer;
  Sum, I: LongInt;

begin
  for I := 0 to 3 do
  begin
    A[I] := 1;
    B[I] := 1;
  end;
  P := @A[0];
  FillChar(P^, 4, 0);
  Block := Pointer(@B[0]);
  FillChar(Block^, 4, 0);
  Sum := 0;
  for I := 0 to 3 do
  begin
    if A[I] <> 0 then Inc(Sum, 1);
    if B[I] <> 0 then Inc(Sum, 2);
  end;
  Halt(Sum);
end.
