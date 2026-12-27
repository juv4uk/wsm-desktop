{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_shortstring_result_module;

uses
  kmod_icon_name_out;

var
  Name: ShortString;

begin
  IconName(0, Name);
  if Name <> 'Командер' then
    Halt(1);
  IconName(1, Name);
  if Name <> 'Налаштування' then
    Halt(2);
  IconName(2, Name);
  if Name <> 'Диспетчер' then
    Halt(3);
  IconName(3, Name);
  if Name <> 'Зерно' then
    Halt(4);
  IconName(4, Name);
  if Name <> 'Щиток' then
    Halt(5);
  IconName(5, Name);
  if Name <> 'Інсталятор' then
    Halt(6);
  IconName(6, Name);
  if Name <> 'Вишня' then
    Halt(7);
  IconName(7, Name);
  if Length(Name) <> 0 then
    Halt(8);
  WriteLn('ShortString module output parameter: PASS');
end.
