{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program kernel_const_pchar;

{ Типізована стала-вказівник: `const D: PChar = '...'`. Саме так у
  лексері Кісточки оголошено директиви ({$asmmode intel} тощо). }

{$mode fpc}{$CODEPAGE UTF8}{$H-}{$J-}

const
  Directive: PChar = 'intel';
  Empty: PChar = '';
  Greeting: PChar = #208#159#209#128#208#184#208#178#209#150#209#130;

function SecondChar(D: PChar): Char;
begin
  SecondChar := D[1];
end;

var
  Code: LongInt;
begin
  Code := 0;
  if Greeting[0] <> #208 then Halt(1);
  if Greeting[1] <> #159 then Halt(2);
  if Greeting[2] <> #209 then Halt(3);
  if Greeting[3] <> #128 then Halt(4);
  if Greeting[4] <> #208 then Halt(5);
  if Greeting[5] <> #184 then Halt(6);
  if Greeting[6] <> #208 then Halt(7);
  if Greeting[7] <> #178 then Halt(8);
  if Greeting[8] <> #209 then Halt(9);
  if Greeting[9] <> #150 then Halt(10);
  if Greeting[10] <> #209 then Halt(11);
  if Greeting[11] <> #130 then Halt(12);
  if Greeting[12] <> #0 then Halt(13);

  if Directive[0] = 'i' then
    Code := Code + 10;
  if SecondChar(Directive) = 'n' then
    Code := Code + 20;
  if Empty[0] = #0 then
    Code := Code + 4;
  if Directive[5] = #0 then
    Code := Code + 1;

  WriteLn(Greeting);
  Halt(Code);
end.
