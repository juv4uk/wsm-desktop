{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `SizeOf(P^)` - розмір цілі вказівника, а не самого вказівника.
  Саме ця форма стояла в ядрі: `FillChar(Block^, SizeOf(Block^), 0)`. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
program kernel_sizeof_deref;

type
  TCell = record
    Lo, Hi: LongInt;
  end;
  PCell = ^TCell;

var
  B: PByte;
  W: PWord;
  D: PLongWord;
  Q: PQWord;
  C: PCell;
  Sum, Step: LongInt;
begin
  Sum := 0;
  if SizeOf(B^) <> 1 then Inc(Sum, 1);
  if SizeOf(W^) <> 2 then Inc(Sum, 2);
  if SizeOf(D^) <> 4 then Inc(Sum, 4);
  if SizeOf(Q^) <> 8 then Inc(Sum, 8);
  if SizeOf(C^) <> 8 then Inc(Sum, 16);
  { Той самий вираз як крок, а не лише як порівняння. }
  Step := SizeOf(C^);
  if Step <> 8 then Inc(Sum, 32);
  Halt(Sum);
end.
