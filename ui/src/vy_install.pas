{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Модель інсталятора як модуля системи Вишня (ADR 0017).

  Цей unit приймає лише нормалізовані результати wsm_install. Він не читає
  JSON/evidence.json, не виявляє диски, не обчислює digest-и, не виконує
  зовнішні команди й не має циклу подій.

  executor.py у поточному контракті preview-only. Тому PreviewOnly завжди
  True: валідний hardware profile не створює дозволу на APPLY. }

{$mode fpc}{$H+}{$CODEPAGE UTF8}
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

  { Усі значення в record вже нормалізовані backend-ом.
    Ці поля є read-only metadata для показу, а не доказом, створеним FPC. }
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
    PlanRefusal: string;      { чому плану нема: показується замість мовчання }
    PlanSummary: string;      { рядки розмітки через #10; лише для показу }
    PackagesAvailable: Boolean; { джерело пакетів дало перевірений звіт; лише для показу }
    PackagesSummary: string;  { рядки через #10: покоління й пакети }
    PackagesRefusal: string[200]; { чому списку пакетів нема }
    ImageAvailable: Boolean;   { host уміє записати образ системи у файл }
    ImageStatus: string[200];  { підсумок останнього запису; порожньо, якщо не було }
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

function InstallerSelfTest(var Failures: string): Boolean;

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
    EvidenceDetailsOrPlaceholder := 'деталі доказів не передано'
  else
    EvidenceDetailsOrPlaceholder := UTF8String(Value);
end;

function InstallerStepTitle(Step: TInstallerStep): string;
begin
  case Step of
    isHardware:  InstallerStepTitle := 'Обладнання';
    isProfile:   InstallerStepTitle := 'Профіль';
    isTarget:    InstallerStepTitle := 'Ціль (диск)';
    isPartition: InstallerStepTitle := 'Розмітка (перегляд)';
    isConsent:   InstallerStepTitle := 'Згода (перегляд)';
    isSummary:   InstallerStepTitle := 'Підсумок';
  else
    InstallerStepTitle := 'Невідомий крок';
  end;
end;

function InstallerProfileStateText(
  ProfileState: TInstallerProfileState): string;
begin
  case ProfileState of
    ipsNoProfile:       InstallerProfileStateText := 'профіль не обрано';
    ipsEvidenceMissing: InstallerProfileStateText := 'у профілі немає файла доказів evidence.json';
    ipsEvidenceInvalid: InstallerProfileStateText := 'пакет доказів невалідний';
    ipsUnmatched:       InstallerProfileStateText := 'профіль не збігається зі звітом';
    ipsAmbiguous:       InstallerProfileStateText := 'збіг профілю неоднозначний';
    ipsValidated:       InstallerProfileStateText := 'докази перевірено';
  else
    InstallerProfileStateText := 'невідомий стан профілю';
  end;
end;

function InstallerCommandLabel(Command: TInstallerCommand): string;
begin
  case Command of
    icBack:    InstallerCommandLabel := 'Назад';
    icNext:    InstallerCommandLabel := 'Далі';
    icCancel:  InstallerCommandLabel := 'Скасувати';
    icPreview: InstallerCommandLabel := 'Попередній перегляд';
    icJournal: InstallerCommandLabel := 'Журнал';
  else
    InstallerCommandLabel := 'Невідома команда';
  end;
end;

function InstallerEvidenceAllowsDownstream(
  const Evidence: TInstallerEvidence): Boolean;
begin
  InstallerEvidenceAllowsDownstream := Evidence.ReportPresent and Evidence.ReportFresh
    and Evidence.ProfileSelected
    and (Evidence.ProfileState = ipsValidated)
    and Evidence.ProfileMatchesReport;
end;

procedure InstallerRefresh(var State: TInstallerState);
begin
  State.EvidenceRestricted :=
    not InstallerEvidenceAllowsDownstream(State.Evidence);

  { Окремої APPLY-команди в типі TInstallerCommand немає.
    Навіть повний набір evidence не змінює контракт виконання лише для попереднього перегляду. }
  State.PreviewOnly := True;
end;

procedure InstallerEvidenceClear(var Evidence: TInstallerEvidence);
begin
  Evidence.ImageAvailable := False;
  Evidence.ImageStatus := '';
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
      CanAdvance := State.Evidence.ReportPresent and State.Evidence.ReportFresh
        and (Trim(State.Evidence.ReportId) <> '');

    { Без точного профілю "Далі" вимкнено. Діагностичний перегляд - окрема read-only команда. }
    isProfile:
      CanAdvance := InstallerEvidenceAllowsDownstream(State.Evidence);

    isTarget:
      CanAdvance := InstallerEvidenceAllowsDownstream(State.Evidence)
        and State.Evidence.TargetIdentityCaptured;

    isPartition:
      CanAdvance := InstallerEvidenceAllowsDownstream(State.Evidence)
        and State.Evidence.TargetIdentityCaptured
        and State.Evidence.PlanPreviewAvailable;

    { Це лише огляд точних digest-ів; Pascal не створює ConsentGrant. }
    isConsent:
      CanAdvance := InstallerStepAvailable(State, isConsentPreview);

    isSummary:
      CanAdvance := False;
  else
    CanAdvance := False;
  end;
end;

function InstallerCommandEnabled(const State: TInstallerState;
  Command: TInstallerCommand): Boolean;
begin
  case Command of
    icBack:
      InstallerCommandEnabled := (not State.Cancelled) and (State.Current <> isHardware);
    icNext:
      InstallerCommandEnabled := CanAdvance(State);
    icCancel:
      InstallerCommandEnabled := (not State.Cancelled) and (State.Current <> isSummary);
    icPreview:
      InstallerCommandEnabled := State.Evidence.ReportPresent;
    icJournal:
      InstallerCommandEnabled := State.Evidence.JournalAvailable;
  else
    InstallerCommandEnabled := False;
  end;
end;

function InstallerStepAvailable(const State: TInstallerState;
  Step: TInstallerPreviewStep): Boolean;
begin
  case Step of
    isTargetPreview:
      InstallerStepAvailable := InstallerEvidenceAllowsDownstream(State.Evidence);

    isPartitionPreview:
      InstallerStepAvailable := InstallerEvidenceAllowsDownstream(State.Evidence)
        and State.Evidence.TargetIdentityCaptured
        and State.Evidence.PlanPreviewAvailable;

    isConsentPreview:
      InstallerStepAvailable := InstallerEvidenceAllowsDownstream(State.Evidence)
        and State.Evidence.TargetIdentityCaptured
        and State.Evidence.PlanPreviewAvailable
        and (Trim(State.Evidence.PlanDigest) <> '')
        and (Trim(State.Evidence.ConsentStepPurpose) <> '')
        and (Trim(State.Evidence.ConsentStepDigest) <> '');
  else
    InstallerStepAvailable := False;
  end;
end;

function InstallerStepDisabledReason(const State: TInstallerState;
  Step: TInstallerPreviewStep): string;
begin
  InstallerStepDisabledReason := '';
  if InstallerStepAvailable(State, Step) then
    Exit;

  if not State.Evidence.ReportPresent then
  begin
    InstallerStepDisabledReason := 'Звіт wsm-hwcheck відсутній.';
    Exit;
  end;
  if not State.Evidence.ReportFresh then
  begin
    InstallerStepDisabledReason := 'Звіт wsm-hwcheck застарів; потрібне повторне зчитування.';
    Exit;
  end;

  if not InstallerEvidenceAllowsDownstream(State.Evidence) then
  begin
    case State.Evidence.ProfileState of
      ipsNoProfile:
        InstallerStepDisabledReason := 'Апаратний профіль не обрано.';
      ipsEvidenceMissing:
        InstallerStepDisabledReason := 'У профілі немає файла доказів evidence.json.';
      ipsEvidenceInvalid:
        InstallerStepDisabledReason := 'Пакет доказів не пройшов перевірку.';
      ipsUnmatched:
        InstallerStepDisabledReason := 'Профіль не збігається з поточним звітом про обладнання.';
      ipsAmbiguous:
        InstallerStepDisabledReason := 'Кілька профілів збігаються; автоматичний вибір заборонений.';
      ipsValidated:
        InstallerStepDisabledReason := 'Перевірений пакет доказів не має єдиного точного збігу зі звітом.';
    end;
    Exit;
  end;

  if not State.Evidence.TargetIdentityCaptured then
  begin
    InstallerStepDisabledReason := 'Ідентичність цільового диска ще не зафіксована.';
    Exit;
  end;
  if not State.Evidence.PlanPreviewAvailable then
  begin
    InstallerStepDisabledReason := 'Діагностичний план розбиття ще не сформовано.';
    Exit;
  end;
  if Trim(State.Evidence.PlanDigest) = '' then
  begin
    InstallerStepDisabledReason := 'Система перевірки не передала відбиток плану.';
    Exit;
  end;
  if Trim(State.Evidence.ConsentStepPurpose) = '' then
  begin
    InstallerStepDisabledReason := 'Система перевірки не передала призначення кроку згоди.';
    Exit;
  end;
  if Trim(State.Evidence.ConsentStepDigest) = '' then
    InstallerStepDisabledReason := 'Система перевірки не передала відбиток конкретного кроку згоди.';
end;

function InstallerPreviewOnlyReason(const State: TInstallerState): string;
begin
  if not State.Evidence.ReportPresent then
    Exit('Звіт wsm-hwcheck відсутній; обладнання не оцінено.');
  if not State.Evidence.ReportFresh then
    Exit('Звіт wsm-hwcheck застарів; дозволено лише перегляд старого звіту.');

  if not InstallerEvidenceAllowsDownstream(State.Evidence) then
  begin
    case State.Evidence.ProfileState of
      ipsNoProfile:
        Exit('Апаратний профіль не обрано; доступний лише діагностичний перегляд.');
      ipsEvidenceMissing:
        Exit('У профілі немає файла доказів evidence.json; доступний лише перегляд.');
      ipsEvidenceInvalid:
        Exit('Пакет доказів не пройшов перевірку; доступний лише перегляд.');
      ipsUnmatched:
        Exit('Профіль не збігається з поточним звітом; доступний лише перегляд.');
      ipsAmbiguous:
        Exit('Збіг профілю неоднозначний; автоматичний вибір заборонений.');
      ipsValidated:
        Exit('Немає єдиного точного збігу профілю з поточним звітом.');
    end;
  end;

  InstallerPreviewOnlyReason := 'Запис на диск зараз недоступний: інсталятор лише показує план (APPLY вимкнено).';
end;

function InstallerHandleCommand(var State: TInstallerState;
  Command: TInstallerCommand): Boolean;
begin
  InstallerHandleCommand := False;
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
  InstallerHandleCommand := True;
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
    ProfileLabel := 'профіль не обрано';

  if Evidence.ConsentStepIndex > 0 then
    ConsentIndexText := IntToStr(Evidence.ConsentStepIndex)
  else
    ConsentIndexText := 'не передано';

  InstallerProofSummary := '';
  AddLine(InstallerProofSummary, 'Ідентифікатор звіту: ' + EvidenceDetailsOrPlaceholder(Evidence.ReportId));
  AddLine(InstallerProofSummary, 'Версія схеми звіту: ' + EvidenceDetailsOrPlaceholder(Evidence.ReportSchemaVersion));
  AddLine(InstallerProofSummary, 'Апаратний профіль: ' + UTF8String(ProfileLabel));
  AddLine(InstallerProofSummary, 'Відбиток джерела профілю: ' + EvidenceDetailsOrPlaceholder(Evidence.ProfileSourceDigest));
  AddLine(InstallerProofSummary, 'Зіставлення профілю: ' + EvidenceDetailsOrPlaceholder(Evidence.ProfileMatchDetails));
  AddLine(InstallerProofSummary, 'Відбиток плану: ' + EvidenceDetailsOrPlaceholder(Evidence.PlanDigest));
  AddLine(InstallerProofSummary, 'Крок згоди: ' + UTF8String(ConsentIndexText) +
    ' - ' + EvidenceDetailsOrPlaceholder(Evidence.ConsentStepPurpose));
  AddLine(InstallerProofSummary, 'Відбиток команди згоди: ' + EvidenceDetailsOrPlaceholder(Evidence.ConsentStepDigest));
  AddLine(InstallerProofSummary, 'Підтверджено (' + UTF8String(IntToStr(Evidence.ConfirmedCount)) +
    '): ' + EvidenceDetailsOrPlaceholder(Evidence.ConfirmedDetails));
  AddLine(InstallerProofSummary, 'Відомі обмеження (' +
    UTF8String(IntToStr(Evidence.KnownLimitationsCount)) + '): ' +
    EvidenceDetailsOrPlaceholder(Evidence.KnownLimitationsDetails));
  AddLine(InstallerProofSummary, 'Не оцінювалося (' +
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
  Evidence.ProfileMatchDetails := 'один точний збіг (синтетичні дані)';
  Evidence.PlanDigest := 'sha256:fixture-plan';
  Evidence.ConsentStepIndex := 4;
  Evidence.ConsentStepPurpose := 'синтетичний крок згоди';
  Evidence.ConsentStepDigest := 'sha256:fixture-step';
  Evidence.ConfirmedCount := 1;
  Evidence.KnownLimitationsCount := 1;
  Evidence.NotAssessedCount := 1;
  Evidence.ConfirmedDetails := 'синтетичні дані: перелік PCI';
  Evidence.KnownLimitationsDetails := 'синтетичні дані: функціональність графіки не перевірено';
  Evidence.NotAssessedDetails := 'синтетичні дані: призупинення та аудіо';
end;

function InstallerSelfTest(var Failures: string): Boolean;
var
  Evidence: TInstallerEvidence;
  State: TInstallerState;
  Summary: UTF8String;
  ProfileState: TInstallerProfileState;
begin
  Failures := '';

  { Шість назв у тому самому порядку, що й системний потік. }
  Expect(InstallerStepTitle(isHardware) = 'Обладнання', Failures,
    'hardware step title must be Ukrainian and stable');
  Expect(InstallerStepTitle(isProfile) = 'Профіль', Failures,
    'profile step title must match the six-step contract');
  Expect(InstallerStepTitle(isTarget) = 'Ціль (диск)', Failures,
    'target step title must identify the selected disk');
  Expect(InstallerStepTitle(isPartition) = 'Розмітка (перегляд)', Failures,
    'partition step title must remain preview-only');
  Expect(InstallerStepTitle(isConsent) = 'Згода (перегляд)', Failures,
    'consent step title must remain review-only');
  Expect(InstallerStepTitle(isSummary) = 'Підсумок', Failures,
    'summary must be the final step');

  { 1. Без report інсталятор не переходить до профілю. }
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

  { 2. Застарілий report не є придатним для downstream-переходу. }
  Evidence.ReportPresent := True;
  Evidence.ReportFresh := False;
  InstallerInit(State, Evidence);
  Expect(not InstallerCommandEnabled(State, icNext), Failures,
    'stale report must block Next');

  { 2а. Свіжий звіт без ідентифікатора не дозволяє перейти далі. }
  Evidence.ReportFresh := True;
  Evidence.ReportId := '';
  InstallerInit(State, Evidence);
  Expect(not InstallerCommandEnabled(State, icNext), Failures,
    'fresh report without an identifier must block Next');

  { 3. Report є, профілю немає: на кроці профілю "Далі" вимкнено. }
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

  { 4. Evidence bundle без exact match не відкриває downstream. }
  SetExactSyntheticEvidence(Evidence);
  Evidence.ProfileMatchesReport := False;
  InstallerInit(State, Evidence);
  Expect(not InstallerEvidenceAllowsDownstream(State.Evidence), Failures,
    'validated evidence without a current report match must be restricted');
  Expect(not InstallerStepAvailable(State, isTargetPreview), Failures,
    'target preview must be disabled without an exact profile match');
  Expect(InstallerPreviewOnlyReason(State) <> '', Failures,
    'profile mismatch must explain preview-only mode');

  { 5. Усі негативні profile states лишаються fail-closed. }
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

  { 6. Валідний evidence не обходить target identity або typed plan. }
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
  Evidence.ConsentStepPurpose := 'синтетичний крок згоди';
  Evidence.ConsentStepDigest := '';
  InstallerInit(State, Evidence);
  Expect(not InstallerStepAvailable(State, isConsentPreview), Failures,
    'missing step digest must disable consent review');

  { 8. Повний evidence gate дозволяє тільки read-only preview flow. }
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

  { 9. Команди preview і journal є одноразовими read-only запитами. }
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

  { 10. Після скасування navigation блокується, read-only journal лишається. }
  InstallerInit(State, Evidence);
  Expect(InstallerHandleCommand(State, icCancel), Failures,
    'cancel command must be accepted');
  Expect(State.Cancelled, Failures,
    'cancel must mark only the module state');
  Expect(not InstallerCommandEnabled(State, icNext), Failures,
    'navigation must be disabled after cancellation');
  Expect(InstallerCommandEnabled(State, icJournal), Failures,
    'read-only journal remains available after cancellation');

  InstallerSelfTest := Failures = '';
end;

end.
