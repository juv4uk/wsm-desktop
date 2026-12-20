{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Розб╕р зв╕ту обладнання (схема 1.0.0, hardware-report) на чистому FPC, без Python.

  Чиста функц╕я над рядком: файл╕в не чита╓, н╕чого не запуска╓. Перев╕ря╓ те, що вимага╓
  docs/INSTALLER-HANDOFF.md #2.1: JSON чита╓ться повн╕стю, major-верс╕я схеми п╕дтримана,
  присутн╕ report_id, collected_at, environment, collectors, devices, privacy, а privacy
  не допуска╓ мереж╕ й чутливих ╕дентиф╕катор╕в. Що не в╕домо, те лиша╓ться порожн╕м.

  Св╕ж╕сть зв╕ту модуль НЕ доводить: ╖╖ гаранту╓ джерело (зв╕т у /run, який очища╓ться
  при кожному завантаженн╕, тобто той самий сеанс). Тому HwReportApply прийма╓ це
  твердження в╕д викликача, а не виводить ╕з часу.
}
unit vy_hw_report;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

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

{ '' якщо зв╕т придатний, ╕накше причина укра╖нською (що саме не так). }
function HwReportCheck(const Json: string; out Info: THwReportInfo): string;

{ Вносить зв╕т у зн╕мок. SameSession = True лише коли джерело саме доводить, що зв╕т з цього
  завантаження (наприклад, лежить у tmpfs /run); тод╕ зв╕т "св╕жий", ╕накше "застар╕лий". }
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
        Exit('JSON не чита╓ться повн╕стю');
    end;
    if (Data = nil) or (Data.JSONType <> jtObject) then
      Exit('зв╕т не ╓ JSON-об''╓ктом');
    Root := TJSONObject(Data);

    Info.SchemaVersion := ObjStr(Root, 'schema_version');
    if Info.SchemaVersion = '' then
      Exit('нема╓ schema_version');
    P := Pos('.', Info.SchemaVersion);
    if P = 0 then
      Major := Info.SchemaVersion
    else
      Major := Copy(Info.SchemaVersion, 1, P - 1);
    if Major <> '1' then
      Exit('неп╕дтримувана верс╕я схеми ' + Info.SchemaVersion + ' (потр╕бна 1.x)');

    Info.ReportId := ObjStr(Root, 'report_id');
    if Info.ReportId = '' then
      Exit('нема╓ report_id');
    if not IdOk(Info.ReportId) then
      Exit('report_id ма╓ неприпустимий вигляд');
    Info.CollectedAt := ObjStr(Root, 'collected_at');
    if Info.CollectedAt = '' then
      Exit('нема╓ collected_at');

    D := Root.Find('environment');
    if (D = nil) or (D.JSONType <> jtObject) then
      Exit('нема╓ environment');
    Env := TJSONObject(D);
    Info.Architecture := ObjStr(Env, 'architecture');
    Info.KernelRelease := ObjStr(Env, 'kernel_release');
    Info.BootMode := ObjStr(Env, 'boot_mode');
    Info.Virtualization := ObjStr(Env, 'virtualization');
    if (Info.Architecture = '') or (Info.KernelRelease = '') then
      Exit('в environment нема╓ architecture або kernel_release');
    if (Info.BootMode <> 'uefi') and (Info.BootMode <> 'bios') and (Info.BootMode <> 'unknown') then
      Exit('в environment boot_mode поза uefi/bios/unknown');

    D := Root.Find('collectors');
    if (D = nil) or (D.JSONType <> jtArray) then
      Exit('нема╓ collectors');
    D := Root.Find('devices');
    if (D = nil) or (D.JSONType <> jtArray) then
      Exit('нема╓ devices');
    Info.DeviceCount := TJSONArray(D).Count;

    D := Root.Find('privacy');
    if (D = nil) or (D.JSONType <> jtObject) then
      Exit('нема╓ privacy');
    Priv := TJSONObject(D);
    D := Priv.Find('network_upload_performed');
    if (D = nil) or (D.JSONType <> jtBoolean) or D.AsBoolean then
      Exit('privacy: зв╕т м╕г бути над╕сланий в мережу');
    D := Priv.Find('network_requests_performed');
    if (D = nil) or (D.JSONType <> jtBoolean) or D.AsBoolean then
      Exit('privacy: збирання робило мережев╕ запити');
    D := Priv.Find('sensitive_identifiers_included');
    if (D = nil) or (D.JSONType <> jtBoolean) or D.AsBoolean then
      Exit('privacy: у зв╕т╕ ╓ чутлив╕ ╕дентиф╕катори');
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
  Snap.ReportSource := 'hwcheck, ' + IntToStr(Info.DeviceCount) + ' PCI';
  if (Info.BootMode = 'uefi') or (Info.BootMode = 'bios') then
    Snap.Firmware := Info.BootMode;
end;

end.
