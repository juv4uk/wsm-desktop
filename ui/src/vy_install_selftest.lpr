{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_install_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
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

procedure AddUtf8Line(Target: TStrings; const Value: UTF8String);
begin
  Target.Add(RawByteString(Value));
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
      Evidence.ConfirmedDetails := 'синтетичних підтверджених функцій немає';
      Evidence.KnownLimitationsDetails := 'обмеження не передано';
      Evidence.NotAssessedDetails := 'функції не оцінено';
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
      Evidence.ProfileMatchDetails := 'один точний збіг; синтетичні дані';
      Evidence.PlanDigest := 'fixture:plan-digest';
      Evidence.ConsentStepIndex := 1;
      Evidence.ConsentStepPurpose := 'синтетичний перегляд руйнівного кроку';
      Evidence.ConsentStepDigest := 'fixture:consent-digest';
      Evidence.ConfirmedCount := 2;
      Evidence.KnownLimitationsCount := 1;
      Evidence.NotAssessedCount := 3;
      Evidence.ConfirmedDetails := 'інвентаризація PCI; режим прошивки';
      Evidence.KnownLimitationsDetails := 'функцію GPU не перевірено';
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
      Evidence.ConfirmedDetails := 'немає звіту - немає підтверджених даних';
      Evidence.KnownLimitationsDetails := 'обмеження не оцінено';
      Evidence.NotAssessedDetails := 'обладнання не оцінено';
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
      Evidence.ProfileMatchDetails := 'профіль збігається; ідентичність диска ні';
      Evidence.KnownLimitationsDetails := 'ідентичність цільового диска не збігається';
      Evidence.NotAssessedDetails := 'функціональні перевірки не оцінено';
      Actions[0] := 'next';
      Actions[1] := 'next';
      Actions[2] := 'next';
      Actions[3] := 'cancel';
      ActionCount := 4;
    end
    else
    begin
      WriteLn(StdErr, 'Невідомий синтетичний сценарій: ', FixtureName);
      Exit(2);
    end;

    InstallerInit(State, Evidence);
    AddUtf8Line(Trace, UTF8String('Fixture: ') + UTF8String(Scenario) +
      UTF8String(' (лише пам''ять; не апаратний доказ)'));
    for I := 0 to ActionCount - 1 do
    begin
      Action := Actions[I];
      if not CommandFromText(Action, Command) then
        Continue;
      BeforeStep := State.Current;
      if not InstallerHandleCommand(State, Command) then
      begin
        AddUtf8Line(Trace, UTF8String(InstallerCommandLabel(Command)) +
          UTF8String(': вимкнено'));
        Continue;
      end;
      case Command of
        icBack, icNext:
          AddUtf8Line(Trace,
            UTF8String(InstallerCommandLabel(Command)) + UTF8String(': ') +
            UTF8String(InstallerStepTitle(BeforeStep)) + UTF8String(' -> ') +
            UTF8String(InstallerStepTitle(State.Current)));
        icCancel:
          Trace.Add('Скасувати: сеанс позначено скасованим');
        icPreview:
          Trace.Add('Попередній перегляд: read-only запит передано host-у');
        icJournal:
          Trace.Add('Журнал: read-only запит передано host-у');
      end;
    end;

    OutputLines.Add('# SPDX-License-Identifier: LicenseRef-VOLNOSTI');
    OutputLines.Add('REPLAY: ' + Scenario);
    OutputLines.Add('ТЕСТОВА ТРАСА (у пам''яті; не backend journal)');
    for I := 0 to Trace.Count - 1 do
      OutputLines.Add(IntToStr(I + 1) + '. ' + Trace[I]);
    OutputLines.Add('---');
    OutputLines.Add('ЗНІМОК СТАНУ МОДЕЛІ (не кадр системного UI)');
    AddUtf8Line(OutputLines,
      UTF8String('Крок: ') + UTF8String(InstallerStepTitle(State.Current)));
    if not State.Evidence.ReportPresent then
      ReportText := 'відсутній - не оцінено'
    else if State.Evidence.ReportFresh then
      ReportText := 'наявний, свіжий'
    else
      ReportText := 'застарілий - не оцінено';
    AddUtf8Line(OutputLines,
      UTF8String('Звіт wsm_hwcheck: ') + UTF8String(ReportText));
    AddUtf8Line(OutputLines, UTF8String('Профіль: ') +
      UTF8String(InstallerProfileStateText(State.Evidence.ProfileState)));
    OutputLines.Add('EvidenceRestricted: ' + LowerCase(BoolToStr(State.EvidenceRestricted, True)));
    OutputLines.Add('PreviewOnly: ' + LowerCase(BoolToStr(State.PreviewOnly, True)));
    AddUtf8Line(OutputLines, UTF8String('Причина preview-only: ') +
      UTF8String(InstallerPreviewOnlyReason(State)));
    ProofLines.Text := InstallerProofSummary(State.Evidence);
    for I := 0 to ProofLines.Count - 1 do
      OutputLines.Add(ProofLines[I]);
    OutputLines.Add('Target preview enabled: ' +
      LowerCase(BoolToStr(InstallerStepAvailable(State, isTargetPreview), True)));
    AddUtf8Line(OutputLines, UTF8String('Причина target preview: ') +
      UTF8String(InstallerStepDisabledReason(State, isTargetPreview)));
    OutputLines.Add('Partition preview enabled: ' +
      LowerCase(BoolToStr(InstallerStepAvailable(State, isPartitionPreview), True)));
    AddUtf8Line(OutputLines, UTF8String('Причина partition preview: ') +
      UTF8String(InstallerStepDisabledReason(State, isPartitionPreview)));
    OutputLines.Add('Consent preview enabled: ' +
      LowerCase(BoolToStr(InstallerStepAvailable(State, isConsentPreview), True)));
    AddUtf8Line(OutputLines, UTF8String('Причина consent preview: ') +
      UTF8String(InstallerStepDisabledReason(State, isConsentPreview)));
    AddUtf8Line(OutputLines, UTF8String('Доступні команди: ') +
      UTF8String(EnabledCommandLabels(State)));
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
  end;
end;

{ Чернетка профілю: з'являється, доказів не має, готовий профіль не підміняє. }
function DraftFailures: string;
var
  Hw: THwSnapshot;
begin
  Result := '';
  Hw := Default(THwSnapshot);
  Hw.CpuModel := 'GenuineIntel';
  HwDraftProfile(Hw);
  if Hw.ProfileSlug <> 'chernetka/genuineintel' then
    Result := Result + 'чернетка: інший slug ' + Hw.ProfileSlug + LineEnding;
  if Hw.ProfileHasEvidence or Hw.ProfileMatchesReport then
    Result := Result + 'чернетка видає себе за доказ' + LineEnding;
  Hw.ProfileSlug := 'vendor/model';
  Hw.ProfileHasEvidence := True;
  HwDraftProfile(Hw);
  if (Hw.ProfileSlug <> 'vendor/model') or not Hw.ProfileHasEvidence then
    Result := Result + 'чернетка підмінила готовий профіль' + LineEnding;
end;

begin
  if DraftFailures <> '' then
  begin
    WriteLn(StdErr, DraftFailures);
    Halt(1);
  end;
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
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
      WriteLn(StdErr, 'Перевірка зв''язку з оболонкою:');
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
