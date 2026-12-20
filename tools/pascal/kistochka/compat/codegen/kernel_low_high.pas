{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_low_high;

{ Low(X)/High(X) - меж╕ масиву. Саме так лексер К╕сточки обходить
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
  { Меж╕ не прибит╕ до нуля: на array[2..7] ма╓ бути 7 ╕ 2. }
  if High(B) = 7 then
    Code := Code + 40;
  if Low(B) = 2 then
    Code := Code + 80;

  Halt(Code);
end.
