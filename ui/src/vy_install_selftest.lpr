{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_install_selftest;

{$mode objfpc}{$H+}uses{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
  Classes,
  SysUtils,
  vy_install,
  vy_install_dlg,
  vy_install_hw,
  vy_install_view,
  vy_install_shell;

var
  Failures: string;
  ViewFailures: string;
  ViewFingerprint: string;
  ShellFailures: string;
  DialogFailures: string;
  ModelOk, DialogOk, ViewOk, ShellOk: Boolean;

function CommandFromText(const Value: string;
  out Command: TInstallerCommand): Boolean;
var
  Normalized: string;
begin
  Normalized := LowerCase(Trim(Value));
  Result := True;
  if Normalized = 'back' then
    Command := icBack
  else if Normalized = 'next' then
    Command := icNext
  else if Normalized = 'cancel' then
    Command := icCancel
  else if Normalized = 'preview' then
    Command := icPreview
  else if Normalized = 'journal' then
    Command := icJournal
  else
    Result := False;
end;

function EnabledCommandLabels(const State: TInstallerState): string;
var
  Command: TInstallerCommand;
begin
  Result := '';
  for Command := Low(TInstallerCommand) to High(TInstallerCommand) do
    if InstallerCommandEnabled(State, Command) then
    begin
      if Result <> '' then
        Result := Result + ', ';
      Result := Result + InstallerCommandLabel(Command);
    end;
end;

function RunReplay(const FixtureName: string): Integer;
var
  Trace, OutputLines, ProofLines: TStringList;
  Evidence: TInstallerEvidence;
  State: TInstallerState;
  Command: TInstallerCommand;
  BeforeStep: TInstallerStep;
  Actions: array[0..5] of string;
  ActionCount, I: LongInt;
  Action, Scenario, ReportText: string;
begin
  SetTextCodePage(Output, CP_UTF8);
  Trace := TStringList.Create;
  OutputLines := TStringList.Create;
  ProofLines := TStringList.Create;
  try
    Scenario := LowerCase(Trim(FixtureName));
    ActionCount := 0;
    InstallerEvidenceClear(Evidence);
    Evidence.JournalAvailable := True;

    { Replay fixtures are compiled-in synthetic data. No file, device, or
      backend journal is opened by this runner. }
    if Scenario = 'no-profile' then
    begin
      Evidence.ReportPresent := True;
      Evidence.ReportFresh := True;
      Evidence.ProfileSelected := False;
      Evidence.ProfileState := ipsNoProfile;
      Evidence.ProfileMatchesReport := False;
      Evidence.ReportId := 'fixture-hw-no-profile';
      Evidence.ReportSchemaVersion := 'fixture-only';
      Evidence.ConfirmedDetails := 'синтетичних п╕дтверджених функц╕й нема╓';
      Evidence.KnownLimitationsDetails := 'обмеження не передано';
      Evidence.NotAssessedDetails := 'функц╕╖ не оц╕нено';
      Actions[0] := 'next';
      Actions[1] := 'next';
      Actions[2] := 'preview';
      Actions[3] := 'cancel';
      ActionCount := 4;
    end
    else if Scenario = 'verified-profile' then
    begin
      Evidence.ReportPresent := True;
      Evidence.ReportFresh := True;
      Evidence.ProfileSelected := True;
      Evidence.ProfileState := ipsValidated;
      Evidence.ProfileMatchesReport := True;
      Evidence.TargetIdentityCaptured := True;
      Evidence.SelectedDiskIndex := 0;
      Evidence.PlanPreviewAvailable := True;
      Evidence.ReportId := 'fixture-hw-verified-001';
      Evidence.ReportSchemaVersion := 'fixture-only';
      Evidence.ProfileSlug := 'fixture/vendor-model';
      Evidence.ProfileVendor := 'Fixture';
      Evidence.ProfileModel := 'Synthetic model';
      Evidence.ProfileSourceDigest := 'fixture:profile-source';
      Evidence.ProfileMatchDetails := 'один точний зб╕г; синтетичн╕ дан╕';
      Evidence.PlanDigest := 'fixture:plan-digest';
      Evidence.ConsentStepIndex := 1;
      Evidence.ConsentStepPurpose := 'синтетичний перегляд руйн╕вного кроку';
      Evidence.ConsentStepDigest := 'fixture:consent-digest';
      Evidence.ConfirmedCount := 2;
      Evidence.KnownLimitationsCount := 1;
      Evidence.NotAssessedCount := 3;
      Evidence.ConfirmedDetails := '╕нвентаризац╕я PCI; режим прошивки';
      Evidence.KnownLimitationsDetails := 'функц╕ю GPU не перев╕рено';
      Evidence.NotAssessedDetails := 'suspend; audio; Wi-Fi roaming';
      Actions[0] := 'next';
      Actions[1] := 'next';
      Actions[2] := 'next';
      Actions[3] := 'next';
      Actions[4] := 'journal';
      Actions[5] := 'cancel';
      ActionCount := 6;
    end
    else if Scenario = 'no-report' then
    begin
      Evidence.ReportPresent := False;
      Evidence.ReportFresh := False;
      Evidence.ProfileSelected := False;
      Evidence.ProfileState := ipsNoProfile;
      Evidence.ProfileMatchesReport := False;
      Evidence.ReportId := '';
      Evidence.ReportSchemaVersion := '';
      Evidence.ConfirmedDetails := 'нема╓ зв╕ту - нема╓ п╕дтверджених даних';
      Evidence.KnownLimitationsDetails := 'обмеження не оц╕нено';
      Evidence.NotAssessedDetails := 'обладнання не оц╕нено';
      Actions[0] := 'next';
      Actions[1] := 'preview';
      Actions[2] := 'cancel';
      ActionCount := 3;
    end
    else if Scenario = 'disk-mismatch' then
    begin
      Evidence.ReportPresent := True;
      Evidence.ReportFresh := True;
      Evidence.ProfileSelected := True;
      Evidence.ProfileState := ipsValidated;
      Evidence.ProfileMatchesReport := True;
      Evidence.TargetIdentityCaptured := False;
      Evidence.SelectedDiskIndex := 0;
      Evidence.PlanPreviewAvailable := False;
      Evidence.ReportId := 'fixture-hw-disk-mismatch';
      Evidence.ReportSchemaVersion := 'fixture-only';
      Evidence.ProfileSlug := 'fixture/vendor-model';
      Evidence.ProfileSourceDigest := 'fixture:profile-source';
      Evidence.ProfileMatchDetails := 'проф╕ль зб╕га╓ться; ╕дентичн╕сть диска н╕';
      Evidence.KnownLimitationsDetails := '╕дентичн╕сть ц╕льового диска не зб╕га╓ться';
      Evidence.NotAssessedDetails := 'функц╕ональн╕ перев╕рки не оц╕нено';
      Actions[0] := 'next';
      Actions[1] := 'next';
      Actions[2] := 'next';
      Actions[3] := 'cancel';
      ActionCount := 4;
    end
    else
    begin
      WriteLn(StdErr, 'Нев╕домий синтетичний сценар╕й: ', FixtureName);
      Exit(2);
    end;

    InstallerInit(State, Evidence);
    Trace.Add('Fixture: ' + Scenario + ' (лише пам''ять; не апаратний доказ)');
    for I := 0 to ActionCount - 1 do
    begin
      Action := Actions[I];
      if not CommandFromText(Action, Command) then
        Continue;
      BeforeStep := State.Current;
      if not InstallerHandleCommand(State, Command) then
      begin
        Trace.Add(InstallerCommandLabel(Command) + ': вимкнено');
        Continue;
      end;
      case Command of
        icBack, icNext:
          Trace.Add(InstallerCommandLabel(Command) + ': ' +
            InstallerStepTitle(BeforeStep) + ' -> ' + InstallerStepTitle(State.Current));
        icCancel:
          Trace.Add('Скасувати: сеанс позначено скасованим');
        icPreview:
          Trace.Add('Попередн╕й перегляд: read-only запит передано host-у');
        icJournal:
          Trace.Add('Журнал: read-only запит передано host-у');
      end;
    end;

    OutputLines.Add('# SPDX-License-Identifier: LicenseRef-VOLNOSTI');
    OutputLines.Add('REPLAY: ' + Scenario);
    OutputLines.Add('ТЕСТОВА ТРАСА (у пам''ят╕; не backend journal)');
    for I := 0 to Trace.Count - 1 do
      OutputLines.Add(IntToStr(I + 1) + '. ' + Trace[I]);
    OutputLines.Add('---');
    OutputLines.Add('ЗН╤МОК СТАНУ МОДЕЛ╤ (не кадр системного UI)');
    OutputLines.Add('Крок: ' + InstallerStepTitle(State.Current));
    if not State.Evidence.ReportPresent then
      ReportText := 'в╕дсутн╕й - не оц╕нено'
    else if State.Evidence.ReportFresh then
      ReportText := 'наявний, св╕жий'
    else
      ReportText := 'застар╕лий - не оц╕нено';
    OutputLines.Add('Зв╕т wsm_hwcheck: ' + ReportText);
    OutputLines.Add('Проф╕ль: ' + InstallerProfileStateText(State.Evidence.ProfileState));
    OutputLines.Add('EvidenceRestricted: ' + LowerCase(BoolToStr(State.EvidenceRestricted, True)));
    OutputLines.Add('PreviewOnly: ' + LowerCase(BoolToStr(State.PreviewOnly, True)));
    OutputLines.Add('Причина preview-only: ' + InstallerPreviewOnlyReason(State));
    ProofLines.Text := InstallerProofSummary(State.Evidence);
    for I := 0 to ProofLines.Count - 1 do
      OutputLines.Add(ProofLines[I]);
    OutputLines.Add('Target preview enabled: ' +
      LowerCase(BoolToStr(InstallerStepAvailable(State, isTargetPreview), True)));
    OutputLines.Add('Причина target preview: ' +
      InstallerStepDisabledReason(State, isTargetPreview));
    OutputLines.Add('Partition preview enabled: ' +
      LowerCase(BoolToStr(InstallerStepAvailable(State, isPartitionPreview), True)));
    OutputLines.Add('Причина partition preview: ' +
      InstallerStepDisabledReason(State, isPartitionPreview));
    OutputLines.Add('Consent preview enabled: ' +
      LowerCase(BoolToStr(InstallerStepAvailable(State, isConsentPreview), True)));
    OutputLines.Add('Причина consent preview: ' +
      InstallerStepDisabledReason(State, isConsentPreview));
    OutputLines.Add('Доступн╕ команди: ' + EnabledCommandLabels(State));
    OutputLines.Add('PreviewRequested: ' + LowerCase(BoolToStr(State.PreviewRequested, True)));
    OutputLines.Add('JournalRequested: ' + LowerCase(BoolToStr(State.JournalRequested, True)));
    OutputLines.Add('Cancelled: ' + LowerCase(BoolToStr(State.Cancelled, True)));
    OutputLines.Add('APPLY: недоступний');
    OutputLines.Add('Fixture синтетичний: в╕н не ╓ доказом для ф╕зичного обладнання.');
    Write(OutputLines.Text);
    Result := 0;
  finally
    ProofLines.Free;
    OutputLines.Free;
    Trace.Free;
  end;
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  { The expected fixture is UTF-8; do not transcode Ukrainian labels to the
    runner's ASCII/C locale when writing the model snapshot. }
  SetTextCodePage(Output, CP_UTF8);
  SetTextCodePage(StdErr, CP_UTF8);

  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
  begin
    ModelOk := InstallerSelfTest(Failures);
    DialogOk := InstallerDialogSelfTest(DialogFailures);
    ViewOk := InstallerViewSelfTest(ViewFailures, ViewFingerprint);
    ShellOk := InstallerShellSelfTest(ShellFailures);
    if ModelOk and DialogOk and ViewOk and ShellOk then
    begin
      WriteLn('WSM_INSTALLER_SELFTEST_OK');
      WriteLn('WSM_INSTALLER_DIALOG_SELFTEST_OK');
      WriteLn('WSM_INSTALLER_VIEW_SELFTEST_OK');
      WriteLn('WSM_INSTALLER_SHELL_SELFTEST_OK');
      WriteLn('WSM_INSTALLER_FRAME_HASH=', ViewFingerprint);
      Halt(0);
    end;

    WriteLn(StdErr, 'WSM_INSTALLER_SELFTEST_FAIL');
    if Failures <> '' then
      WriteLn(StdErr, Failures);
    if DialogFailures <> '' then
    begin
      WriteLn(StdErr, 'Перев╕рка крокового д╕алогу:');
      WriteLn(StdErr, DialogFailures);
    end;
    if ViewFailures <> '' then
    begin
      WriteLn(StdErr, 'Перев╕рка системного подання:');
      WriteLn(StdErr, ViewFailures);
    end;
    if ShellFailures <> '' then
    begin
      WriteLn(StdErr, 'Перев╕рка зв''язку з оболонкою:');
      WriteLn(StdErr, ShellFailures);
    end;
    Halt(1);
  end;

  if (ParamCount = 2) and (ParamStr(1) = '--replay') then
    Halt(RunReplay(ParamStr(2)));

  WriteLn(StdErr,
    'usage: vy-install-selftest --selftest | --replay no-profile|verified-profile|no-report|disk-mismatch');
  Halt(2);
end.
