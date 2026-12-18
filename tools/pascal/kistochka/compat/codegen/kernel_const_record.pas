{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ const-запис у параметрі: FPC передає за посиланням, не копією.
  Без цього власні модулі Кісточки не генерувалися — IsValidScope
  (const Table: TSymbolTable) був першою відмовою. }
{$mode objfpc}{$H-}
program kernel_const_record;
type
  TPair = record
    A, B: LongInt;
  end;
var
  G: TPair;

function Sum(const P: TPair): LongInt;
begin
  Sum := P.A + P.B;
end;

function Scaled(const P: TPair; K: LongInt): LongInt;
begin
  Scaled := (P.A + P.B) * K;
end;

begin
  G.A := 2;
  G.B := 3;
  if Sum(G) <> 5 then
    Halt(1);
  if Scaled(G, 4) <> 20 then
    Halt(2);
end.
