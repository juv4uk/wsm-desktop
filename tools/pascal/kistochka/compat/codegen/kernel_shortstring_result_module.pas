{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_shortstring_result_module;

uses
  kmod_icon_name;

var
  Name: ShortString;

begin
  Name := IconName(0);
  if Name <> ShortString('Командер') then
    Halt(1);
  Name := IconName(1);
  if Name <> ShortString('Налаштування') then
    Halt(2);
  Name := IconName(2);
  if Name <> ShortString('Диспетчер') then
    Halt(3);
  Name := IconName(3);
  if Name <> ShortString('Зерно') then
    Halt(4);
  Name := IconName(4);
  if Name <> ShortString('Щиток') then
    Halt(5);
  Name := IconName(5);
  if Name <> ShortString('Інсталятор') then
    Halt(6);
  Name := IconName(6);
  if Name <> ShortString('Вишня') then
    Halt(7);
  Name := IconName(7);
  if Length(Name) <> 0 then
    Halt(8);
  WriteLn('ShortString unit result: PASS');
end.
