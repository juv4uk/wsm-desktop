{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Модель ╕нсталятора як модуля системи Вишня (ADR 0017).

  Цей unit прийма╓ лише нормал╕зован╕ результати wsm_install. В╕н не чита╓
  JSON/evidence.json, не виявля╓ диски, не обчислю╓ digest-и, не викону╓
  зовн╕шн╕ команди й не ма╓ циклу под╕й.

  executor.py у поточному контракт╕ preview-only. Тому PreviewOnly завжди
  True: вал╕дний hardware profile не створю╓ дозволу на APPLY. }

{$mode objfpc}{$H+}
unit vy_install;

interface

uses
  SysUtils;

const
  InstallerCommandCount = 5;

type
  TInstallerStep = (
    isHardware,
    isProfile,
    isTarget,
    isPartition,
    isConsent,
    isSummary
  );

  TInstallerProfileState = (
    ipsNoProfile,
    ipsEvidenceMissing,
    ipsEvidenceInvalid,
    ipsUnmatched,
    ipsAmbiguous,
    ipsValidated
  );

  TInstallerCommand = (
    icBack,
    icNext,
    icCancel,
    icPreview,
    icJournal
  );

  TInstallerPreviewStep = (
    isTargetPreview,
    isPartitionPreview,
    isConsentPreview
  );

  { Ус╕ значення в record вже нормал╕зован╕ backend-ом.
    Ц╕ поля ╓ read-only metadata для показу, а не доказом, створеним FPC. }
  TInstallerEvidence = record
    ReportPresent: Boolean;
    ReportFresh: Boolean;
    ProfileSelected: Boolean;
    ProfileState: TInstallerProfileState;
    ProfileMatchesReport: Boolean;
    TargetIdentityCaptured: Boolean;
    SelectedDiskIndex: LongInt;
    PlanPreviewAvailable: Boolean;
    JournalAvailable: Boolean;

    ReportId: string;
    ReportSchemaVersion: string;
    ProfileSlug: string;
    ProfileVendor: string;
    ProfileModel: string;
    ProfileSourceDigest: string;
    ProfileMatchDetails: string;
    PlanDigest: string;
    PlanRefusal: string;      { чому плану нема: показу╓ться зам╕сть мовчання }
    PlanSummary: string;      { рядки розм╕тки через #10; лише для показу }
    PackagesAvailable: Boolean; { джерело пакет╕в дало перев╕рений зв╕т; лише для показу }
    PackagesSummary: string;  { рядки через #10: покол╕ння й пакети }
    PackagesRefusal: string[200]; { чому списку пакет╕в нема }
    ConsentStepIndex: LongInt;
    ConsentStepPurpose: string;
    ConsentStepDigest: string;

    ConfirmedCount: LongInt;
    KnownLimitationsCount: LongInt;
    NotAssessedCount: LongInt;
    ConfirmedDetails: string;
    KnownLimitationsDetails: string;
    NotAssessedDetails: string;
  end;

  TInstallerState = record
    Current: TInstallerStep;
    Evidence: TInstallerEvidence;
    EvidenceRestricted: Boolean;
    PreviewOnly: Boolean;
    PreviewRequested: Boolean;
    JournalRequested: Boolean;
    Cancelled: Boolean;
  end;

procedure InstallerEvidenceClear(var Evidence: TInstallerEvidence);
procedure InstallerInit(var State: TInstallerState;
  const Evidence: TInstallerEvidence);
procedure InstallerRefresh(var State: TInstallerState);

function InstallerStepTitle(Step: TInstallerStep): string;
function InstallerProfileStateText(ProfileState: TInstallerProfileState): string;
function InstallerCommandLabel(Command: TInstallerCommand): string;
function InstallerCommandEnabled(const State: TInstallerState;
  Command: TInstallerCommand): Boolean;
function InstallerHandleCommand(var State: TInstallerState;
  Command: TInstallerCommand): Boolean;

function InstallerEvidenceAllowsDownstream(
  const Evidence: TInstallerEvidence): Boolean;
function InstallerPreviewOnlyReason(const State: TInstallerState): string;
function InstallerStepAvailable(const State: TInstallerState;
  Step: TInstallerPreviewStep): Boolean;
function InstallerStepDisabledReason(const State: TInstallerState;
  Step: TInstallerPreviewStep): string;
function InstallerProofSummary(const Evidence: TInstallerEvidence): UTF8String;

function InstallerSelfTest(out Failures: string): Boolean;

implementation

procedure AddLine(var TextValue: UTF8String; const Line: UTF8String);
begin
  if TextValue <> '' then
    TextValue := TextValue + UTF8String(LineEnding);
  TextValue := TextValue + Line;
end;

function EvidenceDetailsOrPlaceholder(const Value: string): UTF8String;
begin
  if Trim(Value) = '' then
    Result := #$C4#$C5#$D4#$C1#$CC#$A6' '#$C4#$CF#$CB#$C1#$DA#$A6#$D7' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$C4#$C1#$CE#$CF''
  else
    Result := UTF8String(Value);
end;

function InstallerStepTitle(Step: TInstallerStep): string;
begin
  case Step of
    isHardware:  Result := #$EF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1'';
    isProfile:   Result := #$F0#$D2#$CF#$C6#$A6#$CC#$D8'';
    isTarget:    Result := #$E3#$A6#$CC#$D8' ('#$C4#$C9#$D3#$CB')';
    isPartition: Result := #$F2#$CF#$DA#$CD#$A6#$D4#$CB#$C1' ('#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4')';
    isConsent:   Result := #$FA#$C7#$CF#$C4#$C1' ('#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4')';
    isSummary:   Result := #$F0#$A6#$C4#$D3#$D5#$CD#$CF#$CB'';
  else
    Result := #$EE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$CB#$D2#$CF#$CB'';
  end;
end;

function InstallerProfileStateText(
  ProfileState: TInstallerProfileState): string;
begin
  case ProfileState of
    ipsNoProfile:       Result := #$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$CE#$C5' '#$CF#$C2#$D2#$C1#$CE#$CF'';
    ipsEvidenceMissing: Result := #$D5' '#$D0#$D2#$CF#$C6#$A6#$CC#$A6' '#$CE#$C5#$CD#$C1#$A4' '#$C6#$C1#$CA#$CC#$C1' '#$C4#$CF#$CB#$C1#$DA#$A6#$D7' evidence.json';
    ipsEvidenceInvalid: Result := #$D0#$C1#$CB#$C5#$D4' '#$C4#$CF#$CB#$C1#$DA#$A6#$D7' '#$CE#$C5#$D7#$C1#$CC#$A6#$C4#$CE#$C9#$CA'';
    ipsUnmatched:       Result := #$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA#$A6' '#$DA#$D7#$A6#$D4#$CF#$CD'';
    ipsAmbiguous:       Result := #$DA#$C2#$A6#$C7' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0' '#$CE#$C5#$CF#$C4#$CE#$CF#$DA#$CE#$C1#$DE#$CE#$C9#$CA'';
    ipsValidated:       Result := #$C4#$CF#$CB#$C1#$DA#$C9' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$C5#$CE#$CF'';
  else
    Result := #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$D3#$D4#$C1#$CE' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0'';
  end;
end;

function InstallerCommandLabel(Command: TInstallerCommand): string;
begin
  case Command of
    icBack:    Result := #$EE#$C1#$DA#$C1#$C4'';
    icNext:    Result := #$E4#$C1#$CC#$A6'';
    icCancel:  Result := #$F3#$CB#$C1#$D3#$D5#$D7#$C1#$D4#$C9'';
    icPreview: Result := #$F0#$CF#$D0#$C5#$D2#$C5#$C4#$CE#$A6#$CA' '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4'';
    icJournal: Result := #$F6#$D5#$D2#$CE#$C1#$CC'';
  else
    Result := #$EE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$CB#$CF#$CD#$C1#$CE#$C4#$C1'';
  end;
end;

function InstallerEvidenceAllowsDownstream(
  const Evidence: TInstallerEvidence): Boolean;
begin
  Result := Evidence.ReportPresent and Evidence.ReportFresh
    and Evidence.ProfileSelected
    and (Evidence.ProfileState = ipsValidated)
    and Evidence.ProfileMatchesReport;
end;

procedure InstallerRefresh(var State: TInstallerState);
begin
  State.EvidenceRestricted :=
    not InstallerEvidenceAllowsDownstream(State.Evidence);

  { Окремо╖ APPLY-команди в тип╕ TInstallerCommand нема╓.
    Нав╕ть повний наб╕р evidence не зм╕ню╓ контракт виконання лише для попереднього перегляду. }
  State.PreviewOnly := True;
end;

procedure InstallerEvidenceClear(var Evidence: TInstallerEvidence);
begin
  Evidence.ReportPresent := False;
  Evidence.ReportFresh := False;
  Evidence.ProfileSelected := False;
  Evidence.ProfileState := ipsNoProfile;
  Evidence.ProfileMatchesReport := False;
  Evidence.TargetIdentityCaptured := False;
  Evidence.SelectedDiskIndex := -1;
  Evidence.PlanPreviewAvailable := False;
  Evidence.JournalAvailable := False;
  Evidence.ReportId := '';
  Evidence.ReportSchemaVersion := '';
  Evidence.ProfileSlug := '';
  Evidence.ProfileVendor := '';
  Evidence.ProfileModel := '';
  Evidence.ProfileSourceDigest := '';
  Evidence.ProfileMatchDetails := '';
  Evidence.PlanDigest := '';
  Evidence.PlanSummary := '';
  Evidence.PlanRefusal := '';
  Evidence.PackagesAvailable := False;
  Evidence.PackagesSummary := '';
  Evidence.PackagesRefusal := '';
  Evidence.ConsentStepIndex := 0;
  Evidence.ConsentStepPurpose := '';
  Evidence.ConsentStepDigest := '';
  Evidence.ConfirmedCount := 0;
  Evidence.KnownLimitationsCount := 0;
  Evidence.NotAssessedCount := 0;
  Evidence.ConfirmedDetails := '';
  Evidence.KnownLimitationsDetails := '';
  Evidence.NotAssessedDetails := '';
end;

procedure InstallerInit(var State: TInstallerState;
  const Evidence: TInstallerEvidence);
begin
  State.Current := isHardware;
  State.Evidence := Evidence;
  State.EvidenceRestricted := True;
  State.PreviewOnly := True;
  State.PreviewRequested := False;
  State.JournalRequested := False;
  State.Cancelled := False;
  InstallerRefresh(State);
end;

function CanAdvance(const State: TInstallerState): Boolean;
begin
  if State.Cancelled then
    Exit(False);

  case State.Current of
    isHardware:
      Result := State.Evidence.ReportPresent and State.Evidence.ReportFresh
        and (Trim(State.Evidence.ReportId) <> '');

    { Без точного проф╕лю "Дал╕" вимкнено. Д╕агностичний перегляд - окрема read-only команда. }
    isProfile:
      Result := InstallerEvidenceAllowsDownstream(State.Evidence);

    isTarget:
      Result := InstallerEvidenceAllowsDownstream(State.Evidence)
        and State.Evidence.TargetIdentityCaptured;

    isPartition:
      Result := InstallerEvidenceAllowsDownstream(State.Evidence)
        and State.Evidence.TargetIdentityCaptured
        and State.Evidence.PlanPreviewAvailable;

    { Це лише огляд точних digest-╕в; Pascal не створю╓ ConsentGrant. }
    isConsent:
      Result := InstallerStepAvailable(State, isConsentPreview);

    isSummary:
      Result := False;
  else
    Result := False;
  end;
end;

function InstallerCommandEnabled(const State: TInstallerState;
  Command: TInstallerCommand): Boolean;
begin
  case Command of
    icBack:
      Result := (not State.Cancelled) and (State.Current <> isHardware);
    icNext:
      Result := CanAdvance(State);
    icCancel:
      Result := (not State.Cancelled) and (State.Current <> isSummary);
    icPreview:
      Result := State.Evidence.ReportPresent;
    icJournal:
      Result := State.Evidence.JournalAvailable;
  else
    Result := False;
  end;
end;

function InstallerStepAvailable(const State: TInstallerState;
  Step: TInstallerPreviewStep): Boolean;
begin
  case Step of
    isTargetPreview:
      Result := InstallerEvidenceAllowsDownstream(State.Evidence);

    isPartitionPreview:
      Result := InstallerEvidenceAllowsDownstream(State.Evidence)
        and State.Evidence.TargetIdentityCaptured
        and State.Evidence.PlanPreviewAvailable;

    isConsentPreview:
      Result := InstallerEvidenceAllowsDownstream(State.Evidence)
        and State.Evidence.TargetIdentityCaptured
        and State.Evidence.PlanPreviewAvailable
        and (Trim(State.Evidence.PlanDigest) <> '')
        and (Trim(State.Evidence.ConsentStepPurpose) <> '')
        and (Trim(State.Evidence.ConsentStepDigest) <> '');
  else
    Result := False;
  end;
end;

function InstallerStepDisabledReason(const State: TInstallerState;
  Step: TInstallerPreviewStep): string;
begin
  Result := '';
  if InstallerStepAvailable(State, Step) then
    Exit;

  if not State.Evidence.ReportPresent then
  begin
    Result := #$FA#$D7#$A6#$D4' wsm-hwcheck '#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6#$CA'.';
    Exit;
  end;
  if not State.Evidence.ReportFresh then
  begin
    Result := #$FA#$D7#$A6#$D4' wsm-hwcheck '#$DA#$C1#$D3#$D4#$C1#$D2#$A6#$D7'; '#$D0#$CF#$D4#$D2#$A6#$C2#$CE#$C5' '#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$DA#$DE#$C9#$D4#$D5#$D7#$C1#$CE#$CE#$D1'.';
    Exit;
  end;

  if not InstallerEvidenceAllowsDownstream(State.Evidence) then
  begin
    case State.Evidence.ProfileState of
      ipsNoProfile:
        Result := #$E1#$D0#$C1#$D2#$C1#$D4#$CE#$C9#$CA' '#$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$CE#$C5' '#$CF#$C2#$D2#$C1#$CE#$CF'.';
      ipsEvidenceMissing:
        Result := #$F5' '#$D0#$D2#$CF#$C6#$A6#$CC#$A6' '#$CE#$C5#$CD#$C1#$A4' '#$C6#$C1#$CA#$CC#$C1' '#$C4#$CF#$CB#$C1#$DA#$A6#$D7' evidence.json.';
      ipsEvidenceInvalid:
        Result := #$F0#$C1#$CB#$C5#$D4' '#$C4#$CF#$CB#$C1#$DA#$A6#$D7' '#$CE#$C5' '#$D0#$D2#$CF#$CA#$DB#$CF#$D7' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$D5'.';
      ipsUnmatched:
        Result := #$F0#$D2#$CF#$C6#$A6#$CC#$D8' '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D0#$CF#$D4#$CF#$DE#$CE#$C9#$CD' '#$DA#$D7#$A6#$D4#$CF#$CD' '#$D0#$D2#$CF' '#$CF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1'.';
      ipsAmbiguous:
        Result := #$EB#$A6#$CC#$D8#$CB#$C1' '#$D0#$D2#$CF#$C6#$A6#$CC#$A6#$D7' '#$DA#$C2#$A6#$C7#$C1#$C0#$D4#$D8#$D3#$D1'; '#$C1#$D7#$D4#$CF#$CD#$C1#$D4#$C9#$DE#$CE#$C9#$CA' '#$D7#$C9#$C2#$A6#$D2' '#$DA#$C1#$C2#$CF#$D2#$CF#$CE#$C5#$CE#$C9#$CA'.';
      ipsValidated:
        Result := #$F0#$C5#$D2#$C5#$D7#$A6#$D2#$C5#$CE#$C9#$CA' '#$D0#$C1#$CB#$C5#$D4' '#$C4#$CF#$CB#$C1#$DA#$A6#$D7' '#$CE#$C5' '#$CD#$C1#$A4' '#$A4#$C4#$C9#$CE#$CF#$C7#$CF' '#$D4#$CF#$DE#$CE#$CF#$C7#$CF' '#$DA#$C2#$A6#$C7#$D5' '#$DA#$A6' '#$DA#$D7#$A6#$D4#$CF#$CD'.';
    end;
    Exit;
  end;

  if not State.Evidence.TargetIdentityCaptured then
  begin
    Result := #$B6#$C4#$C5#$CE#$D4#$C9#$DE#$CE#$A6#$D3#$D4#$D8' '#$C3#$A6#$CC#$D8#$CF#$D7#$CF#$C7#$CF' '#$C4#$C9#$D3#$CB#$C1' '#$DD#$C5' '#$CE#$C5' '#$DA#$C1#$C6#$A6#$CB#$D3#$CF#$D7#$C1#$CE#$C1'.';
    Exit;
  end;
  if not State.Evidence.PlanPreviewAvailable then
  begin
    Result := #$E4#$A6#$C1#$C7#$CE#$CF#$D3#$D4#$C9#$DE#$CE#$C9#$CA' '#$D0#$CC#$C1#$CE' '#$D2#$CF#$DA#$C2#$C9#$D4#$D4#$D1' '#$DD#$C5' '#$CE#$C5' '#$D3#$C6#$CF#$D2#$CD#$CF#$D7#$C1#$CE#$CF'.';
    Exit;
  end;
  if Trim(State.Evidence.PlanDigest) = '' then
  begin
    Result := #$F3#$C9#$D3#$D4#$C5#$CD#$C1' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$C4#$C1#$CC#$C1' '#$D7#$A6#$C4#$C2#$C9#$D4#$CF#$CB' '#$D0#$CC#$C1#$CE#$D5'.';
    Exit;
  end;
  if Trim(State.Evidence.ConsentStepPurpose) = '' then
  begin
    Result := #$F3#$C9#$D3#$D4#$C5#$CD#$C1' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$C4#$C1#$CC#$C1' '#$D0#$D2#$C9#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$CB#$D2#$CF#$CB#$D5' '#$DA#$C7#$CF#$C4#$C9'.';
    Exit;
  end;
  if Trim(State.Evidence.ConsentStepDigest) = '' then
    Result := #$F3#$C9#$D3#$D4#$C5#$CD#$C1' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$C4#$C1#$CC#$C1' '#$D7#$A6#$C4#$C2#$C9#$D4#$CF#$CB' '#$CB#$CF#$CE#$CB#$D2#$C5#$D4#$CE#$CF#$C7#$CF' '#$CB#$D2#$CF#$CB#$D5' '#$DA#$C7#$CF#$C4#$C9'.';
end;

function InstallerPreviewOnlyReason(const State: TInstallerState): string;
begin
  if not State.Evidence.ReportPresent then
    Exit(#$FA#$D7#$A6#$D4' wsm-hwcheck '#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$A6#$CA'; '#$CF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$CF#$C3#$A6#$CE#$C5#$CE#$CF'.');
  if not State.Evidence.ReportFresh then
    Exit(#$FA#$D7#$A6#$D4' wsm-hwcheck '#$DA#$C1#$D3#$D4#$C1#$D2#$A6#$D7'; '#$C4#$CF#$DA#$D7#$CF#$CC#$C5#$CE#$CF' '#$CC#$C9#$DB#$C5' '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4' '#$D3#$D4#$C1#$D2#$CF#$C7#$CF' '#$DA#$D7#$A6#$D4#$D5'.');

  if not InstallerEvidenceAllowsDownstream(State.Evidence) then
  begin
    case State.Evidence.ProfileState of
      ipsNoProfile:
        Exit(#$E1#$D0#$C1#$D2#$C1#$D4#$CE#$C9#$CA' '#$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$CE#$C5' '#$CF#$C2#$D2#$C1#$CE#$CF'; '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CA' '#$CC#$C9#$DB#$C5' '#$C4#$A6#$C1#$C7#$CE#$CF#$D3#$D4#$C9#$DE#$CE#$C9#$CA' '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4'.');
      ipsEvidenceMissing:
        Exit(#$F5' '#$D0#$D2#$CF#$C6#$A6#$CC#$A6' '#$CE#$C5#$CD#$C1#$A4' '#$C6#$C1#$CA#$CC#$C1' '#$C4#$CF#$CB#$C1#$DA#$A6#$D7' evidence.json; '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CA' '#$CC#$C9#$DB#$C5' '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4'.');
      ipsEvidenceInvalid:
        Exit(#$F0#$C1#$CB#$C5#$D4' '#$C4#$CF#$CB#$C1#$DA#$A6#$D7' '#$CE#$C5' '#$D0#$D2#$CF#$CA#$DB#$CF#$D7' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$D5'; '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CA' '#$CC#$C9#$DB#$C5' '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4'.');
      ipsUnmatched:
        Exit(#$F0#$D2#$CF#$C6#$A6#$CC#$D8' '#$CE#$C5' '#$DA#$C2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$D0#$CF#$D4#$CF#$DE#$CE#$C9#$CD' '#$DA#$D7#$A6#$D4#$CF#$CD'; '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CA' '#$CC#$C9#$DB#$C5' '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4'.');
      ipsAmbiguous:
        Exit(#$FA#$C2#$A6#$C7' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0' '#$CE#$C5#$CF#$C4#$CE#$CF#$DA#$CE#$C1#$DE#$CE#$C9#$CA'; '#$C1#$D7#$D4#$CF#$CD#$C1#$D4#$C9#$DE#$CE#$C9#$CA' '#$D7#$C9#$C2#$A6#$D2' '#$DA#$C1#$C2#$CF#$D2#$CF#$CE#$C5#$CE#$C9#$CA'.');
      ipsValidated:
        Exit(#$EE#$C5#$CD#$C1#$A4' '#$A4#$C4#$C9#$CE#$CF#$C7#$CF' '#$D4#$CF#$DE#$CE#$CF#$C7#$CF' '#$DA#$C2#$A6#$C7#$D5' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0' '#$DA' '#$D0#$CF#$D4#$CF#$DE#$CE#$C9#$CD' '#$DA#$D7#$A6#$D4#$CF#$CD'.');
    end;
  end;

  Result := #$FA#$C1#$D0#$C9#$D3' '#$CE#$C1' '#$C4#$C9#$D3#$CB' '#$DA#$C1#$D2#$C1#$DA' '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CA': '#$A6#$CE#$D3#$D4#$C1#$CC#$D1#$D4#$CF#$D2' '#$CC#$C9#$DB#$C5' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4' '#$D0#$CC#$C1#$CE' (APPLY '#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CF').';
end;

function InstallerHandleCommand(var State: TInstallerState;
  Command: TInstallerCommand): Boolean;
begin
  Result := False;
  if not InstallerCommandEnabled(State, Command) then
    Exit;

  case Command of
    icBack:
      case State.Current of
        isProfile:   State.Current := isHardware;
        isTarget:    State.Current := isProfile;
        isPartition: State.Current := isTarget;
        isConsent:   State.Current := isPartition;
        isSummary:
          if InstallerEvidenceAllowsDownstream(State.Evidence) then
            State.Current := isConsent
          else
            State.Current := isProfile;
      end;

    icNext:
      case State.Current of
        isHardware:
          State.Current := isProfile;
        isProfile:
          begin
            if not InstallerEvidenceAllowsDownstream(State.Evidence) then
              Exit(False);
            State.Current := isTarget;
          end;
        isTarget:
          State.Current := isPartition;
        isPartition:
          State.Current := isConsent;
        isConsent:
          State.Current := isSummary;
      end;

    icCancel:
      State.Cancelled := True;

    icPreview:
      State.PreviewRequested := True;

    icJournal:
      State.JournalRequested := True;
  end;

  InstallerRefresh(State);
  Result := True;
end;

function InstallerProofSummary(const Evidence: TInstallerEvidence): UTF8String;
var
  ProfileLabel: string;
  ConsentIndexText: string;
begin
  ProfileLabel := Trim(Evidence.ProfileVendor + ' ' + Evidence.ProfileModel);
  if Evidence.ProfileSlug <> '' then
    ProfileLabel := Trim(ProfileLabel + ' (' + Evidence.ProfileSlug + ')');
  if ProfileLabel = '' then
    ProfileLabel := #$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$CE#$C5' '#$CF#$C2#$D2#$C1#$CE#$CF'';

  if Evidence.ConsentStepIndex > 0 then
    ConsentIndexText := IntToStr(Evidence.ConsentStepIndex)
  else
    ConsentIndexText := #$CE#$C5' '#$D0#$C5#$D2#$C5#$C4#$C1#$CE#$CF'';

  Result := '';
  AddLine(Result, #$B6#$C4#$C5#$CE#$D4#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2' '#$DA#$D7#$A6#$D4#$D5': ' + EvidenceDetailsOrPlaceholder(Evidence.ReportId));
  AddLine(Result, #$F7#$C5#$D2#$D3#$A6#$D1' '#$D3#$C8#$C5#$CD#$C9' '#$DA#$D7#$A6#$D4#$D5': ' + EvidenceDetailsOrPlaceholder(Evidence.ReportSchemaVersion));
  AddLine(Result, #$E1#$D0#$C1#$D2#$C1#$D4#$CE#$C9#$CA' '#$D0#$D2#$CF#$C6#$A6#$CC#$D8': ' + UTF8String(ProfileLabel));
  AddLine(Result, #$F7#$A6#$C4#$C2#$C9#$D4#$CF#$CB' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0': ' + EvidenceDetailsOrPlaceholder(Evidence.ProfileSourceDigest));
  AddLine(Result, #$FA#$A6#$D3#$D4#$C1#$D7#$CC#$C5#$CE#$CE#$D1' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0': ' + EvidenceDetailsOrPlaceholder(Evidence.ProfileMatchDetails));
  AddLine(Result, #$F7#$A6#$C4#$C2#$C9#$D4#$CF#$CB' '#$D0#$CC#$C1#$CE#$D5': ' + EvidenceDetailsOrPlaceholder(Evidence.PlanDigest));
  AddLine(Result, #$EB#$D2#$CF#$CB' '#$DA#$C7#$CF#$C4#$C9': ' + UTF8String(ConsentIndexText) +
    ' - ' + EvidenceDetailsOrPlaceholder(Evidence.ConsentStepPurpose));
  AddLine(Result, #$F7#$A6#$C4#$C2#$C9#$D4#$CF#$CB' '#$CB#$CF#$CD#$C1#$CE#$C4#$C9' '#$DA#$C7#$CF#$C4#$C9': ' + EvidenceDetailsOrPlaceholder(Evidence.ConsentStepDigest));
  AddLine(Result, #$F0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CF' (' + UTF8String(IntToStr(Evidence.ConfirmedCount)) +
    '): ' + EvidenceDetailsOrPlaceholder(Evidence.ConfirmedDetails));
  AddLine(Result, #$F7#$A6#$C4#$CF#$CD#$A6' '#$CF#$C2#$CD#$C5#$D6#$C5#$CE#$CE#$D1' (' +
    UTF8String(IntToStr(Evidence.KnownLimitationsCount)) + '): ' +
    EvidenceDetailsOrPlaceholder(Evidence.KnownLimitationsDetails));
  AddLine(Result, #$EE#$C5' '#$CF#$C3#$A6#$CE#$C0#$D7#$C1#$CC#$CF#$D3#$D1' (' +
    UTF8String(IntToStr(Evidence.NotAssessedCount)) + '): ' +
    EvidenceDetailsOrPlaceholder(Evidence.NotAssessedDetails));
end;

procedure SelfTestFailure(var Failures: string; const Message: string);
begin
  if Failures <> '' then
    Failures := Failures + LineEnding;
  Failures := Failures + Message;
end;

procedure Expect(Condition: Boolean; var Failures: string; const Message: string);
begin
  if not Condition then
    SelfTestFailure(Failures, Message);
end;

procedure SetExactSyntheticEvidence(var Evidence: TInstallerEvidence);
begin
  Evidence.ReportPresent := True;
  Evidence.ReportFresh := True;
  Evidence.ProfileSelected := True;
  Evidence.ProfileState := ipsValidated;
  Evidence.ProfileMatchesReport := True;
  Evidence.TargetIdentityCaptured := True;
  Evidence.PlanPreviewAvailable := True;
  Evidence.JournalAvailable := True;
  Evidence.ReportId := 'fixture-report-001';
  Evidence.ReportSchemaVersion := 'fixture-schema-1';
  Evidence.ProfileSlug := 'fixture/vendor-model';
  Evidence.ProfileVendor := 'FixtureVendor';
  Evidence.ProfileModel := 'FixtureModel';
  Evidence.ProfileSourceDigest := 'sha256:fixture-profile';
  Evidence.ProfileMatchDetails := #$CF#$C4#$C9#$CE' '#$D4#$CF#$DE#$CE#$C9#$CA' '#$DA#$C2#$A6#$C7' ('#$D3#$C9#$CE#$D4#$C5#$D4#$C9#$DE#$CE#$A6' '#$C4#$C1#$CE#$A6')';
  Evidence.PlanDigest := 'sha256:fixture-plan';
  Evidence.ConsentStepIndex := 4;
  Evidence.ConsentStepPurpose := #$D3#$C9#$CE#$D4#$C5#$D4#$C9#$DE#$CE#$C9#$CA' '#$CB#$D2#$CF#$CB' '#$DA#$C7#$CF#$C4#$C9'';
  Evidence.ConsentStepDigest := 'sha256:fixture-step';
  Evidence.ConfirmedCount := 1;
  Evidence.KnownLimitationsCount := 1;
  Evidence.NotAssessedCount := 1;
  Evidence.ConfirmedDetails := #$D3#$C9#$CE#$D4#$C5#$D4#$C9#$DE#$CE#$A6' '#$C4#$C1#$CE#$A6': '#$D0#$C5#$D2#$C5#$CC#$A6#$CB' PCI';
  Evidence.KnownLimitationsDetails := #$D3#$C9#$CE#$D4#$C5#$D4#$C9#$DE#$CE#$A6' '#$C4#$C1#$CE#$A6': '#$C6#$D5#$CE#$CB#$C3#$A6#$CF#$CE#$C1#$CC#$D8#$CE#$A6#$D3#$D4#$D8' '#$C7#$D2#$C1#$C6#$A6#$CB#$C9' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$C5#$CE#$CF'';
  Evidence.NotAssessedDetails := #$D3#$C9#$CE#$D4#$C5#$D4#$C9#$DE#$CE#$A6' '#$C4#$C1#$CE#$A6': '#$D0#$D2#$C9#$DA#$D5#$D0#$C9#$CE#$C5#$CE#$CE#$D1' '#$D4#$C1' '#$C1#$D5#$C4#$A6#$CF'';
end;

function InstallerSelfTest(out Failures: string): Boolean;
var
  Evidence: TInstallerEvidence;
  State: TInstallerState;
  Summary: UTF8String;
  ProfileState: TInstallerProfileState;
begin
  Failures := '';

  { Ш╕сть назв у тому самому порядку, що й системний пот╕к. }
  Expect(InstallerStepTitle(isHardware) = #$EF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1'', Failures,
    'hardware step title must be Ukrainian and stable');
  Expect(InstallerStepTitle(isProfile) = #$F0#$D2#$CF#$C6#$A6#$CC#$D8'', Failures,
    'profile step title must match the six-step contract');
  Expect(InstallerStepTitle(isTarget) = #$E3#$A6#$CC#$D8' ('#$C4#$C9#$D3#$CB')', Failures,
    'target step title must identify the selected disk');
  Expect(InstallerStepTitle(isPartition) = #$F2#$CF#$DA#$CD#$A6#$D4#$CB#$C1' ('#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4')', Failures,
    'partition step title must remain preview-only');
  Expect(InstallerStepTitle(isConsent) = #$FA#$C7#$CF#$C4#$C1' ('#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4')', Failures,
    'consent step title must remain review-only');
  Expect(InstallerStepTitle(isSummary) = #$F0#$A6#$C4#$D3#$D5#$CD#$CF#$CB'', Failures,
    'summary must be the final step');

  { 1. Без report ╕нсталятор не переходить до проф╕лю. }
  InstallerEvidenceClear(Evidence);
  InstallerInit(State, Evidence);
  Expect(not InstallerCommandEnabled(State, icNext), Failures,
    'without report, Next must be disabled');
  Expect(not InstallerStepAvailable(State, isTargetPreview), Failures,
    'target preview must be disabled without a report');
  Expect(State.PreviewOnly, Failures,
    'APPLY must remain unavailable without report');
  Expect(InstallerPreviewOnlyReason(State) <> '', Failures,
    'missing report must have a visible reason');

  { 2. Застар╕лий report не ╓ придатним для downstream-переходу. }
  Evidence.ReportPresent := True;
  Evidence.ReportFresh := False;
  InstallerInit(State, Evidence);
  Expect(not InstallerCommandEnabled(State, icNext), Failures,
    'stale report must block Next');

  { 2а. Св╕жий зв╕т без ╕дентиф╕катора не дозволя╓ перейти дал╕. }
  Evidence.ReportFresh := True;
  Evidence.ReportId := '';
  InstallerInit(State, Evidence);
  Expect(not InstallerCommandEnabled(State, icNext), Failures,
    'fresh report without an identifier must block Next');

  { 3. Report ╓, проф╕лю нема╓: на кроц╕ проф╕лю "Дал╕" вимкнено. }
  Evidence.ReportId := 'fixture-report-no-profile';
  Evidence.ProfileSelected := False;
  Evidence.ProfileState := ipsNoProfile;
  InstallerInit(State, Evidence);
  Expect(InstallerCommandEnabled(State, icNext), Failures,
    'fresh report must allow opening the profile step');
  Expect(InstallerHandleCommand(State, icNext), Failures,
    'hardware step must advance to profile step');
  Expect(State.Current = isProfile, Failures,
    'the current step must be profile after a fresh hardware report');
  Expect(not InstallerCommandEnabled(State, icNext), Failures,
    'missing profile evidence must disable Next on the profile step');
  Expect(not InstallerHandleCommand(State, icNext), Failures,
    'profile step without evidence must reject Next');
  Expect(State.Current = isProfile, Failures,
    'without profile evidence the flow must remain on the profile step');
  Expect(State.EvidenceRestricted and State.PreviewOnly, Failures,
    'no profile must keep the whole session preview-only');
  Expect(not InstallerStepAvailable(State, isTargetPreview), Failures,
    'target preview must be disabled without a selected profile');
  Expect(InstallerCommandEnabled(State, icPreview), Failures,
    'read-only diagnostic preview remains a separate available command');

  { 4. Evidence bundle без exact match не в╕дкрива╓ downstream. }
  SetExactSyntheticEvidence(Evidence);
  Evidence.ProfileMatchesReport := False;
  InstallerInit(State, Evidence);
  Expect(not InstallerEvidenceAllowsDownstream(State.Evidence), Failures,
    'validated evidence without a current report match must be restricted');
  Expect(not InstallerStepAvailable(State, isTargetPreview), Failures,
    'target preview must be disabled without an exact profile match');
  Expect(InstallerPreviewOnlyReason(State) <> '', Failures,
    'profile mismatch must explain preview-only mode');

  { 5. Ус╕ негативн╕ profile states лишаються fail-closed. }
  SetExactSyntheticEvidence(Evidence);
  for ProfileState := ipsNoProfile to ipsAmbiguous do
  begin
    Evidence.ProfileState := ProfileState;
    Evidence.ProfileSelected := ProfileState <> ipsNoProfile;
    Evidence.ProfileMatchesReport := True;
    InstallerInit(State, Evidence);
    Expect(not InstallerEvidenceAllowsDownstream(State.Evidence), Failures,
      'missing/invalid/unmatched/ambiguous profile state must block target');
    Expect(not InstallerStepAvailable(State, isTargetPreview), Failures,
      'target preview must remain disabled for every negative profile state');
  end;

  { 6. Вал╕дний evidence не обходить target identity або typed plan. }
  SetExactSyntheticEvidence(Evidence);
  Evidence.TargetIdentityCaptured := False;
  InstallerInit(State, Evidence);
  Expect(InstallerHandleCommand(State, icNext), Failures,
    'fresh report opens profile step even with synthetic profile');
  Expect(InstallerCommandEnabled(State, icNext), Failures,
    'exact profile match permits the profile-to-target step');
  Expect(InstallerHandleCommand(State, icNext), Failures,
    'profile step opens the target identity step');
  Expect(not InstallerCommandEnabled(State, icNext), Failures,
    'missing target identity must block next');
  Evidence.TargetIdentityCaptured := True;
  Evidence.PlanPreviewAvailable := False;
  InstallerInit(State, Evidence);
  InstallerHandleCommand(State, icNext);
  InstallerHandleCommand(State, icNext);
  Expect(InstallerHandleCommand(State, icNext), Failures,
    'target identity opens the partition step even before a plan exists');
  Expect(not InstallerCommandEnabled(State, icNext), Failures,
    'missing plan must block partition next');

  { 7. Consent view needs all exact backend metadata. }
  SetExactSyntheticEvidence(Evidence);
  Evidence.ConsentStepPurpose := '';
  InstallerInit(State, Evidence);
  Expect(not InstallerStepAvailable(State, isConsentPreview), Failures,
    'missing consent purpose must disable consent review');
  Expect(InstallerStepDisabledReason(State, isConsentPreview) <> '', Failures,
    'missing consent purpose must have a non-empty disabled reason');
  Evidence.ConsentStepPurpose := #$D3#$C9#$CE#$D4#$C5#$D4#$C9#$DE#$CE#$C9#$CA' '#$CB#$D2#$CF#$CB' '#$DA#$C7#$CF#$C4#$C9'';
  Evidence.ConsentStepDigest := '';
  InstallerInit(State, Evidence);
  Expect(not InstallerStepAvailable(State, isConsentPreview), Failures,
    'missing step digest must disable consent review');

  { 8. Повний evidence gate дозволя╓ т╕льки read-only preview flow. }
  SetExactSyntheticEvidence(Evidence);
  InstallerInit(State, Evidence);
  Expect(InstallerEvidenceAllowsDownstream(State.Evidence), Failures,
    'synthetic exact profile match must satisfy the evidence gate');
  Expect(State.PreviewOnly, Failures,
    'even exact evidence must not enable APPLY while executor is preview-only');
  Expect(InstallerHandleCommand(State, icNext), Failures,
    'hardware advances to profile');
  Expect(InstallerHandleCommand(State, icNext), Failures,
    'exact profile advances to target');
  Expect(State.Current = isTarget, Failures,
    'exact profile must route to target step');
  Expect(InstallerCommandEnabled(State, icNext), Failures,
    'target step should advance when exact evidence and identity are present');
  Expect(InstallerHandleCommand(State, icNext), Failures,
    'captured target identity advances to partition preview');
  Expect(InstallerStepAvailable(State, isPartitionPreview), Failures,
    'partition preview requires exact profile, identity and read-only plan');
  Expect(InstallerHandleCommand(State, icNext), Failures,
    'available plan advances to consent digest review');
  Expect(InstallerStepAvailable(State, isConsentPreview), Failures,
    'consent review requires plan and step digests');
  Summary := InstallerProofSummary(State.Evidence);
  Expect(Pos('sha256:fixture-plan', string(Summary)) > 0, Failures,
    'summary must expose the exact plan digest');
  Expect(Pos('sha256:fixture-step', string(Summary)) > 0, Failures,
    'summary must expose the exact step digest');
  Expect(Pos('fixture/vendor-model', string(Summary)) > 0, Failures,
    'summary must expose the selected profile');
  Expect(InstallerHandleCommand(State, icNext), Failures,
    'consent digest review advances to summary only');
  Expect(State.Current = isSummary, Failures,
    'preview flow must end in a summary, not execution');
  Expect(State.PreviewOnly, Failures,
    'APPLY must remain disabled even after all evidence checks');

  { 9. Команди preview ╕ journal ╓ одноразовими read-only запитами. }
  Expect(InstallerCommandEnabled(State, icPreview), Failures,
    'diagnostic preview remains available at summary');
  Expect(InstallerHandleCommand(State, icPreview), Failures,
    'preview request must be accepted');
  Expect(State.PreviewRequested, Failures,
    'preview request must be visible to its system owner');
  Expect(InstallerHandleCommand(State, icJournal), Failures,
    'journal request must be accepted when backend journal exists');
  Expect(State.JournalRequested, Failures,
    'journal request must be visible to its system owner');

  { 10. П╕сля скасування navigation блоку╓ться, read-only journal лиша╓ться. }
  InstallerInit(State, Evidence);
  Expect(InstallerHandleCommand(State, icCancel), Failures,
    'cancel command must be accepted');
  Expect(State.Cancelled, Failures,
    'cancel must mark only the module state');
  Expect(not InstallerCommandEnabled(State, icNext), Failures,
    'navigation must be disabled after cancellation');
  Expect(InstallerCommandEnabled(State, icJournal), Failures,
    'read-only journal remains available after cancellation');

  Result := Failures = '';
end;

end.
