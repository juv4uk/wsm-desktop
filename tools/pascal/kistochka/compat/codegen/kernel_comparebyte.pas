{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{$mode objfpc}{$CODEPAGE UTF8}
program kernel_comparebyte;
{ CompareByte(Buf1, Buf2, Len): лексикографічне порівняння байтів, як у FPC.
  Дзеркало tools/pascal/wsm_komora_read.pas:731 — перевірка впорядкованості
  ключів індексу. Друкуються знак і точна різниця першого розбіжного байта,
  а також рівні буфери й нульова довжина. }
var
  A, B: array[0..7] of Byte;
  I, R: LongInt;
begin
  for I := 0 to 7 do
  begin
    A[I] := Byte(I * 3);
    B[I] := Byte(I * 3);
  end;
  Write(CompareByte(A[0], B[0], 8), ' ');
  B[5] := 99;
  R := CompareByte(A[0], B[0], 8);
  if R < 0 then Write('lt ') else if R > 0 then Write('gt ') else Write('eq ');
  R := CompareByte(B[0], A[0], 8);
  if R > 0 then Write('gt2 ') else Write('no ');
  Write(CompareByte(A[0], B[0], 5), ' ');
  Write(CompareByte(A[0], B[0], 0), ' ');
  WriteLn(CompareByte(A[3], A[0], 3));
end.
