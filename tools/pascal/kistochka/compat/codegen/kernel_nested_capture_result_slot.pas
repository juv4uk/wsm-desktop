{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE KOI8-U}{$ENDIF}{$H-}
program kernel_nested_capture_result_slot;

type
  TPayload = record
    Value: LongInt;
  end;

function Parent: LongInt;
var
  Data: TPayload;

  function Child: TPayload;
  begin
    Child.Value := 9;
  end;

begin
  Data := Child;
  Parent := 42 + Data.Value;
end;

function Caller: LongInt;
var
  Marker: LongInt;
begin
  Marker := 40;
  Caller := Parent;
  Marker := Marker + 2;
  if Marker <> 42 then
    Caller := 1
  else
    Caller := Caller + Marker;
end;

begin
  if Caller <> 93 then Halt(1);
end.
