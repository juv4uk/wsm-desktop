{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_enum;

{ Перелік як тип: члени — цілі сталі від нуля, тип — скаляр
  потрібної ширини. Перевіряємо і присвоєння, і порівняння, і те,
  що сусідні члени не злипаються в одне значення. }

{$mode objfpc}{$H-}{$J-}

type
  TKind = (kA, kB, kC, kD);
  TBig = (b0, b1, b2, b3, b4, b5, b6, b7, b8, b9);

var
  K: TKind;
  B: TBig;
  Code: LongInt;
begin
  K := kA;
  if K = kA then
    Code := 10
  else
    Code := 11;

  K := kC;
  if K = kC then
    Code := Code + 20
  else
    Code := Code + 21;

  K := kD;
  if K > kC then
    Code := Code + 30
  else
    Code := Code + 31;

  B := b9;
  if B = b9 then
    Code := Code + 40
  else
    Code := Code + 41;

  Halt(Code);
end.
