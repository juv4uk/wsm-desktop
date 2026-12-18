{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вкладена функц╕я ма╓ власний результат-запис, але не повинна зм╕нити
  слот результату скалярно╖ функц╕╖-обв╕дно╖. FPC - еталон. }
{$mode objfpc}{$H-}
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

begin
  if Parent <> 51 then Halt(1);
end.
