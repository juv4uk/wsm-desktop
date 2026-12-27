{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  План установки з маніфеста Bazar (#1652): лише ДАНІ.

  Нічого не відкриває й не пише: ні образ, ні пристрій. Вхід це підтверджені факти (ціль-образ,
  її ідентичність, прошивка, клас процесора, перевірені пакети), вихід це канонічний текст плану
  та його SHA-256. Однакові входи дають байт-ідентичний план; будь-який хибний, неповний чи
  двозначний вхід це відмова з причиною, а не припущення.

  Порядок відмов іде від найнебезпечнішого: спершу ціль (блоковий пристрій і не-звичайний файл
  відхиляються до всього іншого), далі ідентичність, апаратні факти, розмір, пакети.

  Згода прив'язана до ідентичності цілі ТА digest точного плану, а не до рядка шляху: зміна
  носія, його ідентичності чи плану робить стару згоду недійсною. Фази йдуть строго по порядку
  (observe, plan, consent, apply, verify): постумови перевіряються лише після дії.

  Модуль не складає команд запису й не відкриває жодного пристрою. Writer (#1653) мусить
  викликати InstallPlanMayApply перед будь-яким записом; запис дозволено лише у звичайні файли-образи.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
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
    Id: string;          { ім'я-версія-7hex }
    Sha256: string;      { hex, SHA-256 нестисненого NAR }
    Size: Int64;         { NarSize, байти }
  end;

  TPlanInput = record
    TargetPath: string;        { файл-образ; блоковий пристрій відхиляється }
    TargetIdentity: string;    { підтверджений факт про ціль, не basename шляху }
    TargetSizeBytes: Int64;
    Firmware: string;          { uefi або bios }
    CpuLevel: Byte;            { 1..4 }
    HwReportConfirmed: Boolean; { факти з wsm.hwreport справді отримано }
    ManifestGeneration: Int64;
    ManifestSha256: string;
    PackageCount: LongInt;
    Packages: array[0..PlanPackageMax - 1] of TPlanPackage;
  end;

  TInstallPlan = record
    Text: string;              { канонічний текст, рядки через #10 }
    Digest: string;            { 'sha256:' + 64 hex }
    TargetIdentity: string;
    TargetPath: string;
    PackageCount: LongInt;
  end;

  TPlanPhase = (ppObserved, ppPlanned, ppConsented, ppApplied, ppVerified);

{ Порожній ErrorText не буває при False. Plan порожній при відмові. }
function InstallPlanBuild(const Input: TPlanInput; var Plan: TInstallPlan;
  var ErrorText: string): Boolean;

{ Токен згоди: SHA-256 від ідентичності цілі й digest плану. }
function InstallPlanConsent(const Plan: TInstallPlan; const CurrentIdentity: string): string;
function InstallPlanConsentValid(const Plan: TInstallPlan; const CurrentIdentity,
  Token: string): Boolean;

{ Рівно наступна фаза; пропуск і повернення назад відхиляються. }
function InstallPlanAdvance(var Phase: TPlanPhase; Next: TPlanPhase;
  var ErrorText: string): Boolean;

{ Єдині ворота перед записом: фаза "згоду дано", згода чинна для ПОТОЧНОЇ ідентичності цілі,
  digest плану збігається з тим, що показано. Інакше запис заборонено. }
function InstallPlanMayApply(const Plan: TInstallPlan; Phase: TPlanPhase;
  const CurrentIdentity, Token, ShownDigest: string; var ErrorText: string): Boolean;

{ Ціль-образ можна тільки як звичайний файл: чи схожий шлях на пристрій. }
function InstallPlanPathIsDevice(const Path: string): Boolean;

implementation

uses
  SysUtils, bazar_sha256, bazar_hex;

function HasControl(const S: string): Boolean;
var
  I: LongInt;
begin
  for I := 1 to Length(S) do
    if (S[I] < ' ') or (S[I] = #127) then
      begin HasControl := True; Exit; end;
  HasControl := False;
end;

function IsHex64(const S: string): Boolean;
begin
  { Лише малі літери й рівно 64 символи - як було. }
  IsHex64 := IsHexLen(S, HexDigestLen, False);
end;

function ValidId(const Id: string): Boolean;
var
  I: LongInt;
begin
  { ім'я-версія-7hex: літери, цифри, . _ + - ; не порожнє, не прихований }
  ValidId := (Length(Id) >= 9) and (Length(Id) <= 99) and (Id[1] <> '.') and (Id[1] <> '-');
  if not ValidId then
    Exit;
  for I := 1 to Length(Id) do
    if not (Id[I] in ['a'..'z', 'A'..'Z', '0'..'9', '.', '_', '+', '-']) then
      begin ValidId := False; Exit; end;
  if Id[Length(Id) - 7] <> '-' then
    begin ValidId := False; Exit; end;
  for I := Length(Id) - 6 to Length(Id) do
    if not (Id[I] in ['0'..'9', 'a'..'f']) then
      begin ValidId := False; Exit; end;
end;

function InstallPlanPathIsDevice(const Path: string): Boolean;
var
  L: string;
begin
  L := LowerCase(Path);
  InstallPlanPathIsDevice := (Copy(L, 1, 5) = '/dev/') or (Copy(L, 1, 4) = '\\.\') or
    (Copy(L, 1, 4) = '//./') or (Pos('physicaldrive', L) > 0) or
    (Copy(L, 1, 5) = '/proc') or (Copy(L, 1, 4) = '/sys') or
    (Copy(L, 1, 8) = '\device\') or (Copy(L, 1, 11) = '/run/media/');
end;

function UIntText(V: Int64): string;
begin
  UIntText := IntToStr(V);
end;

function InstallPlanBuild(const Input: TPlanInput; var Plan: TInstallPlan;
  var ErrorText: string): Boolean;
var
  I, J, Kernel, Cursor: LongInt;
  Sum, RootBytes: Int64;
  Text, FirstPart: string;
begin
  InstallPlanBuild := False;
  ErrorText := '';
  Plan.Text := '';
  Plan.Digest := '';
  Plan.TargetIdentity := '';
  Plan.TargetPath := '';
  Plan.PackageCount := 0;

  { 1. Ціль. }
  if Input.TargetPath = '' then
  begin
    ErrorText := 'ціль не обрано';
    Exit;
  end;
  if HasControl(Input.TargetPath) then
  begin
    ErrorText := 'шлях цілі містить керувальні символи';
    Exit;
  end;
  if InstallPlanPathIsDevice(Input.TargetPath) then
  begin
    ErrorText := 'ціль "' + Input.TargetPath +
      '" схожа на пристрій: план складають лише для файла-образу';
    Exit;
  end;
  if (Pos('/../', '/' + Input.TargetPath + '/') > 0) or
     (Input.TargetPath[Length(Input.TargetPath)] in ['/', '\']) then
  begin
    ErrorText := 'шлях цілі має бути точним файлом без ".." і без кінцевого роздільника';
    Exit;
  end;
  if (Input.TargetIdentity = '') or HasControl(Input.TargetIdentity) or
     (Length(Input.TargetIdentity) > 200) then
  begin
    ErrorText := 'ідентичність цілі не підтверджена';
    Exit;
  end;

  { 2. Апаратні факти. }
  if (Input.Firmware <> 'uefi') and (Input.Firmware <> 'bios') then
  begin
    ErrorText := 'прошивка невідома: потрібно uefi або bios';
    Exit;
  end;
  if not Input.HwReportConfirmed then
  begin
    ErrorText := 'апаратного звіту нема: плану не складено (NOT_VERIFIED)';
    Exit;
  end;
  if (Input.CpuLevel < 1) or (Input.CpuLevel > 4) then
  begin
    ErrorText := 'клас процесора невідомий: потрібно 1..4';
    Exit;
  end;

  { 3. Розмір і розкладка. }
  if Input.Firmware = 'bios' then
    Cursor := 1 + PlanBiosBootMib
  else
    Cursor := 1 + PlanEspMib;
  if (Input.TargetSizeBytes <= 0) or
     (Input.TargetSizeBytes < (Int64(PlanMinRootMib) + Cursor) * 1024 * 1024) then
  begin
    ErrorText := 'ціль замала: потрібно щонайменше ' + IntToStr(PlanMinRootMib + Cursor) + ' МіБ';
    Exit;
  end;
  RootBytes := Input.TargetSizeBytes - Int64(Cursor) * 1024 * 1024;

  { 4. Маніфест і пакети. }
  if Input.ManifestGeneration < 1 then
  begin
    ErrorText := 'покоління маніфеста має бути від 1';
    Exit;
  end;
  if not IsHex64(Input.ManifestSha256) then
  begin
    ErrorText := 'SHA-256 маніфеста має бути 64 hex малими літерами';
    Exit;
  end;
  if (Input.PackageCount < 1) or (Input.PackageCount > PlanPackageMax) then
  begin
    ErrorText := 'кількість пакетів має бути 1..' + IntToStr(PlanPackageMax);
    Exit;
  end;
  Sum := 0;
  Kernel := -1;
  for I := 0 to Input.PackageCount - 1 do
  begin
    if not ValidId(Input.Packages[I].Id) then
    begin
      ErrorText := 'пакет ' + IntToStr(I + 1) + ': некоректний ID';
      Exit;
    end;
    if not IsHex64(Input.Packages[I].Sha256) then
    begin
      ErrorText := Input.Packages[I].Id + ': SHA-256 має бути 64 hex малими літерами';
      Exit;
    end;
    if (Input.Packages[I].Size < 1) or (Input.Packages[I].Size > PlanPackageSizeMax) then
    begin
      ErrorText := Input.Packages[I].Id + ': розмір поза межами 1..' + UIntText(PlanPackageSizeMax);
      Exit;
    end;
    if Copy(Input.Packages[I].Id, Length(Input.Packages[I].Id) - 7, 8) <> '-' + Copy(Input.Packages[I].Sha256, 1, 7) then
    begin
      ErrorText := Input.Packages[I].Id + ': 7 hex ID не збігаються з SHA-256';
      Exit;
    end;
    Inc(Sum, Input.Packages[I].Size);
    if Copy(Input.Packages[I].Id, 1, 7) = 'kernel-' then
    begin
      if Kernel >= 0 then
      begin
        ErrorText := 'у маніфесті кілька пакетів kernel-: завантажувальний запис неоднозначний';
        Exit;
      end;
      Kernel := I;
    end;
    for J := 0 to I - 1 do
      if Input.Packages[J].Id = Input.Packages[I].Id then
      begin
        ErrorText := Input.Packages[I].Id + ': пакет повторюється';
        Exit;
      end;
  end;
  if Kernel < 0 then
  begin
    ErrorText := 'у маніфесті нема пакета kernel-: завантажувати нічого';
    Exit;
  end;
  if Sum > RootBytes then
  begin
    ErrorText := 'пакети (' + UIntText(Sum) + ' байт) не вміщуються в кореневий розділ (' +
      UIntText(RootBytes) + ' байт)';
    Exit;
  end;

  { Канонічний текст: порядок і формат фіксовані. Пакети лишаються в порядку розгортання,
    який дало перевірене джерело: порядок входить до плану. }
  if Input.Firmware = 'bios' then
    FirstPart := 'layout.1=1-' + IntToStr(Cursor) + ' МіБ ef02 wsm-bios-boot'
  else
    FirstPart := 'layout.1=1-' + IntToStr(Cursor) + ' МіБ ef00 wsm-esp';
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
    'layout.2=' + IntToStr(Cursor) + ' МіБ-кінець 8300 wsm-root' + #10 +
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
  InstallPlanBuild := True;
end;

function InstallPlanConsent(const Plan: TInstallPlan; const CurrentIdentity: string): string;
begin
  if (Plan.Digest = '') or (CurrentIdentity = '') then
    begin InstallPlanConsent := ''; Exit; end;
  InstallPlanConsent := Sha256String('wsm-install-consent=1' + #10 + CurrentIdentity + #10 + Plan.Digest);
end;

function InstallPlanConsentValid(const Plan: TInstallPlan; const CurrentIdentity,
  Token: string): Boolean;
var
  Expected: string;
begin
  Expected := InstallPlanConsent(Plan, CurrentIdentity);
  InstallPlanConsentValid := (Expected <> '') and (Token = Expected) and
    (CurrentIdentity = Plan.TargetIdentity);
end;

function InstallPlanAdvance(var Phase: TPlanPhase; Next: TPlanPhase;
  var ErrorText: string): Boolean;
begin
  ErrorText := '';
  if Phase = ppVerified then
  begin
    ErrorText := 'сеанс уже завершено';
    InstallPlanAdvance := False; Exit;
  end;
  if Ord(Next) <> Ord(Phase) + 1 then
  begin
    ErrorText := 'фази йдуть по порядку: після поточної може бути лише наступна';
    InstallPlanAdvance := False; Exit;
  end;
  Phase := Next;
  InstallPlanAdvance := True;
end;

function InstallPlanMayApply(const Plan: TInstallPlan; Phase: TPlanPhase;
  const CurrentIdentity, Token, ShownDigest: string; var ErrorText: string): Boolean;
begin
  InstallPlanMayApply := False;
  ErrorText := '';
  if Plan.Digest = '' then
    ErrorText := 'плану нема'
  else if Phase <> ppConsented then
    ErrorText := 'запис дозволено лише у фазі "згоду дано"'
  else if ShownDigest <> Plan.Digest then
    ErrorText := 'показаний план не збігається з тим, що буде виконано'
  else if CurrentIdentity <> Plan.TargetIdentity then
    ErrorText := 'ідентичність цілі змінилася: згоду скасовано'
  else if not InstallPlanConsentValid(Plan, CurrentIdentity, Token) then
    ErrorText := 'згода недійсна для цього плану й цілі'
  else
    InstallPlanMayApply := True;
end;

end.
