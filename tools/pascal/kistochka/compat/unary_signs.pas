{$codepage koi8-u}
{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program unary_signs;

{$mode objfpc}{$H-}{$J-}

var
  A, B: LongInt;
begin
  A := -17 div -4 + +1;
  B := +A;
  if A <> 5 then Halt(1);
  if B <> 5 then Halt(2);
end.
