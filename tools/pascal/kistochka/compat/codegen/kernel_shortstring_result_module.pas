{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_shortstring_result_module;

uses
  kmod_icon_name_out;

procedure CheckName(Icon, ExpectedLength: LongInt);
var
  Name: ShortString;
  I: LongInt;
begin
  IconName(Icon, Name);
  if Length(Name) <> ExpectedLength then
    Halt(Icon + 1);
  Write(Length(Name), ':');
  for I := 1 to Length(Name) do
    Write(Ord(Name[I]), ',');
  WriteLn;
end;

begin
  CheckName(0, 16);
  CheckName(1, 24);
  CheckName(2, 18);
  CheckName(3, 10);
  CheckName(4, 10);
  CheckName(5, 20);
  CheckName(6, 10);
  CheckName(7, 0);
  WriteLn('ShortString module output parameter: PASS');
end.
