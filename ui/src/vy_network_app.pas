{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  В╕кно стану мережевих ╕нтерфейс╕в. UI працю╓ з╕ зн╕мком ╕ не чита╓
  файлову систему напряму; host adapter нада╓ дан╕ окремому джерелу Крони.
}
unit vy_network_app;

{$mode objfpc}{$H+}{$codepage UTF8}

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

  TNetworkReader = function(out Snapshot: TNetworkSnapshot;
    out ErrorText: string): Boolean;

procedure NetworkSetReader(Reader: TNetworkReader);
function NetworkRegister: LongInt;
function NetworkRead(out Snapshot: TNetworkSnapshot;
  out ErrorText: string; out Loaded: Boolean): Boolean;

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

function NetworkRead(out Snapshot: TNetworkSnapshot;
  out ErrorText: string; out Loaded: Boolean): Boolean;
begin
  Snapshot := CurrentSnapshot;
  ErrorText := CurrentError;
  Loaded := HasSnapshot;
  Result := HasSnapshot and (CurrentError = '');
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
    CurrentError := #$FA#$DE#$C9#$D4#$D5#$D7#$C1#$DE' '#$CD#$C5#$D2#$C5#$D6#$A6' '#$CE#$C5' '#$D0#$A6#$C4#$CB#$CC#$C0#$DE#$C5#$CE#$CF'.';
    Exit(False);
  end;
  ErrorText := '';
  if not ReaderProc(Fresh, ErrorText) then
  begin
    CurrentError := Copy(ErrorText, 1, 127);
    if CurrentError = '' then
      CurrentError := #$EE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$D4#$C9' '#$D3#$D4#$C1#$CE' '#$CD#$C5#$D2#$C5#$D6#$A6'.';
    Exit(False);
  end;
  if (Fresh.Count < 0) or (Fresh.Count > NetworkInterfacesMax) or
     (Fresh.AddrCount < 0) or (Fresh.AddrCount > NetworkInterfacesMax) then
  begin
    CurrentError := #$FA#$DE#$C9#$D4#$D5#$D7#$C1#$DE' '#$D0#$CF#$D7#$C5#$D2#$CE#$D5#$D7' '#$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C9#$CA' '#$D3#$D4#$C1#$CE' '#$CD#$C5#$D2#$C5#$D6#$A6'.';
    Exit(False);
  end;
  CurrentSnapshot := Fresh;
  HasSnapshot := True;
  Result := True;
end;

function ExecuteNetworkAction(OwnerContext, ActionIndex: LongInt): Boolean;
var
  Action: TActionSpec;
  Source: TActionSource;
  Error: TActionError;
begin
  Result := False;
  if (OwnerContext <> Me) or
     not AppKronaReadAction(ActionIndex, Action) or
     (Action.Identifier <> NetworkActionRefresh) then
    Exit;
  if not ActionSourceCreate(askDevice, NetworkSourceId, Source, Error) or
     not ActionSourceEqual(Action.Source, Source) then
    Exit;
  NetworkRefresh;
  Result := True;
end;

function InterfaceState(const State: string): string;
begin
  if State = 'up' then
    Result := #$D0#$D2#$C1#$C3#$C0#$A4''
  else if State = 'down' then
    Result := #$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF''
  else
    Result := #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$CF'';
end;

procedure Draw(var G: TCellGrid);
var
  I, N: LongInt;
  Line: string;
begin
  GridClear(G);
  GridText(G, 0, 0, #$ED#$C5#$D2#$C5#$D6#$C1' - '#$D3#$D4#$C1#$CE' '#$A6#$CE#$D4#$C5#$D2#$C6#$C5#$CA#$D3#$A6#$D7'', 0);
  if not HasSnapshot then
  begin
    if CurrentError = '' then
      GridText(G, 0, 2, #$F3#$D4#$C1#$CE' '#$DD#$C5' '#$CE#$C5' '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$CE#$CF'.', 0)
    else
    begin
      GridText(G, 0, 2, #$F3#$D4#$C1#$CE' '#$CD#$C5#$D2#$C5#$D6#$A6' '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CA':', AttrInverse);
      GridText(G, 0, 4, CurrentError, 0);
    end;
    GridText(G, 0, 6, #$EF#$CE#$CF#$D7#$A6#$D4#$D8' '#$D3#$D4#$C1#$CE' '#$DE#$C5#$D2#$C5#$DA' '#$CD#$C5#$CE#$C0' "'#$ED#$C5#$D2#$C5#$D6#$C1'".', 0);
    Exit;
  end;
  if CurrentSnapshot.Count = 0 then
    GridText(G, 0, 2, #$ED#$C5#$D2#$C5#$D6#$C5#$D7#$C9#$C8' '#$A6#$CE#$D4#$C5#$D2#$C6#$C5#$CA#$D3#$A6#$D7' '#$CE#$C5' '#$D7#$C9#$D1#$D7#$CC#$C5#$CE#$CF'.', 0);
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
    GridText(G, 0, 11, #$E1#$C4#$D2#$C5#$D3#$C9' IPv4:', AttrDim);
    for I := 0 to CurrentSnapshot.AddrCount - 1 do
      GridText(G, 0, 12 + I, string(CurrentSnapshot.Addr[I]), 0);
  end;
  GridText(G, 0, 15, #$B6#$CE#$D4#$C5#$D2#$C6#$C5#$CA#$D3#$A6#$D7': ' +
    OsIntToStr(CurrentSnapshot.Count) + ', '#$C1#$C4#$D2#$C5#$D3' IPv4: ' +
    OsIntToStr(CurrentSnapshot.AddrCount) + '. '#$EC#$C9#$DB#$C5' '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4'.', AttrDim);
end;

function NetworkRegister: LongInt;
var
  Source: TActionSource;
  Spec: TActionSpec;
  Error: TActionError;
begin
  if Me >= 0 then
    Exit(Me);
  Me := AppDefine(#$ED#$C5#$D2#$C5#$D6#$C1'', 58, 17, @Draw);
  if Me < 0 then
    Exit(Me);
  if not ActionSourceCreate(askDevice, NetworkSourceId, Source, Error) then
    Exit(-1);
  Spec := Default(TActionSpec);
  Spec.Identifier := NetworkActionRefresh;
  Spec.Caption := #$EF#$CE#$CF#$D7#$C9#$D4#$C9' '#$D3#$D4#$C1#$CE' '#$CD#$C5#$D2#$C5#$D6#$A6'';
  Spec.Availability := aaEnabled;
  Spec.Group := 'device';
  Spec.Order := 20;
  Spec.Contexts := [acWindow];
  if not AppKronaConnectSource(Source, [Spec], Me,
    @ExecuteNetworkAction, Error) then
    Exit(-1);
  if not AppAddSource(Me, Source) then
    Exit(-1);
  if not AppActionBind(Me, NetworkActionRefresh, #$ED#$C5#$D2#$C5#$D6#$C1'', nil) then
    Exit(-1);
  Result := Me;
end;

end.
