{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Kistochka shared-subset fixture: for, repeat/until and comparisons. }
program control_flow;

{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}{$H-}{$J-}

var
  Index, Total: LongInt;

begin
  Total := 0;
  for Index := 1 to 5 do
    Total := Total + Index;
  if Total <> 15 then
    Halt(1);

  Index := 5;
  repeat
    Index := Index - 1;
  until Index = 0;
  if Index <> 0 then
    Halt(2);
end.
