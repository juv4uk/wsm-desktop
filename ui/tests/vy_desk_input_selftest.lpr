{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перев╕ря╓ д╕ю розкладки клав╕атури через джерело Крони input.keyboard. }
program vy_desk_input_selftest;

{$mode objfpc}{$H+}{$codepage UTF8}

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
  Checks := 0;
  Failures := 0;
  RgnClear(Damage);
  WmInit(Wm, 480, 270);
  LayoutCur := LayoutUs;

  App := DeskRegister(DeskHostCapability);
  Check(#$F3#$D4#$A6#$CC' '#$DA#$C1#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$D7#$C1#$CE#$CF'', (App >= AppFirstUser) and
    (AppTitle(App) = DeskName));
  Check(#$D5#$D3#$A6' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$A6' '#$D4#$C1' '#$CB#$CC#$C1#$D7#$A6#$C1#$D4#$D5#$D2#$CE#$A6' '#$CD#$CF#$D6#$CC#$C9#$D7#$CF#$D3#$D4#$A6' '#$D7' '#$CF#$C4#$CE#$CF#$CD#$D5' '#$DA#$C1#$D3#$D4#$CF#$D3#$D5#$CE#$CB#$D5'',
    DeskActionCount = 3);

  ActionIndex := DeskActionIndex('keyboard.layout.next');
  Check(#$C4#$A6#$C0' '#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C9' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF'', ActionIndex >= 0);
  Check(#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$C4#$A6#$A7' - '#$D0#$D2#$C9#$D3#$D4#$D2#$A6#$CA' input.keyboard',
    AppActionAt(App, ActionIndex, Action) and
    (Action.Source.Kind = askDevice) and
    (Action.Source.Identifier = 'input.keyboard'));
  Check(#$D0#$A6#$C4#$D0#$C9#$D3' '#$A6' '#$C7#$D2#$D5#$D0#$C1' '#$C4#$A6#$A7'',
    (Action.Caption = #$EE#$C1#$D3#$D4#$D5#$D0#$CE#$C1' '#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1'') and (Action.Group = 'input'));
  Check(#$C4#$A6#$D1' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C1' '#$C2#$C5#$DA' '#$DB#$D4#$D5#$DE#$CE#$CF#$A7' '#$D0#$D2#$C9#$DE#$C9#$CE#$C9'',
    (Action.Availability = aaEnabled) and (Action.DisabledReason = ''));
  Check(#$C4#$A6#$D1' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C1' '#$D5' '#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4#$C1#$C8' '#$D3#$D4#$CF#$CC#$D5' '#$CA' '#$D7#$A6#$CB#$CE#$C1'',
    ActionHasContext(Action, acDesk) and ActionHasContext(Action, acWindow));

  AppBuildMenu(Wm, App);
  Check(#$D0#$D5#$CE#$CB#$D4' '#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C9' '#$CD#$C1#$A4' '#$D7#$CC#$C1#$D3#$CE#$C5' '#$CD#$C5#$CE#$C0'',
    MenuHasTitle(#$EB#$CC#$C1#$D7#$A6#$C1#$D4#$D5#$D2#$C1'') and
    (MenuCommand(#$EE#$C1#$D3#$D4#$D5#$D0#$CE#$C1' '#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1'') =
      CmdAppBase + ActionIndex));
  Check(#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$D4#$D1' '#$F3#$D4#$CF#$CC#$D5' '#$D5#$D3#$D0#$A6#$DB#$CE#$C5'', AppOpen(Wm, App, Damage));

  Check(#$D0#$CF#$DE#$C1#$D4#$CB#$CF#$D7#$C1' '#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1' ENG', LayoutCur = LayoutUs);
  DispatchLayout;
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$CD#$C5#$CE#$C0' '#$D0#$D2#$CF#$C8#$CF#$C4#$C9#$D4#$D8' '#$EB#$D2#$CF#$CE#$D5' '#$CA' '#$D0#$C5#$D2#$C5#$CD#$C9#$CB#$C1#$A4' '#$CE#$C1' '#$F5#$EB#$F2'',
    LayoutCur = LayoutUk);
  DispatchLayout;
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C1' '#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' ENG',
    LayoutCur = LayoutUs);
  Check(#$D0#$D5#$CE#$CB#$D4' '#$CD#$C5#$CE#$C0' '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CD'',
    MenuCommand(#$EE#$C1#$D3#$D4#$D5#$D0#$CE#$C1' '#$D2#$CF#$DA#$CB#$CC#$C1#$C4#$CB#$C1'') =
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
