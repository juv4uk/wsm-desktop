{$codepage koi8-u}
{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program divide_by_zero;

{$mode objfpc}{$H-}{$J-}

var
  Zero: LongInt;
begin
  Zero := 0;
  Halt(10 div Zero)
end.
