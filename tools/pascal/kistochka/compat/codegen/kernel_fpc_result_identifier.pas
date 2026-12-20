{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ In FPC mode Result is an ordinary variable, not an implicit result slot. }
program kernel_fpc_result_identifier;
{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}{$H-}{$J-}
function F: LongInt;
var
  Result: LongInt;
begin
  Result := 42;
  F := Result;
end;
begin
  if F <> 42 then
    Halt(1);
  Halt(0);
end.