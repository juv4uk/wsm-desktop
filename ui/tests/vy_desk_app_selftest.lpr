{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест застосунку столу: системні дії «Вимкнути» і «Перезавантажити»
  живуть у реєстрі програми, у хост-режимі лишаються в меню вимкненими
  з причиною, а з можливістю живлення стають доступними.
  Ім'я програми мусить збігатися з іменем файла — цього вимагає
  wsm_pascal_sources. }
program vy_desk_app_selftest;

{$mode objfpc}{$H+}
{$codepage UTF8}

uses
  cwstring, SysUtils, vy_actions, vy_actions_system, vy_app, vy_wm, vy_region,
  vy_frame, vy_scene, vy_desk_app;

var
  Wm: TWm;
  Dmg: TRegion;
  App, Fails, Checks: LongInt;
  F: TFrame;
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

{ Cmd пункту меню за підписом; -100 означає «нема такого пункту». }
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

function LaunchMenuCmd(const Text: string): LongInt;
var
  M, I: LongInt;
begin
  Result := -100;
  { Глобальне меню столу — системна програма 0. }
  for M := 0 to MenuTitles - 1 do
    for I := 0 to Wm.Apps[0].MenuCount[M] - 1 do
      if Wm.Apps[0].MenuItems[M, I].Text = Text then
        Exit(Wm.Apps[0].MenuItems[M, I].Cmd);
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
  Fails := 0;
  Checks := 0;
  RgnClear(Dmg);
  WriteLn('== Стіл: системні дії ==');

  { Перевіряємо саме глобальний шлях: BuildStartDesktop викликає
    ProgramsRegister і формує меню запуску з усіх зареєстрованих програм. }
  BuildStartDesktop(Wm, F);
  Check('«Стіл» зареєстровано під час побудови глобального меню',
    DeskApp = AppFirstUser + 1);
  Check('глобальне меню містить пункт «Стіл...»',
    LaunchMenuCmd('Стіл...') = CmdLaunch + 1);

  App := DeskRegister(DeskHostCapability);
  Check('застосунок столу зареєстровано',
    (App = AppFirstUser + 1) and (AppCount = 2));
  Check('назва застосунку', AppTitle(App) = DeskName);
  Check('обидві дії в реєстрі застосунку', DeskActionCount = 2);

  Has := DeskAction(SystemActionShutdown, Spec);
  Check('«Вимкнути» знайдено', Has);
  Check('ідентифікатор «Вимкнути»', Spec.Identifier = SystemActionShutdown);
  Check('підпис «Вимкнути»', Spec.Caption = 'Вимкнути');
  Check('у хост-режимі «Вимкнути» недоступна', Spec.Availability = aaDisabled);
  Check('причина хост-режиму', Spec.DisabledReason = ReasonHostMode);
  Check('група system', Spec.Group = 'system');
  Check('контексти: стіл і вікно',
    ActionHasContext(Spec, acDesk) and ActionHasContext(Spec, acWindow));
  Check('системна дія без клавіші', not Spec.Shortcut.Present);

  Has := DeskAction(SystemActionReboot, Spec);
  Check('«Перезавантажити» знайдено', Has);
  Check('ідентифікатор «Перезавантажити»', Spec.Identifier = SystemActionReboot);
  Check('підпис «Перезавантажити»', Spec.Caption = 'Перезавантажити');
  Check('у хост-режимі «Перезавантажити» недоступна', Spec.Availability = aaDisabled);
  Check('та сама причина хост-режиму', Spec.DisabledReason = ReasonHostMode);

  { Вимкнена дія не зникає з меню: людина бачить її й розуміє, чому вона сіра. }
  AppBuildMenu(Wm, App);
  Check('заголовок меню «Система»', HasMenuTitle(DeskMenu));
  Check('«Вимкнути» є в меню', MenuCmd('Вимкнути') = MiDisabled);
  Check('«Перезавантажити» є в меню', MenuCmd('Перезавантажити') = MiDisabled);

  Check('можливість живлення застосовано',
    DeskApplyCapability(PowerCapability(True, True)));
  DeskAction(SystemActionShutdown, Spec);
  Check('з ядром «Вимкнути» доступна', Spec.Availability = aaEnabled);
  Check('доступна дія без причини', Spec.DisabledReason = '');
  DeskAction(SystemActionReboot, Spec);
  Check('з ядром «Перезавантажити» доступна', Spec.Availability = aaEnabled);

  AppBuildMenu(Wm, App);
  Check('пункт «Вимкнути» став дією',
    MenuCmd('Вимкнути') = CmdAppBase + DeskActionIndex(SystemActionShutdown));
  Check('пункт «Перезавантажити» став дією',
    MenuCmd('Перезавантажити') = CmdAppBase + DeskActionIndex(SystemActionReboot));

  WmPostAppCmd(Wm, App, CmdAppBase + DeskActionIndex(SystemActionShutdown));
  AppDispatch(Wm, Dmg);
  Check('натиснута дія фіксує намір',
    DeskLastRequest = DeskActionIndex(SystemActionShutdown));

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
