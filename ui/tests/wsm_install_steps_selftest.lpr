{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Самоперевірка системного діалогу інсталятора.
  Перевіряє всі кроки на синтетичних звітах; не відкриває файлів,
  пристроїв або файлової системи.
}
program wsm_install_steps_selftest;

{$mode objfpc}{$H+}{$codepage UTF8}

uses
  SysUtils,
  vy_ctrl,
  vy_install,
  vy_install_hw,
  vy_install_dlg;

var
  Failures: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean);
begin
  if Ok then
    WriteLn('PASS ', Name)
  else
  begin
    WriteLn('FAIL ', Name);
    Inc(Failures);
  end;
end;

procedure MakeEvidence(const Hw: THwSnapshot; out Ev: TInstallerEvidence);
begin
  InstallerEvidenceClear(Ev);
  Ev.ReportPresent := Hw.Report <> hrsMissing;
  Ev.ReportFresh := Hw.Report = hrsFresh;
  Ev.ProfileSelected := Hw.ProfileSlug <> '';
  if not Ev.ProfileSelected then
    Ev.ProfileState := ipsNoProfile
  else if Hw.ProfileHasEvidence then
    Ev.ProfileState := ipsValidated
  else
    Ev.ProfileState := ipsEvidenceMissing;
  Ev.ProfileMatchesReport := Hw.ProfileMatchesReport;
  Ev.TargetIdentityCaptured := Length(Hw.Disks) > 0;
  if Length(Hw.Disks) > 0 then
    Ev.SelectedDiskIndex := 0;
  Ev.PlanPreviewAvailable := True;
  Ev.JournalAvailable := False;
  Ev.PlanDigest := 'synthetic-plan-digest';
  Ev.ConsentStepIndex := 3;
  Ev.ConsentStepPurpose := 'synthetic read-only consent preview';
  Ev.ConsentStepDigest := 'synthetic-consent-digest';
end;

function HasText(const Dlg: TDialog; const Needle: string): Boolean;
var
  I, J: LongInt;
begin
  Result := False;
  for I := 0 to Dlg.Count - 1 do
  begin
    if Pos(Needle, Dlg.Ctl[I].Text) > 0 then
      Exit(True);
    for J := 0 to Dlg.Ctl[I].ItemCount - 1 do
      if Pos(Needle, Dlg.Ctl[I].Items[J]) > 0 then
        Exit(True);
  end;
end;

procedure CheckMachine(const Name: string; const Hw: THwSnapshot);
var
  Ev: TInstallerEvidence;
  Dlg: TDialog;
  Step: TInstallerStep;
  I, J, Built: LongInt;
  NextAllowed: Boolean;
begin
  MakeEvidence(Hw, Ev);
  for Step := Low(TInstallerStep) to High(TInstallerStep) do
  begin
    DlgInit(Dlg);
    Built := InstallerBuildStep(Dlg, Step, Hw, Ev);
    Check(Name + ': усі кроки будуються (' + IntToStr(Ord(Step)) + ')',
      (Built = Dlg.Count) and (Dlg.Count > 0) and (Dlg.Count <= CtlMax));

    NextAllowed := InstallerStepAllowsNext(Step, Hw, Ev);
    if (Step <> isSummary) and (not NextAllowed) then
      Check(Name + ': причина блокування показана (' + IntToStr(Ord(Step)) + ')',
        HasText(Dlg, 'Далі вимкнено:'));

    Check(Name + ': фокус безпечний (' + IntToStr(Ord(Step)) + ')',
      (Dlg.Focus >= 0) and
      (Dlg.Ctl[Dlg.Focus].Kind = ckButton) and
      (Dlg.Ctl[Dlg.Focus].Cmd = InstCmdCancel));

    for I := 0 to Dlg.Count - 1 do
      for J := 0 to Dlg.Ctl[I].ItemCount - 1 do
        Check(Name + ': рядок у межах 47 байтів',
          Length(Dlg.Ctl[I].Items[J]) <= 47);
  end;
end;

var
  Verified, NoProfile, NoReport, IdentityMismatch: THwSnapshot;
  Evidence: TInstallerEvidence;
begin
  Verified := SyntheticVerified;
  NoProfile := SyntheticNoProfile;
  NoReport := SyntheticNoReport;
  IdentityMismatch := SyntheticIdentityMismatch;

  CheckMachine('є звіт і профіль', Verified);
  CheckMachine('є звіт, профілю немає', NoProfile);
  CheckMachine('звіту немає', NoReport);
  CheckMachine('ідентичність диска не збігається', IdentityMismatch);

  MakeEvidence(NoProfile, Evidence);
  Check('без профілю перехід до згоди заборонено',
    not InstallerStepAllowsNext(isConsent, NoProfile, Evidence));

  MakeEvidence(NoReport, Evidence);
  Check('без звіту крок обладнання заблоковано',
    not InstallerStepAllowsNext(isHardware, NoReport, Evidence));
  Check('без звіту стан не стає pass',
    InstallerNextBlockReason(isHardware, NoReport, Evidence) <>
      'Звіт не підтверджено як актуальний.');

  MakeEvidence(IdentityMismatch, Evidence);
  Check('невідповідний диск не стає придатною ціллю',
    (HwUsableDiskCount(IdentityMismatch) = 0) and
    (not InstallerStepAllowsNext(isTarget, IdentityMismatch, Evidence)));
  Check('причина mismatch диска названа',
    Pos('не збігається', InstallerNextBlockReason(
      isTarget, IdentityMismatch, Evidence)) > 0);

  if Failures = 0 then
  begin
    WriteLn('RESULT: PASS');
    Halt(0);
  end;
  WriteLn('RESULT: FAIL ', Failures);
  Halt(1);
end.
