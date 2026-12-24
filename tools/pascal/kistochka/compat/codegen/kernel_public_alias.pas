{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ [public, alias: 'sym'] на звичайній підпрограмі: друге ім'я символом для
  лінкера. FPC приймає таку форму без cdecl/assembler, тож Кісточка теж. }
program kernel_public_alias;

{$mode fpc}{$CODEPAGE UTF8}

procedure ExportedAlias(Value: LongInt); [public, alias: 'kistochka_alias_target'];
begin
  if Value <> 3 then
    Halt(5);
  WriteLn('alias=', Value);
end;

begin
  ExportedAlias(3);
end.
