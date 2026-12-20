{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}{$H-}
program repeat_loops;
var
  I, Sum: LongInt;
begin
  Sum := 0; I := 0;
  repeat
    I := I + 1;
    Sum := Sum + I;
  until I >= 10;
  repeat
    Sum := Sum + 1;
  until True;
  I := 0;
  repeat
    I := I + 2;
    if I = 6 then Sum := Sum + 100;
  until (I > 8) or (Sum > 1000);
  Halt(Sum);
end.
