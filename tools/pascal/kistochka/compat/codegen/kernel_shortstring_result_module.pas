{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_shortstring_result_module;

uses
  kmod_icon_name_out;

var
  Name: ShortString;
  Icon, I: LongInt;

begin
  for Icon := 0 to 7 do
  begin
    IconName(Icon, Name);
    Write('icon=', Icon, ' length=', Length(Name), ' bytes=');
    for I := 1 to Length(Name) do
      Write(Ord(Name[I]), ' ');
    WriteLn;
  end;
end.
