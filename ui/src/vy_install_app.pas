{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Інсталятор як програма столу Вишні (ADR 0017): іконка «Інсталятор» відкриває вікно з кроками.

  Апаратний знімок надходить від host через абстрактний THwProvider. Цей модуль
  не читає /sys і не знає про JSON-парсери: тому той самий UI-код можна зібрати
  у host-програму й у freestanding-ядро. Якщо host не передав provider, інсталятор
  показує чесний стан «звіт відсутній». Плану й згоди цей модуль не створює.
  Сесія одна й статична: адреса її діалогу має лишатися стабільною, доки вікно існує.
}
unit vy_install_app;

{$mode objfpc}{$H+}

interface

uses
  vy_region, vy_wm, vy_install, vy_install_hw, vy_install_pkgs;

const
  AppInstaller = 6;   { номер програми в TWm.Apps }

{ Докази кроків зі знімка, який уже розібрав і перевірив FPC-код. План і згода не заповнюються:
  їх ще ніхто не склав, тож відповідні кроки лишаються закритими. }
procedure InstallerAppEvidenceFromHw(const Hw: THwSnapshot; var Ev: TInstallerEvidence);

{ Джерело пакетів покоління (лише показ): host підставляє читач перевіреного кешу, ядро нічого. }
procedure InstallerAppSetPackageProvider(Provider: TPkgProvider);
{ Зводить звіт провайдера до полів доказів для показу; nil лишає їх порожніми. }
procedure InstallerAppEvidenceFromPackages(Provider: TPkgProvider; var Ev: TInstallerEvidence);

{ Докази, які вікно справді отримує: знімок обладнання плюс пакети підключеного провайдера. }
procedure InstallerAppEvidenceCurrent(const Hw: THwSnapshot; var Ev: TInstallerEvidence);

{ Host володіє provider-ом і має тримати його живим; nil означає, що інвентаризації немає. }
procedure InstallerAppSetHardwareProvider(Provider: THwProvider);

{ Відкриває вікно інсталятора (або виносить наперед, якщо воно вже є). }
procedure InstallerAppOpen(var Wm: TWm; var Damage: TRegion);
{ Команда меню програми, узята з WmTakeAppCmd; False, якщо вона не для інсталятора. }
function InstallerAppCommand(var Wm: TWm; App, Cmd: LongInt; var Damage: TRegion): Boolean;
{ Кнопки діалогу; викликається після кожної події. }
procedure InstallerAppTake(var Wm: TWm; var Damage: TRegion);

implementation

uses
  SysUtils, vy_install_shell, vy_install_plan;

var
  Sess: TInstallerShellSession;
  Ready: Boolean = False;
  EvKey: string = '';
  AppHwProvider: THwProvider = nil;
  AppPkgProvider: TPkgProvider = nil;

procedure InstallerAppSetHardwareProvider(Provider: THwProvider);
begin
  AppHwProvider := Provider;
end;

procedure InstallerAppSetPackageProvider(Provider: TPkgProvider);
begin
  AppPkgProvider := Provider;
end;

procedure InstallerAppEvidenceFromHw(const Hw: THwSnapshot; var Ev: TInstallerEvidence);
begin
  InstallerEvidenceClear(Ev);
  Ev.ReportPresent := Hw.Report <> hrsMissing;
  Ev.ReportFresh := Hw.Report = hrsFresh;
  Ev.ReportId := Hw.ReportId;
  Ev.ReportSchemaVersion := Hw.SchemaVersion;
  Ev.ProfileSelected := Hw.ProfileSlug <> '';
  Ev.ProfileSlug := Hw.ProfileSlug;
  Ev.ProfileState := ipsNoProfile;
  if Ev.ProfileSelected then
  begin
    if not Hw.ProfileHasEvidence then
      Ev.ProfileState := ipsEvidenceMissing
    else if not Hw.ProfileMatchesReport then
      Ev.ProfileState := ipsUnmatched
    else
      Ev.ProfileState := ipsValidated;
  end;
  Ev.ProfileMatchesReport := Hw.ProfileMatchesReport;
  Ev.SelectedDiskIndex := Hw.SelectedDiskIndex;
  Ev.TargetIdentityCaptured := HwSelectedDiskAvailable(Hw);
  Ev.PlanPreviewAvailable := False;
  Ev.PlanSummary := '';
  Ev.PlanRefusal := '';
  { План розмітки складається лише для диска з підтвердженою ідентичністю. Це перегляд: нічого не
    виконується, а підтвердження (згоду) FPC не створює. }
  if Ev.TargetIdentityCaptured then
  begin
    Ev.PlanRefusal := InstallerPlanPreview(Hw, Hw.SelectedDiskIndex, Ev.PlanSummary, Ev.PlanDigest);
    Ev.PlanPreviewAvailable := Ev.PlanRefusal = '';
  end;
  Ev.KnownLimitationsCount := Length(Hw.KnownLimitations);
  Ev.NotAssessedCount := Length(Hw.NotAssessed);
end;

procedure InstallerAppEvidenceCurrent(const Hw: THwSnapshot; var Ev: TInstallerEvidence);
begin
  InstallerAppEvidenceFromHw(Hw, Ev);
  InstallerAppEvidenceFromPackages(AppPkgProvider, Ev);
end;

procedure InstallerAppEvidenceFromPackages(Provider: TPkgProvider; var Ev: TInstallerEvidence);
var
  R: TPkgReport;
begin
  Ev.PackagesAvailable := False;
  Ev.PackagesSummary := '';
  Ev.PackagesRefusal := '';
  if Provider = nil then
    Exit;
  R := PkgNormalize(Provider.Report);
  Ev.PackagesAvailable := R.Available;
  Ev.PackagesRefusal := R.Refusal;
  if R.Available then
    Ev.PackagesSummary := PkgSummaryText(R, 7);
end;

function EvidenceKey(const Hw: THwSnapshot): string;
begin
  Result := Hw.ReportId + '|' + IntToStr(Ord(Hw.Report)) + '|' + Hw.ProfileSlug + '|' +
    IntToStr(Ord(Hw.ProfileHasEvidence)) + IntToStr(Ord(Hw.ProfileMatchesReport)) + '|' +
    IntToStr(Hw.SelectedDiskIndex);
end;

procedure PushEvidenceFor(var Wm: TWm; var Damage: TRegion; const Hw: THwSnapshot);
var
  Ev: TInstallerEvidence;
begin
  EvKey := EvidenceKey(Hw);
  InstallerAppEvidenceCurrent(Hw, Ev);
  InstallerShellSetEvidence(Wm, Sess, Ev, Damage);
end;

procedure PushEvidence(var Wm: TWm; var Damage: TRegion; Force: Boolean);
begin
  if (not Force) and (EvidenceKey(Sess.Hw) = EvKey) then
    Exit;
  PushEvidenceFor(Wm, Damage, Sess.Hw);
end;

procedure InstallerAppOpen(var Wm: TWm; var Damage: TRegion);
var
  Evidence: TInstallerEvidence;
begin
  if Ready and Sess.Attached and (WmFindApp(Wm, AppInstaller) >= 0) then
  begin
    WmRaiseApp(Wm, AppInstaller, Damage);
    Exit;
  end;
  InstallerEvidenceClear(Evidence);
  InstallerShellInit(Sess, Evidence);
  InstallerShellSetHardwareFromProvider(Sess, AppHwProvider);
  Ready := InstallerShellAttach(Wm, Sess, AppInstaller, Damage);
  if Ready then
    PushEvidence(Wm, Damage, True);
end;

function InstallerAppCommand(var Wm: TWm; App, Cmd: LongInt; var Damage: TRegion): Boolean;
begin
  Result := Ready and (App = AppInstaller) and
    InstallerShellDispatchAppCommand(Wm, Sess, App, Cmd, Damage);
end;

procedure InstallerAppTake(var Wm: TWm; var Damage: TRegion);
var
  Idx: LongInt;
  Hw: THwSnapshot;
begin
  if not Ready then
    Exit;
  if WmFindApp(Wm, AppInstaller) < 0 then
  begin
    Sess.Attached := False;
    Ready := False;
    Exit;
  end;
  InstallerShellConsumeDialogResult(Wm, Sess, Damage);
  { Диск, який людина виділила в списку, стає вибраною ціллю; докази оновлюються нижче. }
  Idx := InstallerShellSelectedDiskIndex(Sess);
  if (Idx >= 0) and (Idx <> Sess.Hw.SelectedDiskIndex) then
  begin
    Hw := Sess.Hw;
    Hw.SelectedDiskIndex := Idx;
    PushEvidenceFor(Wm, Damage, Hw);
    InstallerShellUpdateHardware(Wm, Sess, Hw, Damage);
  end;
  PushEvidence(Wm, Damage, False);
end;

end.
