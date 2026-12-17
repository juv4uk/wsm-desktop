{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Kistochka shared-subset fixture: variables with an initial value. }
program initialized_variables;
{$mode objfpc}{$H-}{$J-}
var
  GlobalCounter: LongInt = 7;
function LocalValue: LongInt;
var
  LocalCounter: LongInt = 5;
begin
  LocalCounter := LocalCounter + 1;
  LocalValue := LocalCounter;
end;
begin
  if GlobalCounter <> 7 then Halt(1);
  if LocalValue <> 6 then Halt(2);
end.
