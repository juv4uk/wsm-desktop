{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ ����Ħ����� ����צ��� ������ ������ϧ� � ����� � ���Φ. }
program vy_services_selftest;

{$mode objfpc}{$H+}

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
    ErrorText := '������� צ����� Shepherd';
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
    ErrorText := '������� צ����� ���������� ���������';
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

  Check('������ ���Ť�������� �� ������ צ���',
    (ServiceApp >= AppFirstUser) and (AppTitle(ServiceApp) = '������'));
  Check('�Ť����æ� �����������', ServicesRegister = ServiceApp);
  Check('�Ԧ�, ��������, �����, ������ � ������ ���Ť������Φ',
    (AppCount = 5) and (DeskApp = AppFirstUser + 1));
  ActionIndex := AppActionFind(ServiceApp, ServicesActionRefresh);
  Check('� ���� ��������� Ħ� �����', (ActionIndex >= 0) and
    (AppActionCount(ServiceApp) = 1));
  Check('������� Ħ� - Shepherd, �� ��������',
    AppActionAt(ServiceApp, ActionIndex, Action) and
    ActionSourceCreate(askService, ServicesSourceId, Source, SourceError) and
    ActionSourceEqual(Action.Source, Source));
  Check('Ħ� �������� � צ�Φ', Action.Availability = aaEnabled);

  Search := AppSearchActions('������� ���� �����');
  Check('Ħ� ���Φ������ ������� �������Ѥ � �Ц����� �����',
    (Search.Count > 0) and (Search.Hits[0].App = ServiceApp));

  Check('צ��� ����� צ�����������',
    AppOpen(Wm, ServiceApp, Damage));
  Check('Ħ� ��������� ����~����� �� ����',
    MenuHasAction(ServiceApp, '������� ���� �����'));
  DispatchRefresh;
  Check('������� ��������� ����� �� ���������',
    (MockCalls = 1) and ServicesRead(Snapshot, ErrorText, Loaded) and
    Loaded and (Snapshot.Count = 1) and
    (Snapshot.Item[0].Name = 'root'));

  MockFail := True;
  DispatchRefresh;
  Check('צ����� Shepherd ���� ������� ������, � �� ������� ������',
    (MockCalls = 2) and
    (not ServicesRead(Snapshot, ErrorText, Loaded)) and
    (not Loaded) and (ErrorText = '������� צ����� Shepherd'));

  Check('������ ���Ť�������� �� ������ צ���',
    (NetworkApp >= AppFirstUser) and (AppTitle(NetworkApp) = '������'));
  NetworkActionIndex := AppActionFind(NetworkApp, NetworkActionRefresh);
  Check('��������� ����֦ �������� �������� net.interfaces',
    (NetworkActionIndex >= 0) and
    AppActionAt(NetworkApp, NetworkActionIndex, Action) and
    ActionSourceCreate(askDevice, NetworkSourceId, Source, SourceError) and
    ActionSourceEqual(Action.Source, Source));
  Search := AppSearchActions('������� ���� ����֦');
  Check('Ħ� ����֦ �������� � �Ц������ ������',
    (Search.Count > 0) and (Search.Hits[0].App = NetworkApp));
  Check('צ��� ����֦ צ�����������',
    AppOpen(Wm, NetworkApp, Damage));
  Check('��������� ����֦ � ������� �� ����',
    MenuHasAction(NetworkApp, '������� ���� ����֦'));
  DispatchNetworkRefresh;
  Check('Ħ� ��������� ����� �� ���������� ���������',
    (NetworkCalls = 1) and
    NetworkRead(NetworkSnapshot, ErrorText, Loaded) and Loaded and
    (NetworkSnapshot.Count = 1) and
    (NetworkSnapshot.Iface[0].Name = 'eth0') and
    (NetworkSnapshot.Addr[0] = '192.0.2.10'));

  NetworkFail := True;
  DispatchNetworkRefresh;
  Check('צ����� ���������� ��������� �� ������� �����Ҧ��� ����',
    (NetworkCalls = 2) and
    (not NetworkRead(NetworkSnapshot, ErrorText, Loaded)) and
    (not Loaded) and
    (ErrorText = '������� צ����� ���������� ���������'));

  OtherApp := AppDefine('����צ���', 8, 2, @BlankDraw);
  Check('��������� �������� ��������', OtherApp >= AppFirstUser);
  Action := Default(TActionSpec);
  Action.Identifier := 'blocked.empty';
  Action.Caption := '�� ��� ���������';
  Action.Availability := aaEnabled;
  Action.Group := 'app';
  Action.Contexts := [acWindow];
  Check('������� Ħ� �������ϧ �������� ���������',
    AppActionRegister(OtherApp, Action, SourceError));
  Check('Ħ� �������� ��� ��������� �� ���� ���� ����~����� �� ���Φ���',
    not AppActionBind(OtherApp, 'blocked.empty', '����', nil));

  WriteLn('vy_services_selftest: checks=', Checks,
    ' failures=', Failures);
  if Failures = 0 then
  begin
    WriteLn('VY_SERVICES_SELFTEST_OK');
    Halt(0);
  end;
  Halt(1);
end.
