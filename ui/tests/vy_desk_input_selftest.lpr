{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перевіряє дію розкладки клавіатури через джерело Крони input.keyboard. }
program vy_desk_input_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  vy_wm_types,
  cwstring, SysUtils, vy_actions, vy_actions_system, vy_app, vy_cmd,
  vy_wm, vy_region, vy_desk_app, vy_layout, vy_wm_menu, vy_wm_core;

var
  Wm: TWm;
  Damage: TRegion;
  App, ActionIndex, Checks, Failures: LongInt;
  Action: TActionSpec;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Checks);
  if not Condition then
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

function MenuHasTitle(const Title: string): Boolean;
var
  I: LongInt;
begin
  MenuHasTitle := False;
  for I := 0 to MenuTitles - 1 do
    if Wm.Apps[App].MenuName[I] = Title then
      begin MenuHasTitle := True; Exit; end;
end;

function MenuCommand(const Caption: string): LongInt;
var
  M, I: LongInt;
begin
  MenuCommand := -100;
  for M := 0 to MenuTitles - 1 do
    for I := 0 to Wm.Apps[App].MenuCount[M] - 1 do
      if Wm.Apps[App].MenuItems[M, I].Text = Caption then
        begin MenuCommand := Wm.Apps[App].MenuItems[M, I].Cmd; Exit; end;
end;

procedure DispatchLayout;
begin
  WmPostAppCmd(Wm, App, CmdAppBase + ActionIndex);
  AppDispatch(Wm, Damage);
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Checks := 0;
  Failures := 0;
  RgnClear(Damage);
  WmInit(Wm, 480, 270);
  LayoutCur := LayoutUs;

  App := DeskRegister(DeskHostCapability);
  Check('Стіл зареєстровано', (App >= AppFirstUser) and
    (AppTitle(App) = DeskName));
  Check('усі системні та клавіатурні можливості в одному застосунку',
    DeskActionCount = 3);

  ActionIndex := DeskActionIndex('keyboard.layout.next');
  Check('дію розкладки знайдено', ActionIndex >= 0);
  Check('джерело дії - пристрій input.keyboard',
    AppActionAt(App, ActionIndex, Action) and
    (Action.Source.Kind = askDevice) and
    (Action.Source.Identifier = 'input.keyboard'));
  Check('підпис і група дії',
    (Action.Caption = 'Наступна розкладка') and (Action.Group = 'input'));
  Check('дія доступна без штучної причини',
    (Action.Availability = aaEnabled) and (Action.DisabledReason = ''));
  Check('дія доступна у контекстах столу й вікна',
    ActionHasContext(Action, acDesk) and ActionHasContext(Action, acWindow));

  AppBuildMenu(Wm, App);
  Check('пункт розкладки має власне меню',
    MenuHasTitle('Клавіатура') and
    (MenuCommand('Наступна розкладка') =
      CmdAppBase + ActionIndex));
  Check('відкриття Столу успішне', AppOpen(Wm, App, Damage));

  Check('початкова розкладка ENG', LayoutCur = LayoutUs);
  DispatchLayout;
  Check('команда меню проходить Крону й перемикає на УКР',
    LayoutCur = LayoutUk);
  DispatchLayout;
  Check('повторна команда повертає ENG',
    LayoutCur = LayoutUs);
  Check('пункт меню лишається доступним',
    MenuCommand('Наступна розкладка') =
      CmdAppBase + ActionIndex);

  WriteLn('vy_desk_input_selftest: checks=', Checks,
    ' failures=', Failures);
  if Failures = 0 then
  begin
    WriteLn('VY_DESK_INPUT_SELFTEST_OK');
    Halt(0);
  end;
  Halt(1);
end.
