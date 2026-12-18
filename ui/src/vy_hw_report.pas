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

{$mode objfpc}{$H+}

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
        Exit('JSON '#$CE#$C5' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1' '#$D0#$CF#$D7#$CE#$A6#$D3#$D4#$C0'');
    end;
    if (Data = nil) or (Data.JSONType <> jtObject) then
      Exit(#$DA#$D7#$A6#$D4' '#$CE#$C5' '#$A4' JSON-'#$CF#$C2''''#$A4#$CB#$D4#$CF#$CD'');
    Root := TJSONObject(Data);

    Info.SchemaVersion := ObjStr(Root, 'schema_version');
    if Info.SchemaVersion = '' then
      Exit(#$CE#$C5#$CD#$C1#$A4' schema_version');
    P := Pos('.', Info.SchemaVersion);
    if P = 0 then
      Major := Info.SchemaVersion
    else
      Major := Copy(Info.SchemaVersion, 1, P - 1);
    if Major <> '1' then
      Exit(#$CE#$C5#$D0#$A6#$C4#$D4#$D2#$C9#$CD#$D5#$D7#$C1#$CE#$C1' '#$D7#$C5#$D2#$D3#$A6#$D1' '#$D3#$C8#$C5#$CD#$C9' ' + Info.SchemaVersion + ' ('#$D0#$CF#$D4#$D2#$A6#$C2#$CE#$C1' 1.x)');

    Info.ReportId := ObjStr(Root, 'report_id');
    if Info.ReportId = '' then
      Exit(#$CE#$C5#$CD#$C1#$A4' report_id');
    if not IdOk(Info.ReportId) then
      Exit('report_id '#$CD#$C1#$A4' '#$CE#$C5#$D0#$D2#$C9#$D0#$D5#$D3#$D4#$C9#$CD#$C9#$CA' '#$D7#$C9#$C7#$CC#$D1#$C4'');
    Info.CollectedAt := ObjStr(Root, 'collected_at');
    if Info.CollectedAt = '' then
      Exit(#$CE#$C5#$CD#$C1#$A4' collected_at');

    D := Root.Find('environment');
    if (D = nil) or (D.JSONType <> jtObject) then
      Exit(#$CE#$C5#$CD#$C1#$A4' environment');
    Env := TJSONObject(D);
    Info.Architecture := ObjStr(Env, 'architecture');
    Info.KernelRelease := ObjStr(Env, 'kernel_release');
    Info.BootMode := ObjStr(Env, 'boot_mode');
    Info.Virtualization := ObjStr(Env, 'virtualization');
    if (Info.Architecture = '') or (Info.KernelRelease = '') then
      Exit(#$D7' environment '#$CE#$C5#$CD#$C1#$A4' architecture '#$C1#$C2#$CF' kernel_release');
    if (Info.BootMode <> 'uefi') and (Info.BootMode <> 'bios') and (Info.BootMode <> 'unknown') then
      Exit(#$D7' environment boot_mode '#$D0#$CF#$DA#$C1' uefi/bios/unknown');

    D := Root.Find('collectors');
    if (D = nil) or (D.JSONType <> jtArray) then
      Exit(#$CE#$C5#$CD#$C1#$A4' collectors');
    D := Root.Find('devices');
    if (D = nil) or (D.JSONType <> jtArray) then
      Exit(#$CE#$C5#$CD#$C1#$A4' devices');
    Info.DeviceCount := TJSONArray(D).Count;

    D := Root.Find('privacy');
    if (D = nil) or (D.JSONType <> jtObject) then
      Exit(#$CE#$C5#$CD#$C1#$A4' privacy');
    Priv := TJSONObject(D);
    D := Priv.Find('network_upload_performed');
    if (D = nil) or (D.JSONType <> jtBoolean) or D.AsBoolean then
      Exit('privacy: '#$DA#$D7#$A6#$D4' '#$CD#$A6#$C7' '#$C2#$D5#$D4#$C9' '#$CE#$C1#$C4#$A6#$D3#$CC#$C1#$CE#$C9#$CA' '#$D7' '#$CD#$C5#$D2#$C5#$D6#$D5'');
    D := Priv.Find('network_requests_performed');
    if (D = nil) or (D.JSONType <> jtBoolean) or D.AsBoolean then
      Exit('privacy: '#$DA#$C2#$C9#$D2#$C1#$CE#$CE#$D1' '#$D2#$CF#$C2#$C9#$CC#$CF' '#$CD#$C5#$D2#$C5#$D6#$C5#$D7#$A6' '#$DA#$C1#$D0#$C9#$D4#$C9'');
    D := Priv.Find('sensitive_identifiers_included');
    if (D = nil) or (D.JSONType <> jtBoolean) or D.AsBoolean then
      Exit('privacy: '#$D5' '#$DA#$D7#$A6#$D4#$A6' '#$A4' '#$DE#$D5#$D4#$CC#$C9#$D7#$A6' '#$A6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$C9'');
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
