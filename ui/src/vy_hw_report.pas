{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Розбір звіту обладнання 1.x (зокрема 1.1.0) на чистому FPC, без Python.

  Чиста функція над рядком: файлів не читає, нічого не запускає. Перевіряє те, що вимагає
  docs/INSTALLER-HANDOFF.md #2.1: JSON читається повністю, major-версія схеми підтримана,
  присутні report_id, collected_at, environment, collectors, devices, privacy, а privacy
  не допускає мережі й чутливих ідентифікаторів. Що не відомо, те лишається порожнім.

  Свіжість звіту модуль НЕ доводить: її гарантує джерело (звіт у /run, який очищається
  при кожному завантаженні, тобто той самий сеанс). Тому HwReportApply приймає це
  твердження від викликача, а не виводить із часу.
}
unit vy_hw_report;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_install_hw;

type
  THwReportInfo = record
    SchemaVersion: string;
    ReportId: string;
    CollectedAt: string;
    Architecture: string;
    KernelRelease: string;
    BootMode: string;       { uefi / bios / unknown }
    Virtualization: string;
    DeviceCount: LongInt;
  end;

{ '' якщо звіт придатний, інакше причина українською (що саме не так). }
function HwReportCheck(const Json: string; var Info: THwReportInfo): string;

{ Вносить звіт у знімок. SameSession = True лише коли джерело саме доводить, що звіт з цього
  завантаження (наприклад, лежить у tmpfs /run); тоді звіт "свіжий", інакше "застарілий". }
procedure HwReportApply(const Info: THwReportInfo; SameSession: Boolean; var Snap: THwSnapshot);

implementation

uses
  SysUtils, fpjson, jsonparser, vy_mcp_host;

function ObjStr(O: TJSONObject; const Key: string): string;
var
  D: TJSONData;
begin
  ObjStr := '';
  D := O.Find(Key);
  if (D <> nil) and (D.JSONType = jtString) then
    ObjStr := D.AsString;
end;

function IdOk(const S: string): Boolean;
var
  I: LongInt;
begin
  IdOk := (Length(S) >= 16) and (Length(S) <= 80);
  if not IdOk then
    Exit;
  for I := 1 to Length(S) do
    if not (S[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_', '-']) then
      Exit(False);
end;

function HwReportCheck(const Json: string; var Info: THwReportInfo): string;
var
  Data: TJSONData;
  Root, Env, Priv: TJSONObject;
  D: TJSONData;
  Major: string;
  P: LongInt;
begin
  Info := Default(THwReportInfo);
  HwReportCheck := '';
  Data := nil;
  if not JsonWellFormed(Json) then
    begin
      Data.Free;
      Exit('JSON не читається повністю');
    end;
  Data := GetJSON(Json);
    if (Data = nil) or (Data.JSONType <> jtObject) then
      begin
        Data.Free;
        Exit('звіт не є JSON-об''єктом');
      end;
    Root := TJSONObject(Data);

    Info.SchemaVersion := ObjStr(Root, 'schema_version');
    if Info.SchemaVersion = '' then
      begin
        Data.Free;
        Exit('немає schema_version');
      end;
    P := Pos('.', Info.SchemaVersion);
    if P = 0 then
      Major := Info.SchemaVersion
    else
      Major := Copy(Info.SchemaVersion, 1, P - 1);
    if Major <> '1' then
      begin
        Data.Free;
        Exit('непідтримувана версія схеми ' + Info.SchemaVersion + ' (потрібна 1.x)');
      end;

    Info.ReportId := ObjStr(Root, 'report_id');
    if Info.ReportId = '' then
      begin
        Data.Free;
        Exit('немає report_id');
      end;
    if not IdOk(Info.ReportId) then
      begin
        Data.Free;
        Exit('report_id має неприпустимий вигляд');
      end;
    Info.CollectedAt := ObjStr(Root, 'collected_at');
    if Info.CollectedAt = '' then
      begin
        Data.Free;
        Exit('немає collected_at');
      end;

    D := Root.Find('environment');
    if (D = nil) or (D.JSONType <> jtObject) then
      begin
        Data.Free;
        Exit('немає environment');
      end;
    Env := TJSONObject(D);
    Info.Architecture := ObjStr(Env, 'architecture');
    Info.KernelRelease := ObjStr(Env, 'kernel_release');
    Info.BootMode := ObjStr(Env, 'boot_mode');
    Info.Virtualization := ObjStr(Env, 'virtualization');
    if (Info.Architecture = '') or (Info.KernelRelease = '') then
      begin
        Data.Free;
        Exit('в environment немає architecture або kernel_release');
      end;
    if (Info.BootMode <> 'uefi') and (Info.BootMode <> 'bios') and (Info.BootMode <> 'unknown') then
      begin
        Data.Free;
        Exit('в environment boot_mode поза uefi/bios/unknown');
      end;

    D := Root.Find('collectors');
    if (D = nil) or (D.JSONType <> jtArray) then
      begin
        Data.Free;
        Exit('немає collectors');
      end;
    D := Root.Find('devices');
    if (D = nil) or (D.JSONType <> jtArray) then
      begin
        Data.Free;
        Exit('немає devices');
      end;
    Info.DeviceCount := TJSONArray(D).Count;

    D := Root.Find('privacy');
    if (D = nil) or (D.JSONType <> jtObject) then
      begin
        Data.Free;
        Exit('немає privacy');
      end;
    Priv := TJSONObject(D);
    D := Priv.Find('network_upload_performed');
    if (D = nil) or (D.JSONType <> jtBoolean) or D.AsBoolean then
      begin
        Data.Free;
        Exit('privacy: звіт міг бути надісланий в мережу');
      end;
    D := Priv.Find('network_requests_performed');
    if (D = nil) or (D.JSONType <> jtBoolean) or D.AsBoolean then
      begin
        Data.Free;
        Exit('privacy: збирання робило мережеві запити');
      end;
    D := Priv.Find('sensitive_identifiers_included');
    if (D = nil) or (D.JSONType <> jtBoolean) or D.AsBoolean then
      begin
        Data.Free;
        Exit('privacy: у звіті є чутливі ідентифікатори');
      end;
  Data.Free;
end;

procedure HwReportApply(const Info: THwReportInfo; SameSession: Boolean; var Snap: THwSnapshot);
begin
  if SameSession then
    Snap.Report := hrsFresh
  else
    Snap.Report := hrsStale;
  Snap.ReportId := Info.ReportId;
  Snap.SchemaVersion := Info.SchemaVersion;
  Snap.ReportSource := 'hardware report, ' + IntToStr(Info.DeviceCount) + ' device records';
  if (Info.BootMode = 'uefi') or (Info.BootMode = 'bios') then
    Snap.Firmware := Info.BootMode;
end;

end.
