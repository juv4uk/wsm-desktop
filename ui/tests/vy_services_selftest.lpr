{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Повед╕нкова перев╕рка джерел пристро╖в ╕ служб у Крон╕. }
program vy_services_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
    ErrorText := 'тестова в╕дмова Shepherd';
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
    ErrorText := 'тестова в╕дмова мережевого зчитувача';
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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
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

  Check('служби заре╓стровано як окреме в╕кно',
    (ServiceApp >= AppFirstUser) and (AppTitle(ServiceApp) = 'Служби'));
  Check('ре╓страц╕я повторювана', ServicesRegister = ServiceApp);
  Check('Ст╕л, Л╕чильник, Диски, Служби й Мережа заре╓строван╕',
    (AppCount = 5) and (DeskApp = AppFirstUser + 1));
  ActionIndex := AppActionFind(ServiceApp, ServicesActionRefresh);
  Check('╓ одна оголошена д╕я служб', (ActionIndex >= 0) and
    (AppActionCount(ServiceApp) = 1));
  Check('джерело д╕╖ - Shepherd, не програма',
    AppActionAt(ServiceApp, ActionIndex, Action) and
    ActionSourceCreate(askService, ServicesSourceId, Source, SourceError) and
    ActionSourceEqual(Action.Source, Source));
  Check('д╕я доступна у в╕кн╕', Action.Availability = aaEnabled);

  Search := AppSearchActions('Оновити стан служб');
  Check('д╕я зовн╕шнього джерела потрапля╓ у сп╕льний пошук',
    (Search.Count > 0) and (Search.Hits[0].App = ServiceApp));

  Check('в╕кно служб в╕дкрива╓ться',
    AppOpen(Wm, ServiceApp, Damage));
  Check('д╕я оновлення прив''язана до меню',
    MenuHasAction(ServiceApp, 'Оновити стан служб'));
  DispatchRefresh;
  Check('команда проходить Крону до зчитувача',
    (MockCalls = 1) and ServicesRead(Snapshot, ErrorText, Loaded) and
    Loaded and (Snapshot.Count = 1) and
    (Snapshot.Item[0].Name = 'root'));

  MockFail := True;
  DispatchRefresh;
  Check('в╕дмова Shepherd ста╓ видимим станом, а не старими даними',
    (MockCalls = 2) and
    (not ServicesRead(Snapshot, ErrorText, Loaded)) and
    (not Loaded) and (ErrorText = 'тестова в╕дмова Shepherd'));

  Check('мережа заре╓стрована як окреме в╕кно',
    (NetworkApp >= AppFirstUser) and (AppTitle(NetworkApp) = 'Мережа'));
  NetworkActionIndex := AppActionFind(NetworkApp, NetworkActionRefresh);
  Check('оновлення мереж╕ належить пристрою net.interfaces',
    (NetworkActionIndex >= 0) and
    AppActionAt(NetworkApp, NetworkActionIndex, Action) and
    ActionSourceCreate(askDevice, NetworkSourceId, Source, SourceError) and
    ActionSourceEqual(Action.Source, Source));
  Search := AppSearchActions('Оновити стан мереж╕');
  Check('д╕я мереж╕ доступна у сп╕льному пошуку',
    (Search.Count > 0) and (Search.Hits[0].App = NetworkApp));
  Check('в╕кно мереж╕ в╕дкрива╓ться',
    AppOpen(Wm, NetworkApp, Damage));
  Check('оновлення мереж╕ ╓ пунктом ╖╖ меню',
    MenuHasAction(NetworkApp, 'Оновити стан мереж╕'));
  DispatchNetworkRefresh;
  Check('д╕я проходить Крону до мережевого зчитувача',
    (NetworkCalls = 1) and
    NetworkRead(NetworkSnapshot, ErrorText, Loaded) and Loaded and
    (NetworkSnapshot.Count = 1) and
    (NetworkSnapshot.Iface[0].Name = 'eth0') and
    (NetworkSnapshot.Addr[0] = '192.0.2.10'));

  NetworkFail := True;
  DispatchNetworkRefresh;
  Check('в╕дмова мережевого зчитувача не залиша╓ застар╕лий стан',
    (NetworkCalls = 2) and
    (not NetworkRead(NetworkSnapshot, ErrorText, Loaded)) and
    (not Loaded) and
    (ErrorText = 'тестова в╕дмова мережевого зчитувача'));

  OtherApp := AppDefine('Перев╕рка', 8, 2, @BlankDraw);
  Check('додаткова програма створена', OtherApp >= AppFirstUser);
  Action := Default(TActionSpec);
  Action.Identifier := 'blocked.empty';
  Action.Caption := 'Д╕я без обробника';
  Action.Availability := aaEnabled;
  Action.Group := 'app';
  Action.Contexts := [acWindow];
  Check('тестову д╕ю звичайно╖ програми оголошено',
    AppActionRegister(OtherApp, Action, SourceError));
  Check('д╕я програми без обробника не може бути прив''язана як зовн╕шня',
    not AppActionBind(OtherApp, 'blocked.empty', 'Файл', nil));

  WriteLn('vy_services_selftest: checks=', Checks,
    ' failures=', Failures);
  if Failures = 0 then
  begin
    WriteLn('VY_SERVICES_SELFTEST_OK');
    Halt(0);
  end;
  Halt(1);
end.
