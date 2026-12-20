{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Host adapter for read-only network status. System paths and SysUtils
  stay outside the shared interface program.
}
unit vy_network_host;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

procedure NetworkHostBind;

implementation

uses
  vy_net, vy_network_app;

function HostRead(out Snapshot: TNetworkSnapshot;
  out ErrorText: string): Boolean;
var
  Source: TNetInfo;
  I: LongInt;
begin
  Snapshot := Default(TNetworkSnapshot);
  ErrorText := '';
  NetRead(Source);
  if (Source.Count < 0) or (Source.Count > NetworkInterfacesMax) or
     (Source.AddrCount < 0) or (Source.AddrCount > NetworkInterfacesMax) then
  begin
    ErrorText := 'Хост повернув некоректну к╕льк╕сть мережевих запис╕в.';
    Exit(False);
  end;
  Snapshot.Count := Source.Count;
  Snapshot.AddrCount := Source.AddrCount;
  for I := 0 to Source.Count - 1 do
  begin
    Snapshot.Iface[I].Name := Source.Iface[I].Name;
    Snapshot.Iface[I].State := Source.Iface[I].State;
    Snapshot.Iface[I].Mac := Source.Iface[I].Mac;
  end;
  for I := 0 to Source.AddrCount - 1 do
    Snapshot.Addr[I] := Source.Addr[I];
  Result := True;
end;

procedure NetworkHostBind;
begin
  NetworkSetReader(@HostRead);
end;

end.
