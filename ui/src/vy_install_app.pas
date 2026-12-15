{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Інсталятор як програма столу Вишні (ADR 0017): іконка «Інсталятор» відкриває вікно з кроками.

  Лише показ: знімок обладнання береться з /sys (vy_hw_sysfs). Звіт і профіль розбирає й
  перевіряє той самий FPC-код (vy_hw_report, vy_hw_profile), тож «докази» для кроків
  будуються зі знімка тут же. Без звіту чи профілю інсталятор чесно зупиняється. Плану
  й згоди ще немає, тому ці кроки лишаються закритими. Нічого не пишеться на диск.
  Сесія одна й статична: адреса її діалогу має лишатися стабільною, доки вікно існує.
}
unit vy_install_app;

{$mode objfpc}{$H+}

interface

uses
  vy_region, vy_wm, vy_install, vy_install_hw;

const
  AppInstaller = 6;   { номер програми в TWm.Apps }

{ Докази кроків зі знімка, який уже розібрав і перевірив FPC-код. План і згода не заповнюються:
  їх ще ніхто не склав, тож відповідні кроки лишаються закритими. }
procedure InstallerAppEvidenceFromHw(const Hw: THwSnapshot; var Ev: TInstallerEvidence);

{ Відкриває вікно інсталятора (або виносить наперед, якщо воно вже є). }
procedure InstallerAppOpen(var Wm: TWm; var Damage: TRegion);
{ Команда меню програми, узята з WmTakeAppCmd; False, якщо вона не для інсталятора. }
function InstallerAppCommand(var Wm: TWm; App, Cmd: LongInt; var Damage: TRegion): Boolean;
{ Кнопки діалогу; викликається після кожної події. }
procedure InstallerAppTake(var Wm: TWm; var Damage: TRegion);

implementation

uses
  SysUtils, vy_hw_sysfs, vy_install_shell, vy_install_plan;

var
  Sess: TInstallerShellSession;
  Ready: Boolean = False;
  EvKey: string = '';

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
  { План розмітки складається лише для диска з підтвердженою ідентичністю. Це перегляд: нічого не
    виконується, а підтвердження (згоду) FPC не створює. }
  if Ev.TargetIdentityCaptured then
    if InstallerPlanPreview(Hw, Hw.SelectedDiskIndex, Ev.PlanSummary, Ev.PlanDigest) = '' then
      Ev.PlanPreviewAvailable := True
    else
    begin
      Ev.PlanSummary := '';
      Ev.PlanDigest := '';
    end;
  Ev.KnownLimitationsCount := Length(Hw.KnownLimitations);
  Ev.NotAssessedCount := Length(Hw.NotAssessed);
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
  InstallerAppEvidenceFromHw(Hw, Ev);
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
  Provider: THostHwProvider;
begin
  if Ready and Sess.Attached and (WmFindApp(Wm, AppInstaller) >= 0) then
  begin
    WmRaiseApp(Wm, AppInstaller, Damage);
    Exit;
  end;
  InstallerEvidenceClear(Evidence);
  InstallerShellInit(Sess, Evidence);
  Provider := THostHwProvider.Create;
  try
    InstallerShellSetHardwareFromProvider(Sess, Provider);
  finally
    Provider.Free;
  end;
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
