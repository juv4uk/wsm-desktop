{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Стал╕ масиви: глобальний ╕ локальний, ц╕л╕, Char, PChar, д╕апазон. }
{$mode objfpc}{$H-}
{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
{$J-}
program kernel_constarray;
const
  Primes: array[0..4] of LongInt = (2, 3, 5, 7, 11);
  Names: array[1..3] of PChar = ('one', 'two', 'three');
  ShortNames: array[0..1] of PChar = ('x', 'yz');
  Letters: array[0..2] of Char = ('x', 'y', 'z');
  Bytes: array[0..3] of Byte = (10, 20, 30, 250);

function LocalSum: LongInt;
const
  Steps: array[0..2] of LongInt = (100, 200, 300);
var
  I, S: LongInt;
begin
  S := 0;
  for I := 0 to 2 do
    S := S + Steps[I];
  Result := S;
end;

var
  I, Total: LongInt;
begin
  Total := 0;
  for I := 0 to 4 do
    Total := Total + Primes[I];
  if Total <> 28 then Halt(1);
  if Names[2][0] <> 't' then Halt(2);
  if Names[3][4] <> 'e' then Halt(3);
  if ShortNames[0][0] <> 'x' then Halt(8);
  if ShortNames[1][1] <> 'z' then Halt(9);
  if Letters[1] <> 'y' then Halt(4);
  if Bytes[3] <> 250 then Halt(5);
  if LocalSum <> 600 then Halt(6);
  if LocalSum <> 600 then Halt(7);
  Halt(40);
end.
