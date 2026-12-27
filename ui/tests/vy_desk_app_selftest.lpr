{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест застосунку столу: системні дії "Вимкнути" і "Перезавантажити"
  живуть у реєстрі програми, у хост-режимі лишаються в меню вимкненими
  з причиною, а з можливістю живлення стають доступними.
  Ім'я програми мусить збігатися з іменем файла - цього вимагає
  wsm_pascal_sources. }
program vy_desk_app_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}


uses
  vy_wm_types,
  cwstring, SysUtils, vy_actions, vy_actions_system, vy_app, vy_wm, vy_region,
  vy_desk_app, vy_os, vy_wm_menu;

var
  Wm: TWm;
  Dmg: TRegion;
  App, Fails, Checks: LongInt;
  Spec: TActionSpec;
  Has: Boolean;
  FakePowerCalls: LongInt;
  FakePowerAction: TOsPowerAction;
  FakePowerResult: Boolean;
  FakePowerMessage: string;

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

{ Cmd пункту меню за підписом; -100 означає "нема такого пункту". }
function MenuCmd(const Text: string): LongInt;
var
  M, I: LongInt;
begin
  MenuCmd := -100;
  for M := 0 to MenuTitles - 1 do
    for I := 0 to Wm.Apps[App].MenuCount[M] - 1 do
      if Wm.Apps[App].MenuItems[M, I].Text = Text then
        Exit(Wm.Apps[App].MenuItems[M, I].Cmd);
end;

function HasMenuTitle(const Title: string): Boolean;
var
  M: LongInt;
begin
  HasMenuTitle := False;
  for M := 0 to MenuTitles - 1 do
    if Wm.Apps[App].MenuName[M] = Title then
      Exit(True);
end;

function PowerCapability(Shutdown, Reboot: Boolean): TPowerCapability;
begin
  PowerCapability.CanShutdown := Shutdown;
  PowerCapability.CanReboot := Reboot;
end;

function OsCapability(Shutdown, Reboot: Boolean): TOsPowerCapability;
begin
  OsCapability.CanShutdown := Shutdown;
  OsCapability.CanReboot := Reboot;
end;

function FakePowerExecute(Action: TOsPowerAction; var Message: string): Boolean;
begin
  Inc(FakePowerCalls);
  FakePowerAction := Action;
  Message := FakePowerMessage;
  FakePowerExecute := FakePowerResult;
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Fails := 0;
  Checks := 0;
  FakePowerCalls := 0;
  FakePowerResult := True;
  FakePowerMessage := '';
  OsSetPowerHooks(OsCapability(False, False), nil);
  RgnClear(Dmg);
  WriteLn('== Стіл: системні дії ==');

  App := DeskRegister(DeskHostCapability);
  Check('застосунок столу зареєстровано', (App = AppFirstUser) and (AppCount = 1));
  Check('назва застосунку', AppTitle(App) = DeskName);
  Check('системні дії та дія клавіатури в реєстрі застосунку', DeskActionCount = 3);

  Has := DeskAction(SystemActionShutdown, Spec);
  Check('"Вимкнути" знайдено', Has);
  Check('ідентифікатор "Вимкнути"', Spec.Identifier = SystemActionShutdown);
  Check('підпис "Вимкнути"', Spec.Caption = 'Вимкнути');
  Check('у хост-режимі "Вимкнути" недоступна', Spec.Availability = aaDisabled);
  Check('причина хост-режиму', Spec.DisabledReason = ReasonHostMode);
  Check('група system', Spec.Group = 'system');
  Check('контексти: стіл і вікно',
    ActionHasContext(Spec, acDesk) and ActionHasContext(Spec, acWindow));
  Check('системна дія без клавіші', not Spec.Shortcut.Present);

  Has := DeskAction(SystemActionReboot, Spec);
  Check('"Перезавантажити" знайдено', Has);
  Check('ідентифікатор "Перезавантажити"', Spec.Identifier = SystemActionReboot);
  Check('підпис "Перезавантажити"', Spec.Caption = 'Перезавантажити');
  Check('у хост-режимі "Перезавантажити" недоступна', Spec.Availability = aaDisabled);
  Check('та сама причина хост-режиму', Spec.DisabledReason = ReasonHostMode);

  { Вимкнена дія не зникає з меню: людина бачить її й розуміє, чому вона сіра. }
  AppBuildMenu(Wm, App);
  Check('заголовок меню "Система"', HasMenuTitle(DeskMenu));
  Check('"Вимкнути" є в меню', MenuCmd('Вимкнути') = MiDisabled);
  Check('"Перезавантажити" є в меню', MenuCmd('Перезавантажити') = MiDisabled);

  FakePowerMessage := 'команду видано';
  OsSetPowerHooks(OsCapability(True, True), @FakePowerExecute);
  Check('можливість живлення застосовано',
    DeskApplyCapability(PowerCapability(True, True)));
  DeskAction(SystemActionShutdown, Spec);
  Check('з ядром "Вимкнути" доступна', Spec.Availability = aaEnabled);
  Check('доступна дія без причини', Spec.DisabledReason = '');
  DeskAction(SystemActionReboot, Spec);
  Check('з ядром "Перезавантажити" доступна', Spec.Availability = aaEnabled);

  AppBuildMenu(Wm, App);
  Check('пункт "Вимкнути" став дією',
    MenuCmd('Вимкнути') = CmdAppBase + DeskActionIndex(SystemActionShutdown));
  Check('пункт "Перезавантажити" став дією',
    MenuCmd('Перезавантажити') = CmdAppBase + DeskActionIndex(SystemActionReboot));

  WmPostAppCmd(Wm, App, CmdAppBase + DeskActionIndex(SystemActionShutdown));
  AppDispatch(Wm, Dmg);
  Check('натиснута дія фіксує намір',
    DeskLastRequest = DeskActionIndex(SystemActionShutdown));
  Check('виконано саме вимкнення',
    (FakePowerCalls = 1) and (FakePowerAction = osPowerShutdown));
  Check('повідомлення успіху збережене',
    DeskLastPowerMessage = FakePowerMessage);

  FakePowerResult := False;
  FakePowerMessage := 'відмовлено тестовим виконавцем';
  WmPostAppCmd(Wm, App, CmdAppBase + DeskActionIndex(SystemActionReboot));
  AppDispatch(Wm, Dmg);
  Check('відмова виконавця повертається', FakePowerCalls = 2);
  Check('виконано саме перезавантаження', FakePowerAction = osPowerReboot);
  Check('відмова не губить натиснуту дію',
    DeskLastRequest = DeskActionIndex(SystemActionReboot));
  Check('повідомлення відмови збережене',
    DeskLastPowerMessage = FakePowerMessage);

  OsSetPowerHooks(OsCapability(False, False), nil);
  Check('повернення в хост-режим',
    DeskApplyCapability(DeskHostCapability));
  DeskAction(SystemActionShutdown, Spec);
  Check('знову недоступна', Spec.Availability = aaDisabled);
  Check('знову з причиною хост-режиму', Spec.DisabledReason = ReasonHostMode);
  AppBuildMenu(Wm, App);
  Check('пункт знову вимкнений, але на місці', MenuCmd('Вимкнути') = MiDisabled);

  Check('повторна реєстрація нічого не додає',
    (DeskRegister(DeskHostCapability) = App) and (AppCount = 1));

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Fails]));
  if Fails > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
