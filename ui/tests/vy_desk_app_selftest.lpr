{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест застосунку столу: системні дії "Вимкнути" і "Перезавантажити"
  живуть у реєстрі програми, у хост-режимі лишаються в меню вимкненими
  з причиною, а з виконавцем живлення стають доступними й справді
  виконуються - викликають хук vy_os із тим самим наміром.
  Ім'я програми мусить збігатися з іменем файла - цього вимагає
  wsm_pascal_sources. }
program vy_desk_app_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}


uses
  cwstring, SysUtils, vy_actions, vy_actions_system, vy_app, vy_wm, vy_region,
  vy_os, vy_os_types, vy_desk_app;

var
  Wm: TWm;
  Dmg: TRegion;
  App, Fails, Checks: LongInt;
  Spec: TActionSpec;
  Has: Boolean;
  HookCalls: LongInt;
  HookReboot: Boolean;
  HookAnswer: Boolean;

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

{ Підроблений виконавець: рахує виклики й запам'ятовує, яку саме дію
  просили. Справжнього вимкнення тут немає й бути не може. }
function FakePower(Reboot: Boolean): Boolean;
begin
  Inc(HookCalls);
  HookReboot := Reboot;
  Result := HookAnswer;
end;

{ Cmd пункту меню за підписом; -100 означає "нема такого пункту". }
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

{ Натискає пункт меню так, як це робить людина, і доводить подію до кінця. }
procedure Fire(const Caption: string);
begin
  AppBuildMenu(Wm, App);
  WmPostAppCmd(Wm, App, MenuCmd(Caption));
  AppDispatch(Wm, Dmg);
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Fails := 0;
  Checks := 0;
  HookCalls := 0;
  HookReboot := False;
  HookAnswer := True;
  RgnClear(Dmg);
  WriteLn('== Стіл: системні дії ==');

  App := DeskRegister(DeskHostCapability);
  Check('застосунок столу зареєстровано', (App = AppFirstUser) and (AppCount = 1));
  Check('назва застосунку', AppTitle(App) = DeskName);
  Check('системні дії та дія клавіатури в реєстрі застосунку', DeskActionCount = 3);
  Check('виконавця живлення немає', not OsPowerAvailable);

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

  { Fail-closed: можливість без виконавця не робить дію доступною. }
  Check('застосування можливості без виконавця не відмовляє',
    DeskApplyCapability(PowerCapability(True, True)));
  DeskAction(SystemActionShutdown, Spec);
  Check('без виконавця "Вимкнути" лишається вимкненою',
    Spec.Availability = aaDisabled);
  Check('без виконавця причина - хост-режим',
    Spec.DisabledReason = ReasonHostMode);
  DeskAction(SystemActionReboot, Spec);
  Check('без виконавця "Перезавантажити" лишається вимкненою',
    Spec.Availability = aaDisabled);

  { Хост-режим не виконує нічого: навіть натиснутий пункт не кличе хук. }
  Check('намір не записано', DeskLastRequest = -1);
  Check('спроби виконання не було', DeskLastPower = osNotSupported);
  Check('хук не кликали', HookCalls = 0);

  { Виконавець з'явився: дії стають доступними й справді виконуються. }
  OsSetPowerHook(@FakePower);
  Check('виконавець живлення є', OsPowerAvailable);
  Check('можливість береться з виконавця',
    DeskLiveCapability.CanShutdown and DeskLiveCapability.CanReboot);
  Check('можливість застосовано', DeskApplyCapability(DeskLiveCapability));
  DeskAction(SystemActionShutdown, Spec);
  Check('з виконавцем "Вимкнути" доступна', Spec.Availability = aaEnabled);
  Check('доступна дія без причини', Spec.DisabledReason = '');
  DeskAction(SystemActionReboot, Spec);
  Check('з виконавцем "Перезавантажити" доступна', Spec.Availability = aaEnabled);

  AppBuildMenu(Wm, App);
  Check('пункт "Вимкнути" став дією',
    MenuCmd('Вимкнути') = CmdAppBase + DeskActionIndex(SystemActionShutdown));
  Check('пункт "Перезавантажити" став дією',
    MenuCmd('Перезавантажити') = CmdAppBase + DeskActionIndex(SystemActionReboot));

  Fire('Вимкнути');
  Check('натиснута дія фіксує намір',
    DeskLastRequest = DeskActionIndex(SystemActionShutdown));
  Check('вимкнення дійшло до виконавця', HookCalls = 1);
  Check('виконавця попросили вимкнути', not HookReboot);
  Check('команду видано', DeskLastPower = osOk);

  Fire('Перезавантажити');
  Check('перезавантаження дійшло до виконавця', HookCalls = 2);
  Check('виконавця попросили перезавантажити', HookReboot);
  Check('другу команду видано', DeskLastPower = osOk);

  { Відмова виконавця не приховується й не робить дію недоступною. }
  HookAnswer := False;
  Fire('Вимкнути');
  Check('відмову виконавця видно', DeskLastPower = osFailed);
  Check('відмова не зняла доступність', DeskAction(SystemActionShutdown, Spec) and
    (Spec.Availability = aaEnabled));
  HookAnswer := True;

  { Виконавець зник: дії знову недоступні, і нікого не кличуть. }
  OsSetPowerHook(nil);
  Check('виконавця живлення знову немає', not OsPowerAvailable);
  Check('повернення в хост-режим', DeskApplyCapability(DeskLiveCapability));
  DeskAction(SystemActionShutdown, Spec);
  Check('знову недоступна', Spec.Availability = aaDisabled);
  Check('знову з причиною хост-режиму', Spec.DisabledReason = ReasonHostMode);
  AppBuildMenu(Wm, App);
  Check('пункт знову вимкнений, але на місці', MenuCmd('Вимкнути') = MiDisabled);
  Check('хук після зняття не кликали', HookCalls = 3);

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
