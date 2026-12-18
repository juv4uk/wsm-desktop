{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Host adapter for read-only network status. System paths and SysUtils
  stay outside the shared interface program.
}
unit vy_network_host;

{$mode objfpc}{$H+}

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
    ErrorText := #$E8#$CF#$D3#$D4' '#$D0#$CF#$D7#$C5#$D2#$CE#$D5#$D7' '#$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$D5' '#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8' '#$CD#$C5#$D2#$C5#$D6#$C5#$D7#$C9#$C8' '#$DA#$C1#$D0#$C9#$D3#$A6#$D7'.';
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
