{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Запис за адресою: P^ := v, R^.F := v, A[i] := v.
  Ціль обчислюється рівно один раз — адреса зберігається на стеку,
  поки рахується значення. }
{$mode objfpc}{$H-}
program kernel_store_through_ptr;

type
  TRec = record A: LongInt; B: Byte; end;
  PByte = ^Byte;

var
  Buf: array[0..3] of Byte;
  R: TRec;
  P: ^Byte;
  Q: ^LongInt;
  Idx: LongInt;

begin
  P := @Buf[0];
  P^ := 7;
  if Buf[0] <> 7 then Halt(1);

  Inc(P);
  P^ := 9;
  if Buf[1] <> 9 then Halt(2);

  Q := @R.A;
  Q^ := 42;
  if R.A <> 42 then Halt(3);

  R.B := 5;
  if R.B <> 5 then Halt(4);

  Idx := 3;
  Buf[Idx] := 11;
  if Buf[3] <> 11 then Halt(5);
end.
