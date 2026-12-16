{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Інтеграційний самотест адаптера системних дій у глобальне меню. }
program vy_actions_menu_selftest;

{$mode objfpc}{$H+}
{$codepage UTF8}

uses
  SysUtils, vy_wm, vy_actions, vy_actions_system, vy_actions_menu;

var
  Wm: TWm;
  Capability: TPowerCapability;
  Error: TActionError;
  Checks, Failures, I, OriginalCount: LongInt;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Checks);
  if Condition then
    WriteLn('PASS ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

begin
  Checks := 0;
  Failures := 0;

  WmInit(Wm, 640, 360);
  WmAppSetName(Wm, 0, 'Стіл');
  WmAppSetMenuName(Wm, 0, 0, 'Файл');
  WmAppAddItem(Wm, 0, 0, 'Вийти', '', 5);
  Capability.CanShutdown := False;
  Capability.CanReboot := False;

  Check('host power actions enter the global file menu',
    AppendSystemPowerActions(Wm, 0, Capability, Error));
  Check('system menu has exit, separator and two power actions',
    Wm.Apps[0].MenuCount[0] = 4);
  Check('reboot action is visible but disabled',
    (Wm.Apps[0].MenuItems[0, 2].Text = 'Перезавантажити') and
    (Wm.Apps[0].MenuItems[0, 2].Cmd = MiDisabled));
  Check('shutdown action is visible but disabled',
    (Wm.Apps[0].MenuItems[0, 3].Text = 'Вимкнути') and
    (Wm.Apps[0].MenuItems[0, 3].Cmd = MiDisabled));
  Check('disabled reason survives as a concise menu hint',
    (Wm.Apps[0].MenuItems[0, 2].Hint = 'Немає ядра') and
    (Wm.Apps[0].MenuItems[0, 3].Hint = 'Потрібне ядро'));

  WmInit(Wm, 640, 360);
  WmAppSetName(Wm, 0, 'Повне меню');
  WmAppSetMenuName(Wm, 0, 0, 'Файл');
  for I := 0 to MenuItemMax - 1 do
    WmAppAddItem(Wm, 0, 0, 'Пункт', '', MiDisabled);
  OriginalCount := Wm.Apps[0].MenuCount[0];
  Check('capacity overflow is rejected',
    not AppendSystemPowerActions(Wm, 0, Capability, Error));
  Check('capacity refusal leaves the menu unchanged',
    (Error <> '') and (Wm.Apps[0].MenuCount[0] = OriginalCount));

  WmInit(Wm, 640, 360);
  WmAppSetName(Wm, 0, 'Без backend');
  WmAppSetMenuName(Wm, 0, 0, 'Файл');
  Capability.CanShutdown := True;
  Capability.CanReboot := False;
  Check('an unimplemented enabled capability is rejected',
    not AppendSystemPowerActions(Wm, 0, Capability, Error));
  Check('backend refusal does not insert a partial menu',
    (Error <> '') and (Wm.Apps[0].MenuCount[0] = 0));

  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
    Halt(1);
end.
