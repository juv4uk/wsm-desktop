{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Поведінкова перевірка джерел пристроїв і служб у Кроні. }
program vy_services_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  vy_wm_types,
  cwstring, SysUtils, vy_region, vy_frame, vy_cells, vy_cmd, vy_wm,
  vy_scene, vy_app, vy_actions, vy_programs, vy_desk_app, vy_services_app,
  vy_network_app, vy_wm_menu;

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

function MockRead(var Snapshot: TServicesSnapshot;
  var ErrorText: string): Boolean;
begin
  Inc(MockCalls);
  Snapshot := Default(TServicesSnapshot);
  ErrorText := '';
  if MockFail then
  begin
    ErrorText := 'тестова відмова Shepherd';
    MockRead := False; Exit;
  end;
  Snapshot.Count := 1;
  Snapshot.Total := 1;
  Snapshot.Item[0].Name := 'root';
  Snapshot.Item[0].Status := 'running';
  Snapshot.Item[0].Enabled := True;
  MockRead := True;
end;

function MenuHasAction(App: LongInt; const Caption: string): Boolean;
var
  M, I: LongInt;
begin
  MenuHasAction := False;
  for M := 0 to 9 do
    for I := 0 to Wm.Apps[App].MenuCount[M] - 1 do
      if Wm.Apps[App].MenuItems[M, I].Text = Caption then
      begin
        MenuHasAction := True;
        Exit;
      end;
end;

procedure DispatchRefresh;
begin
  WmPostAppCmd(Wm, ServiceApp, CmdAppBase + ActionIndex);
  AppDispatch(Wm, Damage);
end;

function MockNetworkRead(var Snapshot: TNetworkSnapshot;
  var ErrorText: string): Boolean;
begin
  Inc(NetworkCalls);
  Snapshot := Default(TNetworkSnapshot);
  ErrorText := '';
  if NetworkFail then
  begin
    ErrorText := 'тестова відмова мережевого зчитувача';
    MockNetworkRead := False; Exit;
  end;
  Snapshot.Count := 1;
  Snapshot.AddrCount := 1;
  Snapshot.Iface[0].Name := 'eth0';
  Snapshot.Iface[0].State := 'up';
  Snapshot.Iface[0].Mac := '52:54:00:12:34:56';
  Snapshot.Addr[0] := '192.0.2.10';
  MockNetworkRead := True;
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
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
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

  Check('служби зареєстровано як окреме вікно',
    (ServiceApp >= AppFirstUser) and (AppTitle(ServiceApp) = 'Служби'));
  Check('реєстрація повторювана', ServicesRegister = ServiceApp);
  Check('Стіл, Лічильник, Диски, Служби й Мережа зареєстровані',
    (AppCount = 5) and (DeskApp = AppFirstUser + 1));
  ActionIndex := AppActionFind(ServiceApp, ServicesActionRefresh);
  Check('є одна оголошена дія служб', (ActionIndex >= 0) and
    (AppActionCount(ServiceApp) = 1));
  Check('джерело дії - Shepherd, не програма',
    AppActionAt(ServiceApp, ActionIndex, Action) and
    ActionSourceCreate(askService, ServicesSourceId, Source, SourceError) and
    ActionSourceEqual(Action.Source, Source));
  Check('дія доступна у вікні', Action.Availability = aaEnabled);

  Search := AppSearchActions('Оновити стан служб');
  Check('дія зовнішнього джерела потрапляє у спільний пошук',
    (Search.Count > 0) and (Search.Hits[0].App = ServiceApp));

  Check('вікно служб відкривається',
    AppOpen(Wm, ServiceApp, Damage));
  Check('дія оновлення прив''язана до меню',
    MenuHasAction(ServiceApp, 'Оновити стан служб'));
  DispatchRefresh;
  Check('команда проходить Крону до зчитувача',
    (MockCalls = 1) and ServicesRead(Snapshot, ErrorText, Loaded) and
    Loaded and (Snapshot.Count = 1) and
    (Snapshot.Item[0].Name = 'root'));

  MockFail := True;
  DispatchRefresh;
  Check('відмова Shepherd стає видимим станом, а не старими даними',
    (MockCalls = 2) and
    (not ServicesRead(Snapshot, ErrorText, Loaded)) and
    (not Loaded) and (ErrorText = 'тестова відмова Shepherd'));

  Check('мережа зареєстрована як окреме вікно',
    (NetworkApp >= AppFirstUser) and (AppTitle(NetworkApp) = 'Мережа'));
  NetworkActionIndex := AppActionFind(NetworkApp, NetworkActionRefresh);
  Check('оновлення мережі належить пристрою net.interfaces',
    (NetworkActionIndex >= 0) and
    AppActionAt(NetworkApp, NetworkActionIndex, Action) and
    ActionSourceCreate(askDevice, NetworkSourceId, Source, SourceError) and
    ActionSourceEqual(Action.Source, Source));
  Search := AppSearchActions('Оновити стан мережі');
  Check('дія мережі доступна у спільному пошуку',
    (Search.Count > 0) and (Search.Hits[0].App = NetworkApp));
  Check('вікно мережі відкривається',
    AppOpen(Wm, NetworkApp, Damage));
  Check('оновлення мережі є пунктом її меню',
    MenuHasAction(NetworkApp, 'Оновити стан мережі'));
  DispatchNetworkRefresh;
  Check('дія проходить Крону до мережевого зчитувача',
    (NetworkCalls = 1) and
    NetworkRead(NetworkSnapshot, ErrorText, Loaded) and Loaded and
    (NetworkSnapshot.Count = 1) and
    (NetworkSnapshot.Iface[0].Name = 'eth0') and
    (NetworkSnapshot.Addr[0] = '192.0.2.10'));

  NetworkFail := True;
  DispatchNetworkRefresh;
  Check('відмова мережевого зчитувача не залишає застарілий стан',
    (NetworkCalls = 2) and
    (not NetworkRead(NetworkSnapshot, ErrorText, Loaded)) and
    (not Loaded) and
    (ErrorText = 'тестова відмова мережевого зчитувача'));

  OtherApp := AppDefine('Перевірка', 8, 2, @BlankDraw);
  Check('додаткова програма створена', OtherApp >= AppFirstUser);
  Action := Default(TActionSpec);
  Action.Identifier := 'blocked.empty';
  Action.Caption := 'Дія без обробника';
  Action.Availability := aaEnabled;
  Action.Group := 'app';
  Action.Contexts := [acWindow];
  Check('тестову дію звичайної програми оголошено',
    AppActionRegister(OtherApp, Action, SourceError));
  Check('дія програми без обробника не може бути прив''язана як зовнішня',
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
