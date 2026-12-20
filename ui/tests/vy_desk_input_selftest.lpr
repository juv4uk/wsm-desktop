{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перев╕ря╓ д╕ю розкладки клав╕атури через джерело Крони input.keyboard. }
program vy_desk_input_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  cwstring, SysUtils, vy_actions, vy_actions_system, vy_app, vy_cmd,
  vy_wm, vy_region, vy_desk_app, vy_layout;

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
  Result := False;
  for I := 0 to MenuTitles - 1 do
    if Wm.Apps[App].MenuName[I] = Title then
      Exit(True);
end;

function MenuCommand(const Caption: string): LongInt;
var
  M, I: LongInt;
begin
  Result := -100;
  for M := 0 to MenuTitles - 1 do
    for I := 0 to Wm.Apps[App].MenuCount[M] - 1 do
      if Wm.Apps[App].MenuItems[M, I].Text = Caption then
        Exit(Wm.Apps[App].MenuItems[M, I].Cmd);
end;

procedure DispatchLayout;
begin
  WmPostAppCmd(Wm, App, CmdAppBase + ActionIndex);
  AppDispatch(Wm, Damage);
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Checks := 0;
  Failures := 0;
  RgnClear(Damage);
  WmInit(Wm, 480, 270);
  LayoutCur := LayoutUs;

  App := DeskRegister(DeskHostCapability);
  Check('Ст╕л заре╓стровано', (App >= AppFirstUser) and
    (AppTitle(App) = DeskName));
  Check('ус╕ системн╕ та клав╕атурн╕ можливост╕ в одному застосунку',
    DeskActionCount = 3);

  ActionIndex := DeskActionIndex('keyboard.layout.next');
  Check('д╕ю розкладки знайдено', ActionIndex >= 0);
  Check('джерело д╕╖ - пристр╕й input.keyboard',
    AppActionAt(App, ActionIndex, Action) and
    (Action.Source.Kind = askDevice) and
    (Action.Source.Identifier = 'input.keyboard'));
  Check('п╕дпис ╕ група д╕╖',
    (Action.Caption = 'Наступна розкладка') and (Action.Group = 'input'));
  Check('д╕я доступна без штучно╖ причини',
    (Action.Availability = aaEnabled) and (Action.DisabledReason = ''));
  Check('д╕я доступна у контекстах столу й в╕кна',
    ActionHasContext(Action, acDesk) and ActionHasContext(Action, acWindow));

  AppBuildMenu(Wm, App);
  Check('пункт розкладки ма╓ власне меню',
    MenuHasTitle('Клав╕атура') and
    (MenuCommand('Наступна розкладка') =
      CmdAppBase + ActionIndex));
  Check('в╕дкриття Столу усп╕шне', AppOpen(Wm, App, Damage));

  Check('початкова розкладка ENG', LayoutCur = LayoutUs);
  DispatchLayout;
  Check('команда меню проходить Крону й перемика╓ на УКР',
    LayoutCur = LayoutUk);
  DispatchLayout;
  Check('повторна команда поверта╓ ENG',
    LayoutCur = LayoutUs);
  Check('пункт меню лиша╓ться доступним',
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
