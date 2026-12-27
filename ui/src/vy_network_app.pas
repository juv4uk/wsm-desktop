{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Вікно стану мережевих інтерфейсів. UI працює зі знімком і не читає
  файлову систему напряму; host adapter надає дані окремому джерелу Крони.
}
unit vy_network_app;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_actions;

const
  NetworkSourceId = 'net.interfaces';
  NetworkActionRefresh = 'network.refresh';
  NetworkInterfacesMax = 8;

type
  TNetworkInterface = record
    Name: string[15];
    State: string[15];
    Mac: string[17];
  end;

  TNetworkSnapshot = record
    Count: LongInt;
    AddrCount: LongInt;
    Iface: array[0..NetworkInterfacesMax - 1] of TNetworkInterface;
    Addr: array[0..NetworkInterfacesMax - 1] of string[15];
  end;

  TNetworkReader = function(var Snapshot: TNetworkSnapshot;
    var ErrorText: string): Boolean;

procedure NetworkSetReader(Reader: TNetworkReader);
function NetworkRegister: LongInt;
function NetworkRead(var Snapshot: TNetworkSnapshot;
  var ErrorText: string; var Loaded: Boolean): Boolean;

implementation

uses
  vy_cells, vy_app, vy_os;

var
  Me: LongInt = -1;
  ReaderProc: TNetworkReader = nil;
  CurrentSnapshot: TNetworkSnapshot;
  CurrentError: string[127] = '';
  HasSnapshot: Boolean = False;

procedure NetworkSetReader(Reader: TNetworkReader);
begin
  ReaderProc := Reader;
end;

function NetworkRead(var Snapshot: TNetworkSnapshot;
  var ErrorText: string; var Loaded: Boolean): Boolean;
begin
  Snapshot := CurrentSnapshot;
  ErrorText := CurrentError;
  Loaded := HasSnapshot;
  NetworkRead := HasSnapshot and (CurrentError = '');
end;

function NetworkRefresh: Boolean;
var
  Fresh: TNetworkSnapshot;
  ErrorText: string;
begin
  CurrentSnapshot := Default(TNetworkSnapshot);
  CurrentError := '';
  HasSnapshot := False;
  if not Assigned(ReaderProc) then
  begin
    CurrentError := 'Зчитувач мережі не підключено.';
    Exit(False);
  end;
  ErrorText := '';
  if not ReaderProc(Fresh, ErrorText) then
  begin
    CurrentError := Copy(ErrorText, 1, 127);
    if CurrentError = '' then
      CurrentError := 'Не вдалося прочитати стан мережі.';
    Exit(False);
  end;
  if (Fresh.Count < 0) or (Fresh.Count > NetworkInterfacesMax) or
     (Fresh.AddrCount < 0) or (Fresh.AddrCount > NetworkInterfacesMax) then
  begin
    CurrentError := 'Зчитувач повернув некоректний стан мережі.';
    Exit(False);
  end;
  CurrentSnapshot := Fresh;
  HasSnapshot := True;
  NetworkRefresh := True;
end;

function ExecuteNetworkAction(OwnerContext, ActionIndex: LongInt): Boolean;
var
  Action: TActionSpec;
  Source: TActionSource;
  Error: TActionError;
begin
  ExecuteNetworkAction := False;
  if (OwnerContext <> Me) or
     not AppKronaReadAction(ActionIndex, Action) or
     (Action.Identifier <> NetworkActionRefresh) then
    Exit;
  if not ActionSourceCreate(askDevice, NetworkSourceId, Source, Error) or
     not ActionSourceEqual(Action.Source, Source) then
    Exit;
  NetworkRefresh;
  ExecuteNetworkAction := True;
end;

function InterfaceState(const State: string): string;
begin
  if State = 'up' then
    InterfaceState := 'працює'
  else if State = 'down' then
    InterfaceState := 'вимкнено'
  else
    InterfaceState := 'невідомо';
end;

procedure Draw(var G: TCellGrid);
var
  I, N: LongInt;
  Line: string;
begin
  GridClear(G);
  GridText(G, 0, 0, 'Мережа - стан інтерфейсів', 0);
  if not HasSnapshot then
  begin
    if CurrentError = '' then
      GridText(G, 0, 2, 'Стан ще не прочитано.', 0)
    else
    begin
      GridText(G, 0, 2, 'Стан мережі недоступний:', AttrInverse);
      GridText(G, 0, 4, CurrentError, 0);
    end;
    GridText(G, 0, 6, 'Оновіть стан через меню "Мережа".', 0);
    Exit;
  end;
  if CurrentSnapshot.Count = 0 then
    GridText(G, 0, 2, 'Мережевих інтерфейсів не виявлено.', 0);
  N := CurrentSnapshot.Count;
  if N > 8 then
    N := 8;
  for I := 0 to N - 1 do
  begin
    Line := string(CurrentSnapshot.Iface[I].Name) + ': ' +
      InterfaceState(CurrentSnapshot.Iface[I].State);
    if CurrentSnapshot.Iface[I].Mac <> '' then
      Line := Line + '  ' + string(CurrentSnapshot.Iface[I].Mac);
    GridText(G, 0, 2 + I, Line, 0);
  end;
  if CurrentSnapshot.AddrCount > 0 then
  begin
    GridText(G, 0, 11, 'Адреси IPv4:', AttrDim);
    for I := 0 to CurrentSnapshot.AddrCount - 1 do
      GridText(G, 0, 12 + I, string(CurrentSnapshot.Addr[I]), 0);
  end;
  GridText(G, 0, 15, 'Інтерфейсів: ' +
    OsIntToStr(CurrentSnapshot.Count) + ', адрес IPv4: ' +
    OsIntToStr(CurrentSnapshot.AddrCount) + '. Лише перегляд.', AttrDim);
end;

function NetworkRegister: LongInt;
var
  Source: TActionSource;
  Spec: TActionSpec;
  Error: TActionError;
begin
  if Me >= 0 then
    Exit(Me);
  Me := AppDefine('Мережа', 58, 17, @Draw);
  if Me < 0 then
    Exit(Me);
  if not ActionSourceCreate(askDevice, NetworkSourceId, Source, Error) then
    Exit(-1);
  Spec := Default(TActionSpec);
  Spec.Identifier := NetworkActionRefresh;
  Spec.Caption := 'Оновити стан мережі';
  Spec.Availability := aaEnabled;
  Spec.Group := 'device';
  Spec.Order := 20;
  Spec.Contexts := [acWindow];
  if not AppKronaConnectSource(Source, [Spec], Me,
    @ExecuteNetworkAction, Error) then
    Exit(-1);
  if not AppAddSource(Me, Source) then
    Exit(-1);
  if not AppActionBind(Me, NetworkActionRefresh, 'Мережа', nil) then
    Exit(-1);
  NetworkRegister := Me;
end;

end.
