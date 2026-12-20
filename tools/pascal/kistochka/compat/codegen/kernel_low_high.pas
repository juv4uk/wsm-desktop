{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_low_high;

{ Low(X)/High(X) - межі масиву. Саме так лексер Кісточки обходить
  таблицю директив: for I := Low(Allowed) to High(Allowed). }

{$mode objfpc}{$H-}{$J-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

type
  TNames = array[0..3] of LongInt;

var
  A: TNames;
  B: array[2..7] of LongInt;
  I, S, Code: LongInt;
begin
  S := 0;
  for I := Low(A) to High(A) do
    S := S + I;                 { 0+1+2+3 = 6 }

  Code := S;
  if High(A) = 3 then
    Code := Code + 10;
  if Low(A) = 0 then
    Code := Code + 20;
  { Межі не прибиті до нуля: на array[2..7] має бути 7 і 2. }
  if High(B) = 7 then
    Code := Code + 40;
  if Low(B) = 2 then
    Code := Code + 80;

  Halt(Code);
end.
