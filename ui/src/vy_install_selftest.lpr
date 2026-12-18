{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
program vy_install_selftest;

{$mode objfpc}{$H+}uses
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
      Evidence.ConfirmedDetails := #$D3#$C9#$CE#$D4#$C5#$D4#$C9#$DE#$CE#$C9#$C8' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$C9#$C8' '#$C6#$D5#$CE#$CB#$C3#$A6#$CA' '#$CE#$C5#$CD#$C1#$A4'';
      Evidence.KnownLimitationsDetails := #$CF#$C2#$CD#$C5#$D6#$C5#$CE#$CE#$D1' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$C4#$C1#$CE#$CF'';
      Evidence.NotAssessedDetails := #$C6#$D5#$CE#$CB#$C3#$A6#$A7' '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF'';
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
      Evidence.ProfileMatchDetails := #$CF#$C4#$C9#$CE' '#$D4#$CF#$DE#$CE#$C9#$CA' '#$DA#$C2#$A6#$C7'; '#$D3#$C9#$CE#$D4#$C5#$D4#$C9#$DE#$CE#$A6' '#$C4#$C1#$CE#$A6'';
      Evidence.PlanDigest := 'fixture:plan-digest';
      Evidence.ConsentStepIndex := 1;
      Evidence.ConsentStepPurpose := #$D3#$C9#$CE#$D4#$C5#$D4#$C9#$DE#$CE#$C9#$CA' '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4' '#$D2#$D5#$CA#$CE#$A6#$D7#$CE#$CF#$C7#$CF' '#$CB#$D2#$CF#$CB#$D5'';
      Evidence.ConsentStepDigest := 'fixture:consent-digest';
      Evidence.ConfirmedCount := 2;
      Evidence.KnownLimitationsCount := 1;
      Evidence.NotAssessedCount := 3;
      Evidence.ConfirmedDetails := #$A6#$CE#$D7#$C5#$CE#$D4#$C1#$D2#$C9#$DA#$C1#$C3#$A6#$D1' PCI; '#$D2#$C5#$D6#$C9#$CD' '#$D0#$D2#$CF#$DB#$C9#$D7#$CB#$C9'';
      Evidence.KnownLimitationsDetails := #$C6#$D5#$CE#$CB#$C3#$A6#$C0' GPU '#$CE#$C5' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$C5#$CE#$CF'';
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
      Evidence.ConfirmedDetails := #$CE#$C5#$CD#$C1#$A4' '#$DA#$D7#$A6#$D4#$D5' - '#$CE#$C5#$CD#$C1#$A4' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$C9#$C8' '#$C4#$C1#$CE#$C9#$C8'';
      Evidence.KnownLimitationsDetails := #$CF#$C2#$CD#$C5#$D6#$C5#$CE#$CE#$D1' '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF'';
      Evidence.NotAssessedDetails := #$CF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF'';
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
      Evidence.ProfileMatchDetails := #$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1'; '#$A6#$C4#$C5#$CE#$D4#$C9#$DE#$CE#$A6#$D3#$D4#$D8' '#$C4#$C9#$D3#$CB#$C1' '#$CE#$A6'';
      Evidence.KnownLimitationsDetails := #$A6#$C4#$C5#$CE#$D4#$C9#$DE#$CE#$A6#$D3#$D4#$D8' '#$C3#$A6#$CC#$D8#$CF#$D7#$CF#$C7#$CF' '#$C4#$C9#$D3#$CB#$C1' '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1'';
      Evidence.NotAssessedDetails := #$C6#$D5#$CE#$CB#$C3#$A6#$CF#$CE#$C1#$CC#$D8#$CE#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF'';
      Actions[0] := 'next';
      Actions[1] := 'next';
      Actions[2] := 'next';
      Actions[3] := 'cancel';
      ActionCount := 4;
    end
    else
    begin
      WriteLn(StdErr, #$EE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$D3#$C9#$CE#$D4#$C5#$D4#$C9#$DE#$CE#$C9#$CA' '#$D3#$C3#$C5#$CE#$C1#$D2#$A6#$CA': ', FixtureName);
      Exit(2);
    end;

    InstallerInit(State, Evidence);
    Trace.Add('Fixture: ' + Scenario + ' ('#$CC#$C9#$DB#$C5' '#$D0#$C1#$CD''''#$D1#$D4#$D8'; '#$CE#$C5' '#$C1#$D0#$C1#$D2#$C1#$D4#$CE#$C9#$CA' '#$C4#$CF#$CB#$C1#$DA')');
    for I := 0 to ActionCount - 1 do
    begin
      Action := Actions[I];
      if not CommandFromText(Action, Command) then
        Continue;
      BeforeStep := State.Current;
      if not InstallerHandleCommand(State, Command) then
      begin
        Trace.Add(InstallerCommandLabel(Command) + ': '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF'');
        Continue;
      end;
      case Command of
        icBack, icNext:
          Trace.Add(InstallerCommandLabel(Command) + ': ' +
            InstallerStepTitle(BeforeStep) + ' -> ' + InstallerStepTitle(State.Current));
        icCancel:
          Trace.Add(#$F3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9': '#$D3#$C5#$C1#$CE#$D3' '#$D0#$CF#$DA#$CE#$C1#$DE#$C5#$CE#$CF' '#$D3#$CB#$C1#$D3#$CF#$D7#$C1#$CE#$C9#$CD'');
        icPreview:
          Trace.Add(#$F0#$CF#$D0#$C5#$D2#$C5#$C4#$CE#$A6#$CA' '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4': read-only '#$DA#$C1#$D0#$C9#$D4' '#$D0#$C5#$D2#$C5#$C4#$C1#$CE#$CF' host-'#$D5'');
        icJournal:
          Trace.Add(#$F6#$D5#$D2#$CE#$C1#$CC': read-only '#$DA#$C1#$D0#$C9#$D4' '#$D0#$C5#$D2#$C5#$C4#$C1#$CE#$CF' host-'#$D5'');
      end;
    end;

    OutputLines.Add('# SPDX-License-Identifier: LicenseRef-VOLNOSTI');
    OutputLines.Add('REPLAY: ' + Scenario);
    OutputLines.Add(#$F4#$E5#$F3#$F4#$EF#$F7#$E1' '#$F4#$F2#$E1#$F3#$E1' ('#$D5' '#$D0#$C1#$CD''''#$D1#$D4#$A6'; '#$CE#$C5' backend journal)');
    for I := 0 to Trace.Count - 1 do
      OutputLines.Add(IntToStr(I + 1) + '. ' + Trace[I]);
    OutputLines.Add('---');
    OutputLines.Add(#$FA#$EE#$B6#$ED#$EF#$EB' '#$F3#$F4#$E1#$EE#$F5' '#$ED#$EF#$E4#$E5#$EC#$B6' ('#$CE#$C5' '#$CB#$C1#$C4#$D2' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$CF#$C7#$CF' UI)');
    OutputLines.Add(#$EB#$D2#$CF#$CB': ' + InstallerStepTitle(State.Current));
    if not State.Evidence.ReportPresent then
      ReportText := #$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6#$CA' - '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF''
    else if State.Evidence.ReportFresh then
      ReportText := #$CE#$C1#$D1#$D7#$CE#$C9#$CA', '#$D3#$D7#$A6#$D6#$C9#$CA''
    else
      ReportText := #$DA#$C1#$D3#$D4#$C1#$D2#$A6#$CC#$C9#$CA' - '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF'';
    OutputLines.Add(#$FA#$D7#$A6#$D4' wsm_hwcheck: ' + ReportText);
    OutputLines.Add(#$F0#$D2#$CF#$C6#$A6#$CC#$D8': ' + InstallerProfileStateText(State.Evidence.ProfileState));
    OutputLines.Add('EvidenceRestricted: ' + LowerCase(BoolToStr(State.EvidenceRestricted, True)));
    OutputLines.Add('PreviewOnly: ' + LowerCase(BoolToStr(State.PreviewOnly, True)));
    OutputLines.Add(#$F0#$D2#$C9#$DE#$C9#$CE#$C1' preview-only: ' + InstallerPreviewOnlyReason(State));
    ProofLines.Text := InstallerProofSummary(State.Evidence);
    for I := 0 to ProofLines.Count - 1 do
      OutputLines.Add(ProofLines[I]);
    OutputLines.Add('Target preview enabled: ' +
      LowerCase(BoolToStr(InstallerStepAvailable(State, isTargetPreview), True)));
    OutputLines.Add(#$F0#$D2#$C9#$DE#$C9#$CE#$C1' target preview: ' +
      InstallerStepDisabledReason(State, isTargetPreview));
    OutputLines.Add('Partition preview enabled: ' +
      LowerCase(BoolToStr(InstallerStepAvailable(State, isPartitionPreview), True)));
    OutputLines.Add(#$F0#$D2#$C9#$DE#$C9#$CE#$C1' partition preview: ' +
      InstallerStepDisabledReason(State, isPartitionPreview));
    OutputLines.Add('Consent preview enabled: ' +
      LowerCase(BoolToStr(InstallerStepAvailable(State, isConsentPreview), True)));
    OutputLines.Add(#$F0#$D2#$C9#$DE#$C9#$CE#$C1' consent preview: ' +
      InstallerStepDisabledReason(State, isConsentPreview));
    OutputLines.Add(#$E4#$CF#$D3#$D4#$D5#$D0#$CE#$A6' '#$CB#$CF#$CD#$C1#$CE#$C4#$C9': ' + EnabledCommandLabels(State));
    OutputLines.Add('PreviewRequested: ' + LowerCase(BoolToStr(State.PreviewRequested, True)));
    OutputLines.Add('JournalRequested: ' + LowerCase(BoolToStr(State.JournalRequested, True)));
    OutputLines.Add('Cancelled: ' + LowerCase(BoolToStr(State.Cancelled, True)));
    OutputLines.Add('APPLY: '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CA'');
    OutputLines.Add('Fixture '#$D3#$C9#$CE#$D4#$C5#$D4#$C9#$DE#$CE#$C9#$CA': '#$D7#$A6#$CE' '#$CE#$C5' '#$A4' '#$C4#$CF#$CB#$C1#$DA#$CF#$CD' '#$C4#$CC#$D1' '#$C6#$A6#$DA#$C9#$DE#$CE#$CF#$C7#$CF' '#$CF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1'.');
    Write(OutputLines.Text);
    Result := 0;
  finally
    ProofLines.Free;
    OutputLines.Free;
    Trace.Free;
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
      WriteLn(StdErr, #$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C1' '#$CB#$D2#$CF#$CB#$CF#$D7#$CF#$C7#$CF' '#$C4#$A6#$C1#$CC#$CF#$C7#$D5':');
      WriteLn(StdErr, DialogFailures);
    end;
    if ViewFailures <> '' then
    begin
      WriteLn(StdErr, #$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C1' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$CF#$C7#$CF' '#$D0#$CF#$C4#$C1#$CE#$CE#$D1':');
      WriteLn(StdErr, ViewFailures);
    end;
    if ShellFailures <> '' then
    begin
      WriteLn(StdErr, #$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C1' '#$DA#$D7''''#$D1#$DA#$CB#$D5' '#$DA' '#$CF#$C2#$CF#$CC#$CF#$CE#$CB#$CF#$C0':');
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
