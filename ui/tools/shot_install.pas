{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Знімки кроків інсталятора Вишні для перегляду на хості (ADR 0017): shot_install <каталог>.
  Малює кожен крок у справжньому вікні Вишні під глобальним меню (vy_install_shell) і пише
  PBM. Дані СИНТЕТИЧНІ (SyntheticVerified та інші зі vy_install_hw), це перегляд малювання,
  а не перевірка встановлення: нічого не читає з машини, нічого не пише, крім PBM.
}
program shot_install;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  vy_wm_types,
  SysUtils, vy_region, vy_frame, vy_out, vy_wm, vy_install, vy_install_hw, vy_install_shell, cwstring, vy_wm_paint, vy_wm_core;

var
  OutDir: string;

procedure Evidence(var E: TInstallerEvidence; const Hw: THwSnapshot);
begin
  InstallerEvidenceClear(E);
  E.ReportPresent := Hw.Report <> hrsMissing;
  E.ReportFresh := Hw.Report = hrsFresh;
  E.ReportId := Hw.ReportId;
  E.ReportSchemaVersion := Hw.SchemaVersion;
  E.ProfileSelected := Hw.ProfileSlug <> '';
  if E.ProfileSelected then E.ProfileState := ipsValidated else E.ProfileState := ipsNoProfile;
  E.ProfileSlug := Hw.ProfileSlug;
  E.ProfileVendor := 'Synthetic';
  E.ProfileModel := 'Machine';
  E.ProfileMatchesReport := Hw.ProfileMatchesReport;
  E.ProfileMatchDetails := 'синтетичні дані';
  E.TargetIdentityCaptured := Hw.SelectedDiskIndex >= 0;
  E.SelectedDiskIndex := Hw.SelectedDiskIndex;
  E.PlanPreviewAvailable := Hw.ProfileSlug <> '';
  E.PlanDigest := 'synthetic-plan-digest';
  E.JournalAvailable := True;
  E.ConsentStepIndex := 0;
  E.ConsentStepPurpose := 'синтетичний крок';
  E.ConsentStepDigest := 'synthetic-step-digest';
  E.ConfirmedCount := 1;
  E.KnownLimitationsCount := 1;
  E.NotAssessedCount := 1;
  E.ConfirmedDetails := 'Синтетичні дані: перелік PCI';
  E.KnownLimitationsDetails := 'Синтетичні дані: прискорення графіки не перевірено';
  E.NotAssessedDetails := 'Синтетичні дані: призупинення та аудіо';
end;

procedure Snap(const Name: string; const Hw: THwSnapshot; Step: TInstallerStep);
var
  Wm: TWm;
  F: TFrame;
  S: TInstallerShellSession;
  E: TInstallerEvidence;
  Dmg: TRegion;
  Err: string;
begin
  WmInit(Wm, 480, 270);
  FrameInit(F, 480, 270);
  Wm.BgMode := 1;
  SetLength(Dmg, 0);
  Evidence(E, Hw);
  InstallerShellInit(S, E);
  InstallerShellSetHardware(S, Hw);
  if not InstallerShellAttach(Wm, S, 1, Dmg) then
  begin
    WriteLn('не вдалося підключити інсталятор для ', Name);
    Halt(1);
  end;
  S.State.Current := Step;
  InstallerShellRefresh(Wm, S, Dmg);
  WmPaintAll(Wm, F);
  Err := WritePbm(F, IncludeTrailingPathDelimiter(OutDir) + Name + '.pbm');
  if Err <> '' then
  begin
    WriteLn(Err);
    Halt(1);
  end;
  WriteLn(Name);
end;

var
  Step: TInstallerStep;
begin
  if ParamCount < 1 then
  begin
    WriteLn('shot_install <каталог>');
    Halt(2);
  end;
  OutDir := ParamStr(1);
  ForceDirectories(OutDir);
  for Step := Low(TInstallerStep) to High(TInstallerStep) do
    Snap('ok-' + IntToStr(Ord(Step) + 1) + '-' + InstallerStepTitle(Step), SyntheticVerified, Step);
  Snap('blocked-no-report', SyntheticNoReport, isHardware);
  Snap('blocked-no-profile', SyntheticNoProfile, isProfile);
  Snap('blocked-identity-mismatch', SyntheticIdentityMismatch, isTarget);
end.
