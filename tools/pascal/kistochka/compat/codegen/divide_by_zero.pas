{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program divide_by_zero;

{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}{$H-}{$J-}

var
  Zero: LongInt;
begin
  Zero := 0;
  Halt(10 div Zero)
end.
