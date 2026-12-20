{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест застосунку столу: системн╕ д╕╖ "Вимкнути" ╕ "Перезавантажити"
  живуть у ре╓стр╕ програми, у хост-режим╕ лишаються в меню вимкненими
  з причиною, а з можлив╕стю живлення стають доступними.
  ╤м'я програми мусить зб╕гатися з ╕менем файла - цього вимага╓
  wsm_pascal_sources. }
program vy_desk_app_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}


uses
  cwstring, SysUtils, vy_actions, vy_actions_system, vy_app, vy_wm, vy_region,
  vy_desk_app;

var
  Wm: TWm;
  Dmg: TRegion;
  App, Fails, Checks: LongInt;
  Spec: TActionSpec;
  Has: Boolean;

procedure Check(const Name: string; Cond: Boolean);
begin
  Inc(Checks);
  if Cond then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name);
    Inc(Fails);
  end;
end;

{ Cmd пункту меню за п╕дписом; -100 означа╓ "нема такого пункту". }
function MenuCmd(const Text: string): LongInt;
var
  M, I: LongInt;
begin
  Result := -100;
  for M := 0 to MenuTitles - 1 do
    for I := 0 to Wm.Apps[App].MenuCount[M] - 1 do
      if Wm.Apps[App].MenuItems[M, I].Text = Text then
        Exit(Wm.Apps[App].MenuItems[M, I].Cmd);
end;

function HasMenuTitle(const Title: string): Boolean;
var
  M: LongInt;
begin
  Result := False;
  for M := 0 to MenuTitles - 1 do
    if Wm.Apps[App].MenuName[M] = Title then
      Exit(True);
end;

function PowerCapability(Shutdown, Reboot: Boolean): TPowerCapability;
begin
  Result.CanShutdown := Shutdown;
  Result.CanReboot := Reboot;
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Fails := 0;
  Checks := 0;
  RgnClear(Dmg);
  WriteLn('== Ст╕л: системн╕ д╕╖ ==');

  App := DeskRegister(DeskHostCapability);
  Check('застосунок столу заре╓стровано', (App = AppFirstUser) and (AppCount = 1));
  Check('назва застосунку', AppTitle(App) = DeskName);
  Check('системн╕ д╕╖ та д╕я клав╕атури в ре╓стр╕ застосунку', DeskActionCount = 3);

  Has := DeskAction(SystemActionShutdown, Spec);
  Check('"Вимкнути" знайдено', Has);
  Check('╕дентиф╕катор "Вимкнути"', Spec.Identifier = SystemActionShutdown);
  Check('п╕дпис "Вимкнути"', Spec.Caption = 'Вимкнути');
  Check('у хост-режим╕ "Вимкнути" недоступна', Spec.Availability = aaDisabled);
  Check('причина хост-режиму', Spec.DisabledReason = ReasonHostMode);
  Check('група system', Spec.Group = 'system');
  Check('контексти: ст╕л ╕ в╕кно',
    ActionHasContext(Spec, acDesk) and ActionHasContext(Spec, acWindow));
  Check('системна д╕я без клав╕ш╕', not Spec.Shortcut.Present);

  Has := DeskAction(SystemActionReboot, Spec);
  Check('"Перезавантажити" знайдено', Has);
  Check('╕дентиф╕катор "Перезавантажити"', Spec.Identifier = SystemActionReboot);
  Check('п╕дпис "Перезавантажити"', Spec.Caption = 'Перезавантажити');
  Check('у хост-режим╕ "Перезавантажити" недоступна', Spec.Availability = aaDisabled);
  Check('та сама причина хост-режиму', Spec.DisabledReason = ReasonHostMode);

  { Вимкнена д╕я не зника╓ з меню: людина бачить ╖╖ й розум╕╓, чому вона с╕ра. }
  AppBuildMenu(Wm, App);
  Check('заголовок меню "Система"', HasMenuTitle(DeskMenu));
  Check('"Вимкнути" ╓ в меню', MenuCmd('Вимкнути') = MiDisabled);
  Check('"Перезавантажити" ╓ в меню', MenuCmd('Перезавантажити') = MiDisabled);

  Check('можлив╕сть живлення застосовано',
    DeskApplyCapability(PowerCapability(True, True)));
  DeskAction(SystemActionShutdown, Spec);
  Check('з ядром "Вимкнути" доступна', Spec.Availability = aaEnabled);
  Check('доступна д╕я без причини', Spec.DisabledReason = '');
  DeskAction(SystemActionReboot, Spec);
  Check('з ядром "Перезавантажити" доступна', Spec.Availability = aaEnabled);

  AppBuildMenu(Wm, App);
  Check('пункт "Вимкнути" став д╕╓ю',
    MenuCmd('Вимкнути') = CmdAppBase + DeskActionIndex(SystemActionShutdown));
  Check('пункт "Перезавантажити" став д╕╓ю',
    MenuCmd('Перезавантажити') = CmdAppBase + DeskActionIndex(SystemActionReboot));

  WmPostAppCmd(Wm, App, CmdAppBase + DeskActionIndex(SystemActionShutdown));
  AppDispatch(Wm, Dmg);
  Check('натиснута д╕я ф╕ксу╓ нам╕р',
    DeskLastRequest = DeskActionIndex(SystemActionShutdown));

  Check('повернення в хост-режим',
    DeskApplyCapability(DeskHostCapability));
  DeskAction(SystemActionShutdown, Spec);
  Check('знову недоступна', Spec.Availability = aaDisabled);
  Check('знову з причиною хост-режиму', Spec.DisabledReason = ReasonHostMode);
  AppBuildMenu(Wm, App);
  Check('пункт знову вимкнений, але на м╕сц╕', MenuCmd('Вимкнути') = MiDisabled);

  Check('повторна ре╓страц╕я н╕чого не дода╓',
    (DeskRegister(DeskHostCapability) = App) and (AppCount = 1));

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Fails]));
  if Fails > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
