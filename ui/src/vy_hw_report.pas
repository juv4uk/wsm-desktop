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

{$mode fpc}{$modeswitch result}{$modeswitch out}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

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
function HwReportCheck(const Json: string; out Info: THwReportInfo): string;

{ Вносить звіт у знімок. SameSession = True лише коли джерело саме доводить, що звіт з цього
  завантаження (наприклад, лежить у tmpfs /run); тоді звіт "свіжий", інакше "застарілий". }
procedure HwReportApply(const Info: THwReportInfo; SameSession: Boolean; var Snap: THwSnapshot);

implementation

uses
  SysUtils, fpjson, jsonparser;

function ObjStr(O: TJSONObject; const Key: string): string;
var
  D: TJSONData;
begin
  Result := '';
  D := O.Find(Key);
  if (D <> nil) and (D.JSONType = jtString) then
    Result := D.AsString;
end;

function IdOk(const S: string): Boolean;
var
  I: LongInt;
begin
  Result := (Length(S) >= 16) and (Length(S) <= 80);
  if not Result then
    Exit;
  for I := 1 to Length(S) do
    if not (S[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_', '-']) then
      Exit(False);
end;

function HwReportCheck(const Json: string; out Info: THwReportInfo): string;
var
  Data: TJSONData;
  Root, Env, Priv: TJSONObject;
  D: TJSONData;
  Major: string;
  P: LongInt;
begin
  Info := Default(THwReportInfo);
  Result := '';
  Data := nil;
  try
    try
      Data := GetJSON(Json);
    except
      on Exception do
        Exit('JSON не читається повністю');
    end;
    if (Data = nil) or (Data.JSONType <> jtObject) then
      Exit('звіт не є JSON-об''єктом');
    Root := TJSONObject(Data);

    Info.SchemaVersion := ObjStr(Root, 'schema_version');
    if Info.SchemaVersion = '' then
      Exit('немає schema_version');
    P := Pos('.', Info.SchemaVersion);
    if P = 0 then
      Major := Info.SchemaVersion
    else
      Major := Copy(Info.SchemaVersion, 1, P - 1);
    if Major <> '1' then
      Exit('непідтримувана версія схеми ' + Info.SchemaVersion + ' (потрібна 1.x)');

    Info.ReportId := ObjStr(Root, 'report_id');
    if Info.ReportId = '' then
      Exit('немає report_id');
    if not IdOk(Info.ReportId) then
      Exit('report_id має неприпустимий вигляд');
    Info.CollectedAt := ObjStr(Root, 'collected_at');
    if Info.CollectedAt = '' then
      Exit('немає collected_at');

    D := Root.Find('environment');
    if (D = nil) or (D.JSONType <> jtObject) then
      Exit('немає environment');
    Env := TJSONObject(D);
    Info.Architecture := ObjStr(Env, 'architecture');
    Info.KernelRelease := ObjStr(Env, 'kernel_release');
    Info.BootMode := ObjStr(Env, 'boot_mode');
    Info.Virtualization := ObjStr(Env, 'virtualization');
    if (Info.Architecture = '') or (Info.KernelRelease = '') then
      Exit('в environment немає architecture або kernel_release');
    if (Info.BootMode <> 'uefi') and (Info.BootMode <> 'bios') and (Info.BootMode <> 'unknown') then
      Exit('в environment boot_mode поза uefi/bios/unknown');

    D := Root.Find('collectors');
    if (D = nil) or (D.JSONType <> jtArray) then
      Exit('немає collectors');
    D := Root.Find('devices');
    if (D = nil) or (D.JSONType <> jtArray) then
      Exit('немає devices');
    Info.DeviceCount := TJSONArray(D).Count;

    D := Root.Find('privacy');
    if (D = nil) or (D.JSONType <> jtObject) then
      Exit('немає privacy');
    Priv := TJSONObject(D);
    D := Priv.Find('network_upload_performed');
    if (D = nil) or (D.JSONType <> jtBoolean) or D.AsBoolean then
      Exit('privacy: звіт міг бути надісланий в мережу');
    D := Priv.Find('network_requests_performed');
    if (D = nil) or (D.JSONType <> jtBoolean) or D.AsBoolean then
      Exit('privacy: збирання робило мережеві запити');
    D := Priv.Find('sensitive_identifiers_included');
    if (D = nil) or (D.JSONType <> jtBoolean) or D.AsBoolean then
      Exit('privacy: у звіті є чутливі ідентифікатори');
  finally
    Data.Free;
  end;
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
