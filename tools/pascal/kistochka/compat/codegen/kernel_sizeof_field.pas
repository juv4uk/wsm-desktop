{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{$mode objfpc}{$CODEPAGE UTF8}
program kernel_sizeof_field;
{ SizeOf поля запису й елемента масиву: та сама стала, що й у FPC.
  Дзеркало tools/pascal/wsm_komora_read.pas:269 — SizeOf(S.Reserved). }
type
  TSuper = record
    Generation: LongWord;
    Reserved: array[0..7] of Byte;
    Count: Word;
  end;
  TArr = array[0..3] of TSuper;
var
  S: TSuper;
  A: TArr;
  I: LongInt;
begin
  I := 1;
  WriteLn(SizeOf(S.Reserved), ' ', SizeOf(S.Generation), ' ', SizeOf(A[I]), ' ',
    SizeOf(S));
end.
