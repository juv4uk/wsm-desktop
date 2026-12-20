{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест переваги системних сполучень (#1699). }
program vy_app_system_shortcut_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Failures := 0;

  Desk := AppDefine('Ст╕л', 4, 2, @BlankDraw);
  Other := AppDefine('╤нша', 4, 2, @BlankDraw);

  { Системна д╕я з╕ сполученням Alt+F10. }
  FillChar(Spec, SizeOf(Spec), 0);
  Spec.Identifier := 'system.shutdown';
  Spec.Caption := 'Вимкнути';
  Spec.Shortcut.Present := True;
  Spec.Shortcut.Key := KeyF10;
  Spec.Shortcut.Modifiers := ModsAlt;
  Spec.Availability := aaEnabled;
  Spec.Group := 'system';
  Spec.Contexts := [acDesk];
  Check(AppActionRegister(Desk, Spec, Err), 'системну клав╕шу заре╓стровано у Крон╕');

  { Сп╕льний ре╓стр в╕дхиля╓ повторне сполучення з ╕ншого джерела. }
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
    'Крона в╕дхиля╓ повторне сполучення м╕ж програмами');

  { ╤нша програма ма╓ власну комб╕нац╕ю, яка не ╓ системною. }
  Spec.Identifier := 'other.thing';
  Spec.Shortcut.Key := KeyF10 + 1;
  Check(AppActionRegister(Other, Spec, Err),
    '╕нше сполучення ╕ншо╖ програми ре╓стру╓ться у Крон╕');

  { 1. Системне сполучення знаходиться. }
  P := AppSystemShortcut(KeyF10, ModsAlt, I);
  Check(P = Desk, 'системна д╕я знайдена у програм╕ Ст╕л');
  Check(AppActionAt(Desk, I, Found) and
    (Found.Identifier = 'system.shutdown'),
    '╕ це саме вимкнення');

  { 2. Чуже сполучення не вида╓ться за системне. }
  P := AppSystemShortcut(KeyF10, 0, I);
  Check(P < 0, 'та сама клав╕ша без Alt - не системна');

  { 3. Нев╕дома клав╕ша - н╕чого. }
  P := AppSystemShortcut(KeyF10 + 1, ModsAlt, I);
  Check(P < 0, 'нев╕дома клав╕ша -> -1');

  { 4. Системне в╕кно AppAdopt також шука╓ться й викону╓ться Кроною. }
  AdoptApp := AppAdopt('Тестове в╕кно', 0, 9);
  Check(AdoptApp = 0, 'системне в╕кно заре╓стровано в AppAdopt');
  Check(ActionSourceCreate(askDevice, 'test-device', AdoptSource, Err),
    'джерело пристрою створено');
  AdoptSpec := Default(TActionSpec);
  AdoptSpec.Identifier := 'system.device-test';
  AdoptSpec.Caption := 'Перев╕рити пристр╕й';
  AdoptSpec.Shortcut.Present := True;
  AdoptSpec.Shortcut.Key := KeyF12;
  AdoptSpec.Shortcut.Modifiers := ModsAlt;
  AdoptSpec.Availability := aaEnabled;
  AdoptSpec.Group := 'system';
  AdoptSpec.Contexts := [acDesk, acWindow];
  ExecutorCalls := 0;
  HandlerCalls := 0;
  Check(AppKronaConnectSource(AdoptSource, [AdoptSpec], AdoptApp,
    @ExecuteAdoptSource, Err), 'джерело й д╕я атомарно п╕д''╓днан╕ до Крони');
  Check(AppAddSource(AdoptApp, AdoptSource),
    'зовн╕шн╓ джерело додано до про╓кц╕╖ системного в╕кна');
  Check(AppActionBind(AdoptApp, 'system.device-test', 'Система', nil),
    'д╕ю пристрою прив''язано до меню без другого опису');
  AppOnCommand(AdoptApp, @HandleAdoptCommand);
  P := AppSystemShortcut(KeyF12, ModsAlt, I);
  Check((P = AdoptApp) and (I = 0),
    'системне сполучення знаходиться в системному слот╕ AppAdopt');
  WmInit(Wm, 640, 480);
  RegInit(Reg);
  RegisterStandard(Reg);
  Damage := nil;
  CoreHandle(Wm, Reg, MakeKey(KeyF12, ModsAlt), Damage);
  Check((ExecutorCalls = 1) and (HandlerCalls = 1),
    'CoreHandle передав системну клав╕шу до виконавця Крони');
  Check((ExecutorCalls = 1) and (HandlerCalls = 1) and
    (LastApp = AdoptApp) and (LastCmd >= CmdAppBase),
    'виконавець Крони й обробник AppAdopt викликан╕ р╕вно один раз');
  Check(AppDispatchCommand(Wm, AdoptApp, LastCmd, Damage),
    'команда з меню проходить тим самим диспетчером');
  Check((ExecutorCalls = 2) and (HandlerCalls = 2),
    'меню й клав╕атура викликають один обробник AppAdopt');
  Check(not AppDispatchCommand(Wm, AdoptApp, LastCmd + 1, Damage),
    'нев╕дома команда ма╓ перейти до звичайного маршруту д╕╖');
  Check((ExecutorCalls = 2) and (HandlerCalls = 2),
    'нев╕дома команда не запуска╓ джерело Крони чи обробник');
  Check(AppKronaSetActionState(AdoptSource, 'system.device-test',
    aaDisabled, 'Пристр╕й недоступний', False, Err),
    'недоступн╕сть системно╖ д╕╖ оновлена через Крону');
  Check(AppDispatchCommand(Wm, AdoptApp, LastCmd, Damage),
    'вимкнена команда з меню також спожива╓ться без виконання');
  Check(AppHandleSystemShortcut(Wm, KeyF12, ModsAlt, Damage),
    'вимкнене системне сполучення не переда╓ться ╕ншому в╕кну');
  Check((ExecutorCalls = 2) and (HandlerCalls = 2),
    'Крона не запуска╓ вимкнений пристр╕й або його обробник');

  WriteLn('vy_app_system_shortcut selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
