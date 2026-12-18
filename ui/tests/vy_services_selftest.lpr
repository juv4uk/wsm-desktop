{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Повед╕нкова перев╕рка джерел пристро╖в ╕ служб у Крон╕. }
program vy_services_selftest;

{$mode objfpc}{$H+}{$codepage UTF8}

uses
  cwstring, SysUtils, vy_region, vy_frame, vy_cells, vy_cmd, vy_wm,
  vy_scene, vy_app, vy_actions, vy_programs, vy_desk_app, vy_services_app,
  vy_network_app;

var
  Wm: TWm;
  F: TFrame;
  Damage: TRegion;
  Checks, Failures, ServiceApp, NetworkApp, ActionIndex,
    NetworkActionIndex: LongInt;
  MockCalls, NetworkCalls: LongInt;
  MockFail, NetworkFail: Boolean;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Checks);
  if not Condition then
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

procedure BlankDraw(var G: TCellGrid);
begin
  GridClear(G);
end;

function MockRead(out Snapshot: TServicesSnapshot;
  out ErrorText: string): Boolean;
begin
  Inc(MockCalls);
  Snapshot := Default(TServicesSnapshot);
  ErrorText := '';
  if MockFail then
  begin
    ErrorText := #$D4#$C5#$D3#$D4#$CF#$D7#$C1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C1' Shepherd';
    Exit(False);
  end;
  Snapshot.Count := 1;
  Snapshot.Total := 1;
  Snapshot.Item[0].Name := 'root';
  Snapshot.Item[0].Status := 'running';
  Snapshot.Item[0].Enabled := True;
  Result := True;
end;

function MenuHasAction(App: LongInt; const Caption: string): Boolean;
var
  M, I: LongInt;
begin
  Result := False;
  for M := 0 to 9 do
    for I := 0 to Wm.Apps[App].MenuCount[M] - 1 do
      if Wm.Apps[App].MenuItems[M, I].Text = Caption then
        Exit(True);
end;

procedure DispatchRefresh;
begin
  WmPostAppCmd(Wm, ServiceApp, CmdAppBase + ActionIndex);
  AppDispatch(Wm, Damage);
end;

function MockNetworkRead(out Snapshot: TNetworkSnapshot;
  out ErrorText: string): Boolean;
begin
  Inc(NetworkCalls);
  Snapshot := Default(TNetworkSnapshot);
  ErrorText := '';
  if NetworkFail then
  begin
    ErrorText := #$D4#$C5#$D3#$D4#$CF#$D7#$C1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$CD#$C5#$D2#$C5#$D6#$C5#$D7#$CF#$C7#$CF' '#$DA#$DE#$C9#$D4#$D5#$D7#$C1#$DE#$C1'';
    Exit(False);
  end;
  Snapshot.Count := 1;
  Snapshot.AddrCount := 1;
  Snapshot.Iface[0].Name := 'eth0';
  Snapshot.Iface[0].State := 'up';
  Snapshot.Iface[0].Mac := '52:54:00:12:34:56';
  Snapshot.Addr[0] := '192.0.2.10';
  Result := True;
end;

procedure DispatchNetworkRefresh;
begin
  WmPostAppCmd(Wm, NetworkApp, CmdAppBase + NetworkActionIndex);
  AppDispatch(Wm, Damage);
end;

var
  Action: TActionSpec;
  Snapshot: TServicesSnapshot;
  NetworkSnapshot: TNetworkSnapshot;
  ErrorText: string;
  Loaded: Boolean;
  Source: TActionSource;
  SourceError: TActionError;
  Search: TAppSearchResult;
  OtherApp: LongInt;
begin
  Checks := 0;
  Failures := 0;
  MockCalls := 0;
  MockFail := False;
  NetworkCalls := 0;
  NetworkFail := False;

  BuildStartDesktop(Wm, F);
  ProgramsRegister;
  ServiceApp := ServicesRegister;
  NetworkApp := NetworkRegister;
  ServicesSetReader(@MockRead);
  NetworkSetReader(@MockNetworkRead);

  Check(#$D3#$CC#$D5#$D6#$C2#$C9' '#$DA#$C1#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$D7#$C1#$CE#$CF' '#$D1#$CB' '#$CF#$CB#$D2#$C5#$CD#$C5' '#$D7#$A6#$CB#$CE#$CF'',
    (ServiceApp >= AppFirstUser) and (AppTitle(ServiceApp) = #$F3#$CC#$D5#$D6#$C2#$C9''));
  Check(#$D2#$C5#$A4#$D3#$D4#$D2#$C1#$C3#$A6#$D1' '#$D0#$CF#$D7#$D4#$CF#$D2#$C0#$D7#$C1#$CE#$C1'', ServicesRegister = ServiceApp);
  Check(#$F3#$D4#$A6#$CC', '#$EC#$A6#$DE#$C9#$CC#$D8#$CE#$C9#$CB', '#$E4#$C9#$D3#$CB#$C9', '#$F3#$CC#$D5#$D6#$C2#$C9' '#$CA' '#$ED#$C5#$D2#$C5#$D6#$C1' '#$DA#$C1#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$D7#$C1#$CE#$A6'',
    (AppCount = 5) and (DeskApp = AppFirstUser + 1));
  ActionIndex := AppActionFind(ServiceApp, ServicesActionRefresh);
  Check(#$A4' '#$CF#$C4#$CE#$C1' '#$CF#$C7#$CF#$CC#$CF#$DB#$C5#$CE#$C1' '#$C4#$A6#$D1' '#$D3#$CC#$D5#$D6#$C2'', (ActionIndex >= 0) and
    (AppActionCount(ServiceApp) = 1));
  Check(#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$C4#$A6#$A7' - Shepherd, '#$CE#$C5' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1'',
    AppActionAt(ServiceApp, ActionIndex, Action) and
    ActionSourceCreate(askService, ServicesSourceId, Source, SourceError) and
    ActionSourceEqual(Action.Source, Source));
  Check(#$C4#$A6#$D1' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C1' '#$D5' '#$D7#$A6#$CB#$CE#$A6'', Action.Availability = aaEnabled);

  Search := AppSearchActions(#$EF#$CE#$CF#$D7#$C9#$D4#$C9' '#$D3#$D4#$C1#$CE' '#$D3#$CC#$D5#$D6#$C2'');
  Check(#$C4#$A6#$D1' '#$DA#$CF#$D7#$CE#$A6#$DB#$CE#$D8#$CF#$C7#$CF' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$D0#$CF#$D4#$D2#$C1#$D0#$CC#$D1#$A4' '#$D5' '#$D3#$D0#$A6#$CC#$D8#$CE#$C9#$CA' '#$D0#$CF#$DB#$D5#$CB'',
    (Search.Count > 0) and (Search.Hits[0].App = ServiceApp));

  Check(#$D7#$A6#$CB#$CE#$CF' '#$D3#$CC#$D5#$D6#$C2' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1'',
    AppOpen(Wm, ServiceApp, Damage));
  Check(#$C4#$A6#$D1' '#$CF#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$D1' '#$D0#$D2#$C9#$D7''''#$D1#$DA#$C1#$CE#$C1' '#$C4#$CF' '#$CD#$C5#$CE#$C0'',
    MenuHasAction(ServiceApp, #$EF#$CE#$CF#$D7#$C9#$D4#$C9' '#$D3#$D4#$C1#$CE' '#$D3#$CC#$D5#$D6#$C2''));
  DispatchRefresh;
  Check(#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$D0#$D2#$CF#$C8#$CF#$C4#$C9#$D4#$D8' '#$EB#$D2#$CF#$CE#$D5' '#$C4#$CF' '#$DA#$DE#$C9#$D4#$D5#$D7#$C1#$DE#$C1'',
    (MockCalls = 1) and ServicesRead(Snapshot, ErrorText, Loaded) and
    Loaded and (Snapshot.Count = 1) and
    (Snapshot.Item[0].Name = 'root'));

  MockFail := True;
  DispatchRefresh;
  Check(#$D7#$A6#$C4#$CD#$CF#$D7#$C1' Shepherd '#$D3#$D4#$C1#$A4' '#$D7#$C9#$C4#$C9#$CD#$C9#$CD' '#$D3#$D4#$C1#$CE#$CF#$CD', '#$C1' '#$CE#$C5' '#$D3#$D4#$C1#$D2#$C9#$CD#$C9' '#$C4#$C1#$CE#$C9#$CD#$C9'',
    (MockCalls = 2) and
    (not ServicesRead(Snapshot, ErrorText, Loaded)) and
    (not Loaded) and (ErrorText = #$D4#$C5#$D3#$D4#$CF#$D7#$C1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C1' Shepherd'));

  Check(#$CD#$C5#$D2#$C5#$D6#$C1' '#$DA#$C1#$D2#$C5#$A4#$D3#$D4#$D2#$CF#$D7#$C1#$CE#$C1' '#$D1#$CB' '#$CF#$CB#$D2#$C5#$CD#$C5' '#$D7#$A6#$CB#$CE#$CF'',
    (NetworkApp >= AppFirstUser) and (AppTitle(NetworkApp) = #$ED#$C5#$D2#$C5#$D6#$C1''));
  NetworkActionIndex := AppActionFind(NetworkApp, NetworkActionRefresh);
  Check(#$CF#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$D1' '#$CD#$C5#$D2#$C5#$D6#$A6' '#$CE#$C1#$CC#$C5#$D6#$C9#$D4#$D8' '#$D0#$D2#$C9#$D3#$D4#$D2#$CF#$C0' net.interfaces',
    (NetworkActionIndex >= 0) and
    AppActionAt(NetworkApp, NetworkActionIndex, Action) and
    ActionSourceCreate(askDevice, NetworkSourceId, Source, SourceError) and
    ActionSourceEqual(Action.Source, Source));
  Search := AppSearchActions(#$EF#$CE#$CF#$D7#$C9#$D4#$C9' '#$D3#$D4#$C1#$CE' '#$CD#$C5#$D2#$C5#$D6#$A6'');
  Check(#$C4#$A6#$D1' '#$CD#$C5#$D2#$C5#$D6#$A6' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C1' '#$D5' '#$D3#$D0#$A6#$CC#$D8#$CE#$CF#$CD#$D5' '#$D0#$CF#$DB#$D5#$CB#$D5'',
    (Search.Count > 0) and (Search.Hits[0].App = NetworkApp));
  Check(#$D7#$A6#$CB#$CE#$CF' '#$CD#$C5#$D2#$C5#$D6#$A6' '#$D7#$A6#$C4#$CB#$D2#$C9#$D7#$C1#$A4#$D4#$D8#$D3#$D1'',
    AppOpen(Wm, NetworkApp, Damage));
  Check(#$CF#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$D1' '#$CD#$C5#$D2#$C5#$D6#$A6' '#$A4' '#$D0#$D5#$CE#$CB#$D4#$CF#$CD' '#$A7#$A7' '#$CD#$C5#$CE#$C0'',
    MenuHasAction(NetworkApp, #$EF#$CE#$CF#$D7#$C9#$D4#$C9' '#$D3#$D4#$C1#$CE' '#$CD#$C5#$D2#$C5#$D6#$A6''));
  DispatchNetworkRefresh;
  Check(#$C4#$A6#$D1' '#$D0#$D2#$CF#$C8#$CF#$C4#$C9#$D4#$D8' '#$EB#$D2#$CF#$CE#$D5' '#$C4#$CF' '#$CD#$C5#$D2#$C5#$D6#$C5#$D7#$CF#$C7#$CF' '#$DA#$DE#$C9#$D4#$D5#$D7#$C1#$DE#$C1'',
    (NetworkCalls = 1) and
    NetworkRead(NetworkSnapshot, ErrorText, Loaded) and Loaded and
    (NetworkSnapshot.Count = 1) and
    (NetworkSnapshot.Iface[0].Name = 'eth0') and
    (NetworkSnapshot.Addr[0] = '192.0.2.10'));

  NetworkFail := True;
  DispatchNetworkRefresh;
  Check(#$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$CD#$C5#$D2#$C5#$D6#$C5#$D7#$CF#$C7#$CF' '#$DA#$DE#$C9#$D4#$D5#$D7#$C1#$DE#$C1' '#$CE#$C5' '#$DA#$C1#$CC#$C9#$DB#$C1#$A4' '#$DA#$C1#$D3#$D4#$C1#$D2#$A6#$CC#$C9#$CA' '#$D3#$D4#$C1#$CE'',
    (NetworkCalls = 2) and
    (not NetworkRead(NetworkSnapshot, ErrorText, Loaded)) and
    (not Loaded) and
    (ErrorText = #$D4#$C5#$D3#$D4#$CF#$D7#$C1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C1' '#$CD#$C5#$D2#$C5#$D6#$C5#$D7#$CF#$C7#$CF' '#$DA#$DE#$C9#$D4#$D5#$D7#$C1#$DE#$C1''));

  OtherApp := AppDefine(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C1'', 8, 2, @BlankDraw);
  Check(#$C4#$CF#$C4#$C1#$D4#$CB#$CF#$D7#$C1' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$C1'', OtherApp >= AppFirstUser);
  Action := Default(TActionSpec);
  Action.Identifier := 'blocked.empty';
  Action.Caption := #$E4#$A6#$D1' '#$C2#$C5#$DA' '#$CF#$C2#$D2#$CF#$C2#$CE#$C9#$CB#$C1'';
  Action.Availability := aaEnabled;
  Action.Group := 'app';
  Action.Contexts := [acWindow];
  Check(#$D4#$C5#$D3#$D4#$CF#$D7#$D5' '#$C4#$A6#$C0' '#$DA#$D7#$C9#$DE#$C1#$CA#$CE#$CF#$A7' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' '#$CF#$C7#$CF#$CC#$CF#$DB#$C5#$CE#$CF'',
    AppActionRegister(OtherApp, Action, SourceError));
  Check(#$C4#$A6#$D1' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C9' '#$C2#$C5#$DA' '#$CF#$C2#$D2#$CF#$C2#$CE#$C9#$CB#$C1' '#$CE#$C5' '#$CD#$CF#$D6#$C5' '#$C2#$D5#$D4#$C9' '#$D0#$D2#$C9#$D7''''#$D1#$DA#$C1#$CE#$C1' '#$D1#$CB' '#$DA#$CF#$D7#$CE#$A6#$DB#$CE#$D1'',
    not AppActionBind(OtherApp, 'blocked.empty', #$E6#$C1#$CA#$CC'', nil));

  WriteLn('vy_services_selftest: checks=', Checks,
    ' failures=', Failures);
  if Failures = 0 then
  begin
    WriteLn('VY_SERVICES_SELFTEST_OK');
    Halt(0);
  end;
  Halt(1);
end.
