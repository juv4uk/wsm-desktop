{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program divide_by_zero;

{$mode fpc}{$CODEPAGE UTF8}{$H-}{$J-}

var
  Zero: LongInt;
begin
  Zero := 0;
  Halt(10 div Zero)
end.
