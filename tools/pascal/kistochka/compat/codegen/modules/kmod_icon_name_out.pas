{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
unit kmod_icon_name_out;

interface

procedure IconName(Icon: LongInt; var Name: ShortString);

implementation

procedure IconName(Icon: LongInt; var Name: ShortString);
begin
  Name := '';
  if Icon = 0 then
    Name := 'Командер'
  else if Icon = 1 then
    Name := 'Налаштування'
  else if Icon = 2 then
    Name := 'Диспетчер'
  else if Icon = 3 then
    Name := 'Зерно'
  else if Icon = 4 then
    Name := 'Щиток'
  else if Icon = 5 then
    Name := 'Інсталятор'
  else if Icon = 6 then
    Name := 'Вишня';
end;

end.
