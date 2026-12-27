{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_pchar_result_module;

uses
  kmod_icon_name_ptr;

var
  Icon: LongInt;

begin
  for Icon := 0 to 7 do
    WriteLn(IconName(Icon));
end.
