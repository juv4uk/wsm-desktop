{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{
  План установки з ман╕феста Bazar (#1652): лише ДАН╤.

  Н╕чого не в╕дкрива╓ й не пише: н╕ образ, н╕ пристр╕й. Вх╕д це п╕дтверджен╕ факти (ц╕ль-образ,
  ╖╖ ╕дентичн╕сть, прошивка, клас процесора, перев╕рен╕ пакети), вих╕д це канон╕чний текст плану
  та його SHA-256. Однаков╕ входи дають байт-╕дентичний план; будь-який хибний, неповний чи
  двозначний вх╕д це в╕дмова з причиною, а не припущення.

  Порядок в╕дмов ╕де в╕д найнебезпечн╕шого: спершу ц╕ль (блоковий пристр╕й ╕ не-звичайний файл
  в╕дхиляються до всього ╕ншого), дал╕ ╕дентичн╕сть, апаратн╕ факти, розм╕р, пакети.

  Згода прив'язана до ╕дентичност╕ ц╕л╕ ТА digest точного плану, а не до рядка шляху: зм╕на
  нос╕я, його ╕дентичност╕ чи плану робить стару згоду нед╕йсною. Фази йдуть строго по порядку
  (observe, plan, consent, apply, verify): постумови перев╕ряються лише п╕сля д╕╖.

  Модуль не склада╓ команд запису й не в╕дкрива╓ жодного пристрою. Writer (#1653) мусить
  викликати InstallPlanMayApply перед будь-яким записом; запис дозволено лише у звичайн╕ файли-образи.
}
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}
unit bazar_install_plan;

interface

const
  PlanPackageMax = 256;
  PlanEspMib = 512;
  PlanBiosBootMib = 1;
  PlanMinRootMib = 12 * 1024;
  PlanPackageSizeMax = Int64(4) * 1024 * 1024 * 1024;

type
  TPlanPackage = record
    Id: string;          { ╕м'я-верс╕я-7hex }
    Sha256: string;      { hex, SHA-256 нестисненого NAR }
    Size: Int64;         { NarSize, байти }
  end;

  TPlanInput = record
    TargetPath: string;        { файл-образ; блоковий пристр╕й в╕дхиля╓ться }
    TargetIdentity: string;    { п╕дтверджений факт про ц╕ль, не basename шляху }
    TargetSizeBytes: Int64;
    Firmware: string;          { uefi або bios }
    CpuLevel: Byte;            { 1..4 }
    HwReportConfirmed: Boolean; { факти з wsm.hwreport справд╕ отримано }
    ManifestGeneration: Int64;
    ManifestSha256: string;
    PackageCount: LongInt;
    Packages: array[0..PlanPackageMax - 1] of TPlanPackage;
  end;

  TInstallPlan = record
    Text: string;              { канон╕чний текст, рядки через #10 }
    Digest: string;            { 'sha256:' + 64 hex }
    TargetIdentity: string;
    TargetPath: string;
    PackageCount: LongInt;
  end;

  TPlanPhase = (ppObserved, ppPlanned, ppConsented, ppApplied, ppVerified);

{ Порожн╕й ErrorText не бува╓ при False. Plan порожн╕й при в╕дмов╕. }
function InstallPlanBuild(const Input: TPlanInput; out Plan: TInstallPlan;
  out ErrorText: string): Boolean;

{ Токен згоди: SHA-256 в╕д ╕дентичност╕ ц╕л╕ й digest плану. }
function InstallPlanConsent(const Plan: TInstallPlan; const CurrentIdentity: string): string;
function InstallPlanConsentValid(const Plan: TInstallPlan; const CurrentIdentity,
  Token: string): Boolean;

{ Р╕вно наступна фаза; пропуск ╕ повернення назад в╕дхиляються. }
function InstallPlanAdvance(var Phase: TPlanPhase; Next: TPlanPhase;
  out ErrorText: string): Boolean;

{ ╢дин╕ ворота перед записом: фаза "згоду дано", згода чинна для ПОТОЧНО╥ ╕дентичност╕ ц╕л╕,
  digest плану зб╕га╓ться з тим, що показано. ╤накше запис заборонено. }
function InstallPlanMayApply(const Plan: TInstallPlan; Phase: TPlanPhase;
  const CurrentIdentity, Token, ShownDigest: string; out ErrorText: string): Boolean;

{ Ц╕ль-образ можна т╕льки як звичайний файл: чи схожий шлях на пристр╕й. }
function InstallPlanPathIsDevice(const Path: string): Boolean;

implementation

uses
  SysUtils, bazar_sha256;

function HasControl(const S: string): Boolean;
var
  I: LongInt;
begin
  for I := 1 to Length(S) do
    if (S[I] < ' ') or (S[I] = #127) then
      Exit(True);
  Result := False;
end;

function IsHex64(const S: string): Boolean;
var
  I: LongInt;
begin
  Result := Length(S) = 64;
  if not Result then
    Exit;
  for I := 1 to 64 do
    if not (S[I] in ['0'..'9', 'a'..'f']) then
      Exit(False);
end;

function ValidId(const Id: string): Boolean;
var
  I: LongInt;
begin
  { ╕м'я-верс╕я-7hex: л╕тери, цифри, . _ + - ; не порожн╓, не прихований }
  Result := (Length(Id) >= 9) and (Length(Id) <= 99) and (Id[1] <> '.') and (Id[1] <> '-');
  if not Result then
    Exit;
  for I := 1 to Length(Id) do
    if not (Id[I] in ['a'..'z', 'A'..'Z', '0'..'9', '.', '_', '+', '-']) then
      Exit(False);
  if Id[Length(Id) - 7] <> '-' then
    Exit(False);
  for I := Length(Id) - 6 to Length(Id) do
    if not (Id[I] in ['0'..'9', 'a'..'f']) then
      Exit(False);
end;

function InstallPlanPathIsDevice(const Path: string): Boolean;
var
  L: string;
begin
  L := LowerCase(Path);
  Result := (Copy(L, 1, 5) = '/dev/') or (Copy(L, 1, 4) = '\\.\') or
    (Copy(L, 1, 4) = '//./') or (Pos('physicaldrive', L) > 0) or
    (Copy(L, 1, 5) = '/proc') or (Copy(L, 1, 4) = '/sys') or
    (Copy(L, 1, 8) = '\device\') or (Copy(L, 1, 11) = '/run/media/');
end;

function UIntText(V: Int64): string;
begin
  Result := IntToStr(V);
end;

function InstallPlanBuild(const Input: TPlanInput; out Plan: TInstallPlan;
  out ErrorText: string): Boolean;
var
  I, J, Kernel, Cursor: LongInt;
  Sum, RootBytes: Int64;
  Text, FirstPart: string;
begin
  Result := False;
  ErrorText := '';
  Plan.Text := '';
  Plan.Digest := '';
  Plan.TargetIdentity := '';
  Plan.TargetPath := '';
  Plan.PackageCount := 0;

  { 1. Ц╕ль. }
  if Input.TargetPath = '' then
  begin
    ErrorText := 'ц╕ль не обрано';
    Exit;
  end;
  if HasControl(Input.TargetPath) then
  begin
    ErrorText := 'шлях ц╕л╕ м╕стить керувальн╕ символи';
    Exit;
  end;
  if InstallPlanPathIsDevice(Input.TargetPath) then
  begin
    ErrorText := 'ц╕ль "' + Input.TargetPath +
      '" схожа на пристр╕й: план складають лише для файла-образу';
    Exit;
  end;
  if (Pos('/../', '/' + Input.TargetPath + '/') > 0) or
     (Input.TargetPath[Length(Input.TargetPath)] in ['/', '\']) then
  begin
    ErrorText := 'шлях ц╕л╕ ма╓ бути точним файлом без ".." ╕ без к╕нцевого розд╕льника';
    Exit;
  end;
  if (Input.TargetIdentity = '') or HasControl(Input.TargetIdentity) or
     (Length(Input.TargetIdentity) > 200) then
  begin
    ErrorText := '╕дентичн╕сть ц╕л╕ не п╕дтверджена';
    Exit;
  end;

  { 2. Апаратн╕ факти. }
  if (Input.Firmware <> 'uefi') and (Input.Firmware <> 'bios') then
  begin
    ErrorText := 'прошивка нев╕дома: потр╕бно uefi або bios';
    Exit;
  end;
  if not Input.HwReportConfirmed then
  begin
    ErrorText := 'апаратного зв╕ту нема: плану не складено (NOT_VERIFIED)';
    Exit;
  end;
  if (Input.CpuLevel < 1) or (Input.CpuLevel > 4) then
  begin
    ErrorText := 'клас процесора нев╕домий: потр╕бно 1..4';
    Exit;
  end;

  { 3. Розм╕р ╕ розкладка. }
  if Input.Firmware = 'bios' then
    Cursor := 1 + PlanBiosBootMib
  else
    Cursor := 1 + PlanEspMib;
  if (Input.TargetSizeBytes <= 0) or
     (Input.TargetSizeBytes < (Int64(PlanMinRootMib) + Cursor) * 1024 * 1024) then
  begin
    ErrorText := 'ц╕ль замала: потр╕бно щонайменше ' + IntToStr(PlanMinRootMib + Cursor) + ' М╕Б';
    Exit;
  end;
  RootBytes := Input.TargetSizeBytes - Int64(Cursor) * 1024 * 1024;

  { 4. Ман╕фест ╕ пакети. }
  if Input.ManifestGeneration < 1 then
  begin
    ErrorText := 'покол╕ння ман╕феста ма╓ бути в╕д 1';
    Exit;
  end;
  if not IsHex64(Input.ManifestSha256) then
  begin
    ErrorText := 'SHA-256 ман╕феста ма╓ бути 64 hex малими л╕терами';
    Exit;
  end;
  if (Input.PackageCount < 1) or (Input.PackageCount > PlanPackageMax) then
  begin
    ErrorText := 'к╕льк╕сть пакет╕в ма╓ бути 1..' + IntToStr(PlanPackageMax);
    Exit;
  end;
  Sum := 0;
  Kernel := -1;
  for I := 0 to Input.PackageCount - 1 do
  begin
    with Input.Packages[I] do
    begin
      if not ValidId(Id) then
      begin
        ErrorText := 'пакет ' + IntToStr(I + 1) + ': некоректний ID';
        Exit;
      end;
      if not IsHex64(Sha256) then
      begin
        ErrorText := Id + ': SHA-256 ма╓ бути 64 hex малими л╕терами';
        Exit;
      end;
      if (Size < 1) or (Size > PlanPackageSizeMax) then
      begin
        ErrorText := Id + ': розм╕р поза межами 1..' + UIntText(PlanPackageSizeMax);
        Exit;
      end;
      if Copy(Id, Length(Id) - 7, 8) <> '-' + Copy(Sha256, 1, 7) then
      begin
        ErrorText := Id + ': 7 hex ID не зб╕гаються з SHA-256';
        Exit;
      end;
      Inc(Sum, Size);
      if Copy(Id, 1, 7) = 'kernel-' then
      begin
        if Kernel >= 0 then
        begin
          ErrorText := 'у ман╕фест╕ к╕лька пакет╕в kernel-: завантажувальний запис неоднозначний';
          Exit;
        end;
        Kernel := I;
      end;
    end;
    for J := 0 to I - 1 do
      if Input.Packages[J].Id = Input.Packages[I].Id then
      begin
        ErrorText := Input.Packages[I].Id + ': пакет повторю╓ться';
        Exit;
      end;
  end;
  if Kernel < 0 then
  begin
    ErrorText := 'у ман╕фест╕ нема пакета kernel-: завантажувати н╕чого';
    Exit;
  end;
  if Sum > RootBytes then
  begin
    ErrorText := 'пакети (' + UIntText(Sum) + ' байт) не вм╕щуються в кореневий розд╕л (' +
      UIntText(RootBytes) + ' байт)';
    Exit;
  end;

  { Канон╕чний текст: порядок ╕ формат ф╕ксован╕. Пакети лишаються в порядку розгортання,
    який дало перев╕рене джерело: порядок входить до плану. }
  if Input.Firmware = 'bios' then
    FirstPart := 'layout.1=1-' + IntToStr(Cursor) + ' М╕Б ef02 wsm-bios-boot'
  else
    FirstPart := 'layout.1=1-' + IntToStr(Cursor) + ' М╕Б ef00 wsm-esp';
  Text := 'wsm-install-plan=1' + #10 +
    'target.kind=image' + #10 +
    'target.path=' + Input.TargetPath + #10 +
    'target.identity=' + Input.TargetIdentity + #10 +
    'target.size=' + UIntText(Input.TargetSizeBytes) + #10 +
    'firmware=' + Input.Firmware + #10 +
    'cpu.level=' + IntToStr(Input.CpuLevel) + #10 +
    'manifest.generation=' + UIntText(Input.ManifestGeneration) + #10 +
    'manifest.sha256=' + Input.ManifestSha256 + #10 +
    FirstPart + #10 +
    'layout.2=' + IntToStr(Cursor) + ' М╕Б-к╕нець 8300 wsm-root' + #10 +
    'packages.count=' + IntToStr(Input.PackageCount) + #10;
  for I := 0 to Input.PackageCount - 1 do
    Text := Text + 'package.' + IntToStr(I + 1) + '=' + Input.Packages[I].Id + ' ' +
      Input.Packages[I].Sha256 + ' ' + UIntText(Input.Packages[I].Size) + #10;
  Text := Text + 'boot.kernel=' + Input.Packages[Kernel].Id + #10;

  Plan.Text := Text;
  Plan.Digest := 'sha256:' + Sha256String(Text);
  Plan.TargetIdentity := Input.TargetIdentity;
  Plan.TargetPath := Input.TargetPath;
  Plan.PackageCount := Input.PackageCount;
  Result := True;
end;

function InstallPlanConsent(const Plan: TInstallPlan; const CurrentIdentity: string): string;
begin
  if (Plan.Digest = '') or (CurrentIdentity = '') then
    Exit('');
  Result := Sha256String('wsm-install-consent=1' + #10 + CurrentIdentity + #10 + Plan.Digest);
end;

function InstallPlanConsentValid(const Plan: TInstallPlan; const CurrentIdentity,
  Token: string): Boolean;
var
  Expected: string;
begin
  Expected := InstallPlanConsent(Plan, CurrentIdentity);
  Result := (Expected <> '') and (Token = Expected) and
    (CurrentIdentity = Plan.TargetIdentity);
end;

function InstallPlanAdvance(var Phase: TPlanPhase; Next: TPlanPhase;
  out ErrorText: string): Boolean;
begin
  ErrorText := '';
  if Phase = ppVerified then
  begin
    ErrorText := 'сеанс уже завершено';
    Exit(False);
  end;
  if Ord(Next) <> Ord(Phase) + 1 then
  begin
    ErrorText := 'фази йдуть по порядку: п╕сля поточно╖ може бути лише наступна';
    Exit(False);
  end;
  Phase := Next;
  Result := True;
end;

function InstallPlanMayApply(const Plan: TInstallPlan; Phase: TPlanPhase;
  const CurrentIdentity, Token, ShownDigest: string; out ErrorText: string): Boolean;
begin
  Result := False;
  ErrorText := '';
  if Plan.Digest = '' then
    ErrorText := 'плану нема'
  else if Phase <> ppConsented then
    ErrorText := 'запис дозволено лише у фаз╕ "згоду дано"'
  else if ShownDigest <> Plan.Digest then
    ErrorText := 'показаний план не зб╕га╓ться з тим, що буде виконано'
  else if CurrentIdentity <> Plan.TargetIdentity then
    ErrorText := '╕дентичн╕сть ц╕л╕ зм╕нилася: згоду скасовано'
  else if not InstallPlanConsentValid(Plan, CurrentIdentity, Token) then
    ErrorText := 'згода нед╕йсна для цього плану й ц╕л╕'
  else
    Result := True;
end;

end.
