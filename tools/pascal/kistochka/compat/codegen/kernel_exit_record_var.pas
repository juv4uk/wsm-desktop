{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Exit(T) для змінної-запису: не виклик, а ціле копіювання в результат.

  Результат-запис повертається прихованим вказівником, тож Exit(T) - це те
  саме, що R := T: джерело бере Designator, призначення - прихований
  вказівник. Доти ця форма відмовляла ceTypeMismatch: гілка exit знала лише
  скалярний EmitStore і виклик, що повертає запис. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_exit_record_var;

type
  TPair = record
    A, B: LongInt;
  end;

  TBuffer = record
    Tag: Byte;
    Count: LongInt;
    Data: array[0..3] of Byte;
  end;

function PairOf(A, B: LongInt): TPair;
var
  T: TPair;
begin
  T.A := A;
  T.B := B;
  Exit(T);
end;

{ Гілка if: копіювання відбувається лише на одному шляху. }
function Clamped(A: LongInt): TPair;
var
  T: TPair;
begin
  if A < 0 then
  begin
    T.A := 0;
    T.B := 0;
    Exit(T);
  end;
  T.A := A;
  T.B := A * 2;
  Exit(T);
end;

function BufferOf(Tag: Byte): TBuffer;
var
  R: TBuffer;
  I: LongInt;
begin
  R.Tag := Tag;
  R.Count := 4;
  for I := 0 to 3 do
    R.Data[I] := Tag + Byte(I);
  Exit(R);
end;

var
  P: TPair;
  B: TBuffer;

begin
  P := PairOf(3, 4);
  if (P.A <> 3) or (P.B <> 4) then
    Halt(1);

  P := Clamped(-7);
  if (P.A <> 0) or (P.B <> 0) then
    Halt(2);

  P := Clamped(6);
  if (P.A <> 6) or (P.B <> 12) then
    Halt(3);

  { Запис із масивом усередині: копіюється цілком, не лише перше поле. }
  B := BufferOf(10);
  if (B.Tag <> 10) or (B.Count <> 4) then
    Halt(4);
  if (B.Data[0] <> 10) or (B.Data[3] <> 13) then
    Halt(5);
end.
