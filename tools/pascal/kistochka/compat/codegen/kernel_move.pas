{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вбудована `Move(Source, Dest, Count)` — порядок як у FPC: перший
  аргумент джерело, другий приймач. `rep movsb`.
  Фікстура навмисно розрізняє напрямок: джерело й приймач мають різні
  значення, і перевіряється ще й те, що джерело не змінилось.
  Перекриття ділянок не підтримується. }
{$mode objfpc}{$H-}
program kernel_move;

type
  TPair = record
    Lo, Hi: LongInt;
  end;
  PPair = ^TPair;

var
  A, B: array[0..3] of LongInt;
  C: array[0..7] of Byte;
  D: array[0..7] of Byte;
  Src, Dst: TPair;
  Sum, I: LongInt;

begin
  for I := 0 to 3 do
  begin
    A[I] := I + 11;          { 11, 12, 13, 14 }
    B[I] := 0 - (I + 1);     { -1, -2, -3, -4 }
  end;
  Move(A, B, 16);
  Sum := 0;
  for I := 0 to 3 do
  begin
    if B[I] <> A[I] then Inc(Sum, 1);          { приймач отримав джерело }
    if A[I] <> I + 11 then Inc(Sum, 2);        { джерело не змінилось }
  end;
  for I := 0 to 7 do
  begin
    C[I] := I + 1;
    D[I] := 200;
  end;
  { Запис як джерело й приймач. }
  Src.Lo := 21; Src.Hi := 22;
  Dst.Lo := 0; Dst.Hi := 0;
  Move(Src, Dst, SizeOf(TPair));
  if Dst.Lo <> 21 then Inc(Sum, 4);
  if Dst.Hi <> 22 then Inc(Sum, 8);
  Halt(Sum);
end.
