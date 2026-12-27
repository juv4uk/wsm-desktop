{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
unit kmod_icon_name_ptr;

interface

function IconName(Icon: LongInt): PChar;

implementation

function IconName(Icon: LongInt): PChar;
begin
  IconName := '';
  if Icon = 0 then
    IconName := 'Командер'
  else if Icon = 1 then
    IconName := 'Налаштування'
  else if Icon = 2 then
    IconName := 'Диспетчер'
  else if Icon = 3 then
    IconName := 'Зерно'
  else if Icon = 4 then
    IconName := 'Щиток'
  else if Icon = 5 then
    IconName := 'Інсталятор'
  else if Icon = 6 then
    IconName := 'Вишня';
end.

