{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Kistochka shared-subset fixture: typed function parameters and result. }
program routine_call;

{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}{$H-}{$J-}

function AddValues(LeftValue, RightValue: LongInt): LongInt;
begin
  AddValues := LeftValue + RightValue;
end;

begin
  if AddValues(19, 23) <> 42 then
    Halt(1);
end.
