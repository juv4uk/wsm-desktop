{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program refuse_public_name_default_abi;

{$mode fpc}{$CODEPAGE UTF8}

procedure ExportedRoutine(Value: LongInt); public name 'unsupported_default_abi';
begin
  if Value <> 0 then
    Halt(1);
end;

begin
  ExportedRoutine(0);
end.
