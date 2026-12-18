{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вбудована `Move(Dest, Src, Count)`: `rep movsb`, як у RTL. Форма з ядра:
  `Move(P^, Fresh^, Old)` у `wsm.kheap.pas`. Перекриття ділянок не
  підтримується — копіюємо вперед. }
{$mode objfpc}{$H-}
program kernel_move;

var
  A, B: array[0..7] of Byte;
  P, Q: PByte;
  Sum, I: LongInt;

begin
  for I := 0 to 7 do
  begin
    A[I] := I * 3;
    B[I] := 0;
  end;
  Move(B, A, 8);
  Sum := 0;
  for I := 0 to 7 do
  begin
    if B[I] <> A[I] then Inc(Sum, 1);
    B[I] := 0;
  end;
  { Той самий обсяг, але через вказівники й розіменування. }
  P := @A[0];
  Q := @B[0];
  Move(Q^, P^, 4);
  for I := 0 to 3 do
    if B[I] <> A[I] then Inc(Sum, 2);
  if B[4] <> 0 then Inc(Sum, 4);
  Halt(Sum);
end.
