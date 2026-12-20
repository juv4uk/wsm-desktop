{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Kistochka shared-subset fixture: integer arithmetic and conditional. }
program integer_arithmetic;

{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}{$H-}{$J-}

var
  LeftValue, RightValue, Total: LongInt;

begin
  LeftValue := 19;
  RightValue := 23;
  Total := LeftValue + RightValue;
  if Total <> 42 then
    Halt(1);
end.
