{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест переваги системних сполучень (#1699). }
program vy_app_system_shortcut_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  vy_wm_types,
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_actions, vy_cells, vy_region, vy_events, vy_wm, vy_cmd,
  vy_core, vy_app;

const
  KeyF10 = 68;
  KeyF12 = 70;
  ModsAlt = 4;

var
  Failures: LongInt;
  AdoptApp, ExecutorCalls, HandlerCalls, LastApp, LastCmd: LongInt;
  AdoptSource: TActionSource;
  AdoptSpec: TActionSpec;
  Wm: TWm;
  Reg: TCmdRegistry;
  Damage: TRegion;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

procedure BlankDraw(var G: TCellGrid); begin end;

function ExecuteAdoptSource(OwnerContext, ActionIndex: LongInt): Boolean;
begin
  Inc(ExecutorCalls);
  Result := OwnerContext = AdoptApp;
end;

procedure HandleAdoptCommand(var WindowManager: TWm; App, Cmd: LongInt;
  var Changed: TRegion);
begin
  Inc(HandlerCalls);
  LastApp := App;
  LastCmd := Cmd;
end;

var
  Desk, Other, P, I: LongInt;
  Spec, Found: TActionSpec;
  Err: TActionError;
begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Failures := 0;

  Desk := AppDefine('Стіл', 4, 2, @BlankDraw);
  Other := AppDefine('Інша', 4, 2, @BlankDraw);

  { Системна дія зі сполученням Alt+F10. }
  FillChar(Spec, SizeOf(Spec), 0);
  Spec.Identifier := 'system.shutdown';
  Spec.Caption := 'Вимкнути';
  Spec.Shortcut.Present := True;
  Spec.Shortcut.Key := KeyF10;
  Spec.Shortcut.Modifiers := ModsAlt;
  Spec.Availability := aaEnabled;
  Spec.Group := 'system';
  Spec.Contexts := [acDesk];
  Check(AppActionRegister(Desk, Spec, Err), 'системну клавішу зареєстровано у Кроні');

  { Спільний реєстр відхиляє повторне сполучення з іншого джерела. }
  FillChar(Spec, SizeOf(Spec), 0);
  Spec.Identifier := 'other.thing';
  Spec.Caption := 'Щось';
  Spec.Shortcut.Present := True;
  Spec.Shortcut.Key := KeyF10;
  Spec.Shortcut.Modifiers := ModsAlt;
  Spec.Availability := aaEnabled;
  Spec.Group := 'other';
  Spec.Contexts := [acDesk];
  Check(not AppActionRegister(Other, Spec, Err),
    'Крона відхиляє повторне сполучення між програмами');

  { Інша програма має власну комбінацію, яка не є системною. }
  Spec.Identifier := 'other.thing';
  Spec.Shortcut.Key := KeyF10 + 1;
  Check(AppActionRegister(Other, Spec, Err),
    'інше сполучення іншої програми реєструється у Кроні');

  { 1. Системне сполучення знаходиться. }
  P := AppSystemShortcut(KeyF10, ModsAlt, I);
  Check(P = Desk, 'системна дія знайдена у програмі Стіл');
  Check(AppActionAt(Desk, I, Found) and
    (Found.Identifier = 'system.shutdown'),
    'і це саме вимкнення');

  { 2. Чуже сполучення не видається за системне. }
  P := AppSystemShortcut(KeyF10, 0, I);
  Check(P < 0, 'та сама клавіша без Alt - не системна');

  { 3. Невідома клавіша - нічого. }
  P := AppSystemShortcut(KeyF10 + 1, ModsAlt, I);
  Check(P < 0, 'невідома клавіша -> -1');

  { 4. Системне вікно AppAdopt також шукається й виконується Кроною. }
  AdoptApp := AppAdopt('Тестове вікно', 0, 9);
  Check(AdoptApp = 0, 'системне вікно зареєстровано в AppAdopt');
  Check(ActionSourceCreate(askDevice, 'test-device', AdoptSource, Err),
    'джерело пристрою створено');
  AdoptSpec := Default(TActionSpec);
  AdoptSpec.Identifier := 'system.device-test';
  AdoptSpec.Caption := 'Перевірити пристрій';
  AdoptSpec.Shortcut.Present := True;
  AdoptSpec.Shortcut.Key := KeyF12;
  AdoptSpec.Shortcut.Modifiers := ModsAlt;
  AdoptSpec.Availability := aaEnabled;
  AdoptSpec.Group := 'system';
  AdoptSpec.Contexts := [acDesk, acWindow];
  ExecutorCalls := 0;
  HandlerCalls := 0;
  Check(AppKronaConnectSource(AdoptSource, [AdoptSpec], AdoptApp,
    @ExecuteAdoptSource, Err), 'джерело й дія атомарно під''єднані до Крони');
  Check(AppAddSource(AdoptApp, AdoptSource),
    'зовнішнє джерело додано до проєкції системного вікна');
  Check(AppActionBind(AdoptApp, 'system.device-test', 'Система', nil),
    'дію пристрою прив''язано до меню без другого опису');
  AppOnCommand(AdoptApp, @HandleAdoptCommand);
  P := AppSystemShortcut(KeyF12, ModsAlt, I);
  Check((P = AdoptApp) and (I = 0),
    'системне сполучення знаходиться в системному слоті AppAdopt');
  WmInit(Wm, 640, 480);
  RegInit(Reg);
  RegisterStandard(Reg);
  Damage := nil;
  CoreHandle(Wm, Reg, MakeKey(KeyF12, ModsAlt), Damage);
  Check((ExecutorCalls = 1) and (HandlerCalls = 1),
    'CoreHandle передав системну клавішу до виконавця Крони');
  Check((ExecutorCalls = 1) and (HandlerCalls = 1) and
    (LastApp = AdoptApp) and (LastCmd >= CmdAppBase),
    'виконавець Крони й обробник AppAdopt викликані рівно один раз');
  Check(AppDispatchCommand(Wm, AdoptApp, LastCmd, Damage),
    'команда з меню проходить тим самим диспетчером');
  Check((ExecutorCalls = 2) and (HandlerCalls = 2),
    'меню й клавіатура викликають один обробник AppAdopt');
  Check(not AppDispatchCommand(Wm, AdoptApp, LastCmd + 1, Damage),
    'невідома команда має перейти до звичайного маршруту дії');
  Check((ExecutorCalls = 2) and (HandlerCalls = 2),
    'невідома команда не запускає джерело Крони чи обробник');
  Check(AppKronaSetActionState(AdoptSource, 'system.device-test',
    aaDisabled, 'Пристрій недоступний', False, Err),
    'недоступність системної дії оновлена через Крону');
  Check(AppDispatchCommand(Wm, AdoptApp, LastCmd, Damage),
    'вимкнена команда з меню також споживається без виконання');
  Check(AppHandleSystemShortcut(Wm, KeyF12, ModsAlt, Damage),
    'вимкнене системне сполучення не передається іншому вікну');
  Check((ExecutorCalls = 2) and (HandlerCalls = 2),
    'Крона не запускає вимкнений пристрій або його обробник');

  WriteLn('vy_app_system_shortcut selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
