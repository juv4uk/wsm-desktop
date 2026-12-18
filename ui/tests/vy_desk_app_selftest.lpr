{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест застосунку столу: системн╕ д╕╖ "Вимкнути" ╕ "Перезавантажити"
  живуть у ре╓стр╕ програми, у хост-режим╕ лишаються в меню вимкненими
  з причиною, а з можлив╕стю живлення стають доступними.
  ╤м'я програми мусить зб╕гатися з ╕менем файла - цього вимага╓
  wsm_pascal_sources. }
program vy_desk_app_selftest;

{$mode objfpc}{$H+}
{$codepage UTF8}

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
  Fails := 0;
  Checks := 0;
  RgnClear(Dmg);
  WriteLn('== '#$F3#$D4#$A6#$CC': '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$A6' '#$C4#$A6#$A7' ==');

  App := DeskRegister(DeskHostCapability);
  Check(#$DA#$C1#$D3#$D4#$CF#$D3#$D5#$CE#$CF#$CB' '#$D3#$D4#$CF#$CC#$D5' '#$DA#$C1#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$D7#$C1#$CE#$CF, (App = AppFirstUser) and (AppCount = 1));
  Check(#$CE#$C1#$DA#$D7#$C1' '#$DA#$C1#$D3#$D4#$CF#$D3#$D5#$CE#$CB#$D5, AppTitle(App) = DeskName);
  Check(#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$A6' '#$C4#$A6#$A7' '#$D4#$C1' '#$C4#$A6#$D1' '#$CB#$CC#$C1#$D7#$A6#$C1#$D4#$D5#$D2#$C9' '#$D7' '#$D2#$C5#$A4#$D3#$D4#$D2#$A6' '#$DA#$C1#$D3#$D4#$CF#$D3#$D5#$CE#$CB#$D5, DeskActionCount = 3);

  Has := DeskAction(SystemActionShutdown, Spec);
  Check(#$22#$F7#$C9#$CD#$CB#$CE#$D5#$D4#$C9#$22' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF, Has);
  Check(#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$22#$F7#$C9#$CD#$CB#$CE#$D5#$D4#$C9#$22, Spec.Identifier = SystemActionShutdown);
  Check(#$D0#$A6#$C4#$D0#$C9#$D3' '#$22#$F7#$C9#$CD#$CB#$CE#$D5#$D4#$C9#$22, Spec.Caption = #$F7#$C9#$CD#$CB#$CE#$D5#$D4#$C9);
  Check(#$D5' '#$C8#$CF#$D3#$D4'-'#$D2#$C5#$D6#$C9#$CD#$A6' '#$22#$F7#$C9#$CD#$CB#$CE#$D5#$D4#$C9#$22' '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C1, Spec.Availability = aaDisabled);
  Check(#$D0#$D2#$C9#$DE#$C9#$CE#$C1' '#$C8#$CF#$D3#$D4'-'#$D2#$C5#$D6#$C9#$CD#$D5, Spec.DisabledReason = ReasonHostMode);
  Check(#$C7#$D2#$D5#$D0#$C1' system', Spec.Group = 'system');
  Check(#$CB#$CF#$CE#$D4#$C5#$CB#$D3#$D4#$C9': '#$D3#$D4#$A6#$CC' '#$A6' '#$D7#$A6#$CB#$CE#$CF,
    ActionHasContext(Spec, acDesk) and ActionHasContext(Spec, acWindow));
  Check(#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$C1' '#$C4#$A6#$D1' '#$C2#$C5#$DA' '#$CB#$CC#$C1#$D7#$A6#$DB#$A6, not Spec.Shortcut.Present);

  Has := DeskAction(SystemActionReboot, Spec);
  Check(#$22#$F0#$C5#$D2#$C5#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C9#$D4#$C9#$22' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF, Has);
  Check(#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$22#$F0#$C5#$D2#$C5#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C9#$D4#$C9#$22, Spec.Identifier = SystemActionReboot);
  Check(#$D0#$A6#$C4#$D0#$C9#$D3' '#$22#$F0#$C5#$D2#$C5#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C9#$D4#$C9#$22, Spec.Caption = #$F0#$C5#$D2#$C5#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C9#$D4#$C9);
  Check(#$D5' '#$C8#$CF#$D3#$D4'-'#$D2#$C5#$D6#$C9#$CD#$A6' '#$22#$F0#$C5#$D2#$C5#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C9#$D4#$C9#$22' '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C1, Spec.Availability = aaDisabled);
  Check(#$D4#$C1' '#$D3#$C1#$CD#$C1' '#$D0#$D2#$C9#$DE#$C9#$CE#$C1' '#$C8#$CF#$D3#$D4'-'#$D2#$C5#$D6#$C9#$CD#$D5, Spec.DisabledReason = ReasonHostMode);

  { Вимкнена д╕я не зника╓ з меню: людина бачить ╖╖ й розум╕╓, чому вона с╕ра. }
  AppBuildMenu(Wm, App);
  Check(#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$CD#$C5#$CE#$C0' '#$22#$F3#$C9#$D3#$D4#$C5#$CD#$C1#$22, HasMenuTitle(DeskMenu));
  Check(#$22#$F7#$C9#$CD#$CB#$CE#$D5#$D4#$C9#$22' '#$A4' '#$D7' '#$CD#$C5#$CE#$C0, MenuCmd(#$F7#$C9#$CD#$CB#$CE#$D5#$D4#$C9) = MiDisabled);
  Check(#$22#$F0#$C5#$D2#$C5#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C9#$D4#$C9#$22' '#$A4' '#$D7' '#$CD#$C5#$CE#$C0, MenuCmd(#$F0#$C5#$D2#$C5#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C9#$D4#$C9) = MiDisabled);

  Check(#$CD#$CF#$D6#$CC#$C9#$D7#$A6#$D3#$D4#$D8' '#$D6#$C9#$D7#$CC#$C5#$CE#$CE#$D1' '#$DA#$C1#$D3#$D4#$CF#$D3#$CF#$D7#$C1#$CE#$CF,
    DeskApplyCapability(PowerCapability(True, True)));
  DeskAction(SystemActionShutdown, Spec);
  Check(#$DA' '#$D1#$C4#$D2#$CF#$CD' '#$22#$F7#$C9#$CD#$CB#$CE#$D5#$D4#$C9#$22' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C1, Spec.Availability = aaEnabled);
  Check(#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C1' '#$C4#$A6#$D1' '#$C2#$C5#$DA' '#$D0#$D2#$C9#$DE#$C9#$CE#$C9, Spec.DisabledReason = '');
  DeskAction(SystemActionReboot, Spec);
  Check(#$DA' '#$D1#$C4#$D2#$CF#$CD' '#$22#$F0#$C5#$D2#$C5#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C9#$D4#$C9#$22' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C1, Spec.Availability = aaEnabled);

  AppBuildMenu(Wm, App);
  Check(#$D0#$D5#$CE#$CB#$D4' '#$22#$F7#$C9#$CD#$CB#$CE#$D5#$D4#$C9#$22' '#$D3#$D4#$C1#$D7' '#$C4#$A6#$A4#$C0,
    MenuCmd(#$F7#$C9#$CD#$CB#$CE#$D5#$D4#$C9) = CmdAppBase + DeskActionIndex(SystemActionShutdown));
  Check(#$D0#$D5#$CE#$CB#$D4' '#$22#$F0#$C5#$D2#$C5#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C9#$D4#$C9#$22' '#$D3#$D4#$C1#$D7' '#$C4#$A6#$A4#$C0,
    MenuCmd(#$F0#$C5#$D2#$C5#$DA#$C1#$D7#$C1#$CE#$D4#$C1#$D6#$C9#$D4#$C9) = CmdAppBase + DeskActionIndex(SystemActionReboot));

  WmPostAppCmd(Wm, App, CmdAppBase + DeskActionIndex(SystemActionShutdown));
  AppDispatch(Wm, Dmg);
  Check(#$CE#$C1#$D4#$C9#$D3#$CE#$D5#$D4#$C1' '#$C4#$A6#$D1' '#$C6#$A6#$CB#$D3#$D5#$A4' '#$CE#$C1#$CD#$A6#$D2,
    DeskLastRequest = DeskActionIndex(SystemActionShutdown));

  Check(#$D0#$CF#$D7#$C5#$D2#$CE#$C5#$CE#$CE#$D1' '#$D7' '#$C8#$CF#$D3#$D4'-'#$D2#$C5#$D6#$C9#$CD,
    DeskApplyCapability(DeskHostCapability));
  DeskAction(SystemActionShutdown, Spec);
  Check(#$DA#$CE#$CF#$D7#$D5' '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C1, Spec.Availability = aaDisabled);
  Check(#$DA#$CE#$CF#$D7#$D5' '#$DA' '#$D0#$D2#$C9#$DE#$C9#$CE#$CF#$C0' '#$C8#$CF#$D3#$D4'-'#$D2#$C5#$D6#$C9#$CD#$D5, Spec.DisabledReason = ReasonHostMode);
  AppBuildMenu(Wm, App);
  Check(#$D0#$D5#$CE#$CB#$D4' '#$DA#$CE#$CF#$D7#$D5' '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$C9#$CA', '#$C1#$CC#$C5' '#$CE#$C1' '#$CD#$A6#$D3#$C3#$A6, MenuCmd(#$F7#$C9#$CD#$CB#$CE#$D5#$D4#$C9) = MiDisabled);

  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C1' '#$D2#$C5#$A4#$D3#$D4#$D2#$C1#$C3#$A6#$D1' '#$CE#$A6#$DE#$CF#$C7#$CF' '#$CE#$C5' '#$C4#$CF#$C4#$C1#$A4,
    (DeskRegister(DeskHostCapability) = App) and (AppCount = 1));

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Fails]));
  if Fails > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
