{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program divide_by_zero;

{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}{$H-}{$J-}

var
  Zero: LongInt;
begin
  Zero := 0;
  Halt(10 div Zero)
end.
