{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Host adapter for the read-only Shepherd status protocol. No service
  start/stop/restart command is sent from this unit.
}
unit vy_services_host;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

procedure ServicesHostBind;

implementation

uses
  vy_shepherd, vy_services_app;

function HostRead(out Snapshot: TServicesSnapshot;
  out ErrorText: string): Boolean;
var
  Source: TShList;
  I: LongInt;
begin
  Snapshot := Default(TServicesSnapshot);
  ErrorText := ShStatus(ShSocketPath, Source);
  if ErrorText <> '' then
    Exit(False);
  ShSort(Source);
  Snapshot.Count := Source.Count;
  Snapshot.Total := Source.Total;
  for I := 0 to Source.Count - 1 do
  begin
    Snapshot.Item[I].Name := Source.Item[I].Name;
    Snapshot.Item[I].Status := Source.Item[I].Status;
    Snapshot.Item[I].Failures := Source.Item[I].Failures;
    Snapshot.Item[I].OneShot := Source.Item[I].OneShot;
    Snapshot.Item[I].Respawn := Source.Item[I].Respawn;
    Snapshot.Item[I].Enabled := Source.Item[I].Enabled;
    Snapshot.Item[I].Transient := Source.Item[I].Transient;
    Snapshot.Item[I].MessageText := Source.Item[I].Msg;
  end;
  Result := True;
end;

procedure ServicesHostBind;
begin
  ServicesSetReader(@HostRead);
end;

end.
