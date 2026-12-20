{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_const_pchar;

{ Тип╕зована стала-вказ╕вник: `const D: PChar = '...'`. Саме так у
  лексер╕ К╕сточки оголошено директиви ({$asmmode intel} тощо). }

{$mode objfpc}{$H-}{$J-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

const
  Directive: PChar = 'intel';
  Empty: PChar = '';

function SecondChar(D: PChar): Char;
begin
  SecondChar := D[1];
end;

var
  Code: LongInt;
begin
  Code := 0;
  if Directive[0] = 'i' then
    Code := Code + 10;
  if SecondChar(Directive) = 'n' then
    Code := Code + 20;
  if Empty[0] = #0 then
    Code := Code + 4;
  if Directive[5] = #0 then
    Code := Code + 1;

  Halt(Code);
end.
