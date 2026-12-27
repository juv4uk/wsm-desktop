{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ У чистому {$mode fpc} параметр out не є частиною профілю без modeswitch.
  У системному джерелі використовуємо var; ця фікстура має бути відхилена
  і самим FPC, і backend-ом Кісточки. }
program refuse_fpc_out_without_switch;

{$mode fpc}{$CODEPAGE UTF8}{$H-}

procedure ReadValue(out Value: LongInt);
begin
  Value := 7;
end;

var
  Value: LongInt;

begin
  Value := 0;
  ReadValue(Value);
  WriteLn(Value);
end.
