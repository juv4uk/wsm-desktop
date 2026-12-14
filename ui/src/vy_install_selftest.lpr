{ SPDX-License-Identifier: LicenseRef-Volnist }
program vy_install_selftest;

{$mode objfpc}{$H+}{$codepage UTF8}

uses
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

function RunReplay(const FileName: string): Integer;
var
  Input, Trace, OutputLines, ProofLines: TStringList;
  Evidence: TInstallerEvidence;
  State: TInstallerState;
  Command: TInstallerCommand;
  BeforeStep: TInstallerStep;
  I: Integer;
  Action, FixtureName: string;
begin
  SetTextCodePage(Output, 65001);
  Input := TStringList.Create;
  Trace := TStringList.Create;
  OutputLines := TStringList.Create;
  ProofLines := TStringList.Create;
  try
    try
      Input.LoadFromFile(FileName);
    except
      on E: Exception do
      begin
        WriteLn(StdErr, 'Не вдалося прочитати fixture: ', E.Message);
        Exit(2);
      end;
    end;

    { Усі значення нижче — синтетичний fixture, не report реальної машини. }
    InstallerEvidenceClear(Evidence);
    Evidence.ReportPresent := True;
    Evidence.ReportFresh := True;
    Evidence.ProfileSelected := False;
    Evidence.ProfileState := ipsNoProfile;
    Evidence.ProfileMatchesReport := False;
    Evidence.JournalAvailable := True;
    Evidence.ConfirmedDetails := 'fixture: немає підтверджених функцій';
    Evidence.KnownLimitationsDetails := 'fixture: обмеження не встановлено';
    Evidence.NotAssessedDetails := 'fixture: функції не оцінювалися';
    FixtureName := 'installer-no-profile';

    InstallerInit(State, Evidence);

    for I := 0 to Input.Count - 1 do
    begin
      Action := Trim(Input[I]);
      if (Action = '') or (Action[1] = '#') then
        Continue;

      if Action = 'fixture verified-profile' then
      begin
        { Синтетичне evidence: валідований профіль, exact report match,
          попередньо захоплена identity цілі та read-only plan. }
        Evidence.ProfileSelected := True;
        Evidence.ProfileState := ipsValidated;
        Evidence.ProfileMatchesReport := True;
        Evidence.TargetIdentityCaptured := True;
        Evidence.PlanPreviewAvailable := True;
        Evidence.ReportId := 'fixture-hw-verified-001';
        Evidence.ReportSchemaVersion := 'fixture-only';
        Evidence.ProfileSlug := 'fixture/vendor-model';
        Evidence.ProfileVendor := 'Fixture';
        Evidence.ProfileModel := 'Synthetic model';
        Evidence.ProfileSourceDigest := 'fixture:profile-source';
        Evidence.ProfileMatchDetails := 'synthetic exact match; not physical evidence';
        Evidence.PlanDigest := 'fixture:plan-digest';
        Evidence.ConsentStepIndex := 0;
        Evidence.ConsentStepPurpose := 'synthetic review only';
        Evidence.ConsentStepDigest := 'fixture:consent-digest';
        Evidence.ConfirmedCount := 2;
        Evidence.KnownLimitationsCount := 1;
        Evidence.NotAssessedCount := 3;
        Evidence.ConfirmedDetails := 'fixture: PCI inventory; firmware mode';
        Evidence.KnownLimitationsDetails := 'fixture: GPU function not tested';
        Evidence.NotAssessedDetails := 'fixture: suspend; audio; Wi-Fi roaming';
        InstallerInit(State, Evidence);
        FixtureName := 'installer-verified-profile';
        Trace.Add('Fixture: synthetic validated profile and exact report match');
        Continue;
      end;

      if Action = 'fixture no-report' then
      begin
        { Синтетичне evidence: звіту wsm_hwcheck немає. Невідоме обладнання
          це «не оцінено», а не «pass»; далі першого кроку не пускаємо. }
        Evidence.ReportPresent := False;
        Evidence.ReportFresh := False;
        Evidence.ProfileSelected := False;
        Evidence.ProfileState := ipsNoProfile;
        Evidence.ProfileMatchesReport := False;
        Evidence.TargetIdentityCaptured := False;
        Evidence.PlanPreviewAvailable := False;
        Evidence.ConfirmedDetails := 'fixture: звіту немає, підтвердженого немає';
        Evidence.KnownLimitationsDetails := 'fixture: обмеження не встановлено';
        Evidence.NotAssessedDetails := 'fixture: усе не оцінено';
        InstallerInit(State, Evidence);
        FixtureName := 'installer-no-report';
        Trace.Add('Fixture: synthetic missing hwcheck report');
        Continue;
      end;

      if Action = 'fixture disk-mismatch' then
      begin
        { Синтетичне evidence: звіт і профіль є, але диск не збігається з
          ідентифікацією — ціль не підтверджена, план недоступний. }
        Evidence.ReportPresent := True;
        Evidence.ReportFresh := True;
        Evidence.ProfileSelected := True;
        Evidence.ProfileState := ipsValidated;
        Evidence.ProfileMatchesReport := True;
        Evidence.TargetIdentityCaptured := False;
        Evidence.PlanPreviewAvailable := False;
        Evidence.ReportId := 'fixture-hw-mismatch-001';
        Evidence.ProfileSlug := 'fixture/vendor-model';
        Evidence.ConfirmedCount := 2;
        Evidence.KnownLimitationsCount := 1;
        Evidence.NotAssessedCount := 2;
        Evidence.ConfirmedDetails := 'fixture: PCI inventory';
        Evidence.KnownLimitationsDetails := 'fixture: GPU function not tested';
        Evidence.NotAssessedDetails := 'fixture: suspend; audio';
        InstallerInit(State, Evidence);
        FixtureName := 'installer-disk-mismatch';
        Trace.Add('Fixture: synthetic disk identity mismatch');
        Continue;
      end;

      if not CommandFromText(Action, Command) then
      begin
        WriteLn(StdErr, 'Невідома команда fixture у рядку ', I + 1, ': ', Action);
        Exit(1);
      end;

      BeforeStep := State.Current;
      if not InstallerHandleCommand(State, Command) then
      begin
        Trace.Add(InstallerCommandLabel(Command) + ': недоступно');
        Continue;
      end;

      case Command of
        icBack, icNext:
          Trace.Add(InstallerCommandLabel(Command) + ': ' +
            InstallerStepTitle(BeforeStep) + ' -> ' + InstallerStepTitle(State.Current));
        icCancel:
          Trace.Add('Скасувати: сеанс позначено скасованим');
        icPreview:
          Trace.Add('Попередній перегляд: запит передано системі');
        icJournal:
          if State.Cancelled then
            Trace.Add('Журнал: read-only запит дозволено після скасування')
          else
            Trace.Add('Журнал: read-only запит передано системі');
      end;
    end;

    OutputLines.Add('# SPDX-License-Identifier: LicenseRef-Volnist');
    OutputLines.Add('REPLAY: ' + FixtureName);
    OutputLines.Add('ТЕСТОВА ТРАСА (у пам’яті; не wsm_install.journal)');
    for I := 0 to Trace.Count - 1 do
      OutputLines.Add(IntToStr(I + 1) + '. ' + Trace[I]);
    OutputLines.Add('---');
    OutputLines.Add('ЗНІМОК СТАНУ МОДЕЛІ (не кадр системного UI)');
    OutputLines.Add('Step: ' + InstallerStepTitle(State.Current));
    OutputLines.Add('Звіт wsm_hwcheck: наявний, свіжий (синтетичний fixture)');
    OutputLines.Add('Profile: ' + InstallerProfileStateText(State.Evidence.ProfileState));
    OutputLines.Add('EvidenceRestricted: ' + LowerCase(BoolToStr(State.EvidenceRestricted, True)));
    OutputLines.Add('PreviewOnly: ' + LowerCase(BoolToStr(State.PreviewOnly, True)));
    OutputLines.Add('Preview reason: ' + InstallerPreviewOnlyReason(State));
    ProofLines.Text := InstallerProofSummary(State.Evidence);
    for I := 0 to ProofLines.Count - 1 do
      OutputLines.Add(ProofLines[I]);
    OutputLines.Add('Target preview enabled: ' +
      LowerCase(BoolToStr(InstallerStepAvailable(State, isTargetPreview), True)));
    OutputLines.Add('Target preview reason: ' +
      InstallerStepDisabledReason(State, isTargetPreview));
    OutputLines.Add('Partition preview enabled: ' +
      LowerCase(BoolToStr(InstallerStepAvailable(State, isPartitionPreview), True)));
    OutputLines.Add('Partition preview reason: ' +
      InstallerStepDisabledReason(State, isPartitionPreview));
    OutputLines.Add('Consent preview enabled: ' +
      LowerCase(BoolToStr(InstallerStepAvailable(State, isConsentPreview), True)));
    OutputLines.Add('Consent preview reason: ' +
      InstallerStepDisabledReason(State, isConsentPreview));
    OutputLines.Add('Enabled commands: ' + EnabledCommandLabels(State));
    OutputLines.Add('PreviewRequested: ' + LowerCase(BoolToStr(State.PreviewRequested, True)));
    OutputLines.Add('JournalRequested: ' + LowerCase(BoolToStr(State.JournalRequested, True)));
    OutputLines.Add('Cancelled: ' + LowerCase(BoolToStr(State.Cancelled, True)));
    OutputLines.Add('APPLY: недоступний');
    OutputLines.Add('Fixture синтетичний: він не є доказом для фізичного обладнання.');
    Write(OutputLines.Text);
    Result := 0;
  finally
    ProofLines.Free;
    OutputLines.Free;
    Trace.Free;
    Input.Free;
  end;
end;

begin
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
      WriteLn(StdErr, 'Перевірка крокового діалогу:');
      WriteLn(StdErr, DialogFailures);
    end;
    if ViewFailures <> '' then
    begin
      WriteLn(StdErr, 'Перевірка системного подання:');
      WriteLn(StdErr, ViewFailures);
    end;
    if ShellFailures <> '' then
    begin
      WriteLn(StdErr, 'Перевірка зв’язку з оболонкою:');
      WriteLn(StdErr, ShellFailures);
    end;
    Halt(1);
  end;

  if (ParamCount = 2) and (ParamStr(1) = '--replay') then
    Halt(RunReplay(ParamStr(2)));

  WriteLn(StdErr, 'usage: vy-install-selftest --selftest | --replay FILE');
  Halt(2);
end.
