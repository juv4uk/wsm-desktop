{ SPDX-License-Identifier: LicenseRef-Volnist }

{ Модель стану інсталятора WSM для цілісної системи Вишня (ADR 0017).

  Це in-process Pascal unit без власного вікна, меню, черги подій або циклу.
  Він містить лише модель кроків, підписи команд і стани їх доступності.

  ВАЖЛИВА МЕЖА ІНТЕГРАЦІЇ:
  - vy_ctrl.pas є системною бібліотекою; vy_install_view.pas використовує
    її TDialog, DlgPaint, DlgKey та DlgClick напряму.
  - vy_cmd реєструє Action=-1 для команд програми, але vy_core.RunAction
    не передає таку команду власнику активного модуля; це поки no-op.
  - vy_wm має системні примітиви WmAddDialog, WmAppReplaceMenu,
    WmTakeAppCmd і WmCloseApp; vy_ctrl малює та обробляє TDialog.
  - vy_install_view і vy_install_shell використовують ці бібліотеки напряму.
    Загальний app-host lifecycle лишається власником системи: він має
    передати WmTakeAppCmd до InstallerShellDispatchAppCommand і забрати
    результат TDialog через InstallerShellConsumeDialogResult. Цей unit
    не створює окремого event loop і не обходить відкладене рішення ADR 0014.

  Усі рішення про достовірність report/profile приймає wsm_install:
  Python profile.py, profile_match.py, freshness.py та plan.py. Прапорці
  TInstallerEvidence — уже перевірені результати, передані системою; цей
  unit не читає JSON, не хешує файли й не повторює валідатори.

  FPC-частина ніколи не викликає wsm_install.apply.apply_plan, runner,
  executor або зовнішні процеси. APPLY не є командою цього модуля.
}

{$mode objfpc}{$H+}{$codepage UTF8}

unit vy_install;

interface

type
  TInstallerStep = (
    isHardware,
    isProfile,
    isTargetPreview,
    isPartitionPreview,
    isConsentPreview,
    isSummary
  );

  TProfileEvidenceState = (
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

  TInstallerEvidence = record
    ReportPresent: Boolean;
    ReportFresh: Boolean;
    ProfileSelected: Boolean;
    ProfileState: TProfileEvidenceState;
    ProfileMatchesReport: Boolean;
    TargetIdentityCaptured: Boolean;
    PlanPreviewAvailable: Boolean;
    JournalAvailable: Boolean;
    { Read-only metadata copied from the canonical wsm_install validators.
      This unit never computes or approves these digests. }
    ReportId: string;
    ReportSchemaVersion: string;
    ProfileSlug: string;
    ProfileVendor: string;
    ProfileModel: string;
    ProfileSourceDigest: string;
    ProfileMatchDetails: string;
    PlanDigest: string;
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
    EvidenceRestricted: Boolean; { звіт/профіль обмежують діагностичні кроки }
    PreviewOnly: Boolean; { виконавець наразі завжди preview-only }
    Cancelled: Boolean;
    PreviewRequested: Boolean;
    JournalRequested: Boolean;
    StepEnabled: array[TInstallerStep] of Boolean;
  end;

const
  InstallerCommandCount = 5;

{ Stable semantic IDs and Ukrainian labels for the system-owned app menu.
  vy_cmd is the shared keyboard-shortcut registry; WmAppReplaceMenu is the
  existing system API for the active program's global-menu contribution.
  This module does not invent or reserve application keyboard shortcuts. }
function InstallerCommandId(Command: TInstallerCommand): string;
function InstallerCommandLabel(Command: TInstallerCommand): string;
function InstallerStepTitle(Step: TInstallerStep): string;

{ Evidence status is passed in only after the canonical wsm_install validators
  have checked the exact report/profile bundle and matching result. }
procedure InstallerInit(var State: TInstallerState;
                        const Evidence: TInstallerEvidence);
procedure InstallerRefresh(var State: TInstallerState);

function InstallerEvidenceAllowsDownstream(const Evidence: TInstallerEvidence): Boolean;
function InstallerCommandEnabled(const State: TInstallerState;
                                 Command: TInstallerCommand): Boolean;
function InstallerStepAvailable(const State: TInstallerState;
                                Step: TInstallerStep): Boolean;
function InstallerStepDisabledReason(const State: TInstallerState;
                                     Step: TInstallerStep): string;
function InstallerCommandDisabledReason(const State: TInstallerState;
                                        Command: TInstallerCommand): string;
function InstallerHandleCommand(var State: TInstallerState;
                                Command: TInstallerCommand): Boolean;

function InstallerProfileStateText(State: TProfileEvidenceState): string;
function InstallerPreviewOnlyReason(const State: TInstallerState): string;
function InstallerProofSummary(const Evidence: TInstallerEvidence): UTF8String;

{ Pure self-test for the model. It neither opens the UI nor touches a disk. }
function InstallerSelfTest(out Failures: string): Boolean;

implementation

uses
  SysUtils;

const
  CommandIds: array[TInstallerCommand] of string = (
    'installer.back',
    'installer.next',
    'installer.cancel',
    'installer.preview',
    'installer.journal'
  );

  CommandLabels: array[TInstallerCommand] of string = (
    'Назад',
    'Далі',
    'Скасувати',
    'Попередній перегляд',
    'Журнал'
  );

  StepTitles: array[TInstallerStep] of string = (
    'Обладнання',
    'Профіль обладнання',
    'Цільовий диск — перегляд',
    'Розмітка — перегляд',
    'Згода — перегляд',
    'Підсумок'
  );

function InstallerCommandId(Command: TInstallerCommand): string;
begin
  Result := CommandIds[Command];
end;

function InstallerCommandLabel(Command: TInstallerCommand): string;
begin
  Result := CommandLabels[Command];
end;

function InstallerStepTitle(Step: TInstallerStep): string;
begin
  Result := StepTitles[Step];
end;

function InstallerEvidenceAllowsDownstream(const Evidence: TInstallerEvidence): Boolean;
begin
  Result :=
    Evidence.ReportPresent and
    Evidence.ReportFresh and
    Evidence.ProfileSelected and
    (Evidence.ProfileState = ipsValidated) and
    Evidence.ProfileMatchesReport;
end;

function EvidenceBlocker(const Evidence: TInstallerEvidence): string;
begin
  if not Evidence.ReportPresent then
    Exit('Звіт wsm_hwcheck відсутній; спочатку потрібна read-only інвентаризація.');
  if not Evidence.ReportFresh then
    Exit('Звіт обладнання застарів; потрібен новий звіт поточної live-сесії.');
  if not Evidence.ProfileSelected then
    Exit('Апаратний профіль не обрано; виберіть точний профіль для цього звіту.');
  if Evidence.ProfileState <> ipsValidated then
    Exit(InstallerProfileStateText(Evidence.ProfileState) + '; доказові кроки вимкнені.');
  if not Evidence.ProfileMatchesReport then
    Exit('Профіль не відповідає точним байтам поточного звіту; зіставлення треба повторити.');
  Result := '';
end;

function EvidenceRequiresPreview(const Evidence: TInstallerEvidence): Boolean;
begin
  Result := not InstallerEvidenceAllowsDownstream(Evidence);
end;

procedure InstallerInit(var State: TInstallerState;
                        const Evidence: TInstallerEvidence);
begin
  State.Current := isHardware;
  State.Evidence := Evidence;
  State.EvidenceRestricted := EvidenceRequiresPreview(Evidence);
  State.PreviewOnly := True; { executor.py відмовляє в dry_run=False навіть із валідним профілем }
  State.Cancelled := False;
  State.PreviewRequested := False;
  State.JournalRequested := False;
  InstallerRefresh(State);
end;

procedure InstallerRefresh(var State: TInstallerState);
var
  Step: TInstallerStep;
begin
  State.EvidenceRestricted := EvidenceRequiresPreview(State.Evidence);
  State.PreviewOnly := True; { валідні докази не вмикають APPLY }

  for Step := Low(TInstallerStep) to High(TInstallerStep) do
    State.StepEnabled[Step] := False;

  { Hardware and profile pages remain visible even when evidence is absent:
    absence is an honest preview state, not a hidden profile-selection guess. }
  State.StepEnabled[isHardware] := True;
  State.StepEnabled[isProfile] := True;

  { Жоден downstream крок не доступний без свіжого report і
    валідованого профілю, однозначно зіставленого з точним report. }
  State.StepEnabled[isTargetPreview] :=
    InstallerEvidenceAllowsDownstream(State.Evidence);
  State.StepEnabled[isPartitionPreview] :=
    InstallerEvidenceAllowsDownstream(State.Evidence) and
    State.Evidence.TargetIdentityCaptured and State.Evidence.PlanPreviewAvailable;
  State.StepEnabled[isConsentPreview] :=
    InstallerEvidenceAllowsDownstream(State.Evidence) and
    State.Evidence.TargetIdentityCaptured and State.Evidence.PlanPreviewAvailable;

  { Summary is always reachable, including when all evidence is missing. }
  State.StepEnabled[isSummary] := True;

  if not State.StepEnabled[State.Current] then
    State.Current := isSummary;
end;

function InstallerStepAvailable(const State: TInstallerState;
                                Step: TInstallerStep): Boolean;
begin
  Result := State.StepEnabled[Step] and (not State.Cancelled);
end;

function InstallerStepDisabledReason(const State: TInstallerState;
                                     Step: TInstallerStep): string;
begin
  Result := '';
  if InstallerStepAvailable(State, Step) then
    Exit;
  if State.Cancelled then
    Exit('Сеанс скасовано; навігація вимкнена.');

  case Step of
    isHardware:
      Result := 'Крок обладнання недоступний.';
    isProfile:
      Result := 'Крок профілю недоступний.';
    isTargetPreview, isPartitionPreview, isConsentPreview:
      begin
        Result := EvidenceBlocker(State.Evidence);
        if Result <> '' then
          Exit;
        if not State.Evidence.TargetIdentityCaptured then
          Exit('Цільовий диск ще не ідентифіковано в поточній сесії.');
        if not State.Evidence.PlanPreviewAvailable then
          Exit('Немає read-only попереднього перегляду плану для цієї цілі.');
        if Step = isTargetPreview then
          Result := 'Попередній перегляд цілі ще не передано системою.'
        else if Step = isPartitionPreview then
          Result := 'Попередній перегляд розмітки ще не сформовано.'
        else
          Result := 'Digest згоди ще не сформовано для підтвердженого плану.';
      end;
    isSummary:
      Result := 'Підсумок завжди доступний.';
  end;
end;

function InstallerCommandDisabledReason(const State: TInstallerState;
                                        Command: TInstallerCommand): string;
var
  Step: TInstallerStep;
begin
  Result := '';
  if InstallerCommandEnabled(State, Command) then
    Exit;

  if State.Cancelled then
  begin
    if Command = icJournal then
      Result := 'Журнал недоступний для читання.'
    else
      Result := 'Сеанс скасовано; команда вимкнена.';
    Exit;
  end;

  case Command of
    icBack:
      Result := 'Немає попереднього доступного кроку.';
    icNext:
      begin
        Result := 'Немає наступного кроку з підтвердженими передумовами.';
        if State.Current < High(TInstallerStep) then
          for Step := Succ(State.Current) to High(TInstallerStep) do
            if not InstallerStepAvailable(State, Step) then
            begin
              Result := InstallerStepDisabledReason(State, Step);
              Break;
            end;
      end;
    icCancel:
      Result := 'Сеанс уже скасовано.';
    icPreview:
      Result := 'Попередній перегляд недоступний у поточному стані.';
    icJournal:
      Result := 'Журнал недоступний для читання.';
  end;
end;

function HasLaterStep(const State: TInstallerState): Boolean;
var
  Step: TInstallerStep;
begin
  Result := False;
  if State.Current = High(TInstallerStep) then
    Exit;
  for Step := Succ(State.Current) to High(TInstallerStep) do
    if InstallerStepAvailable(State, Step) then
      Exit(True);
end;

function HasEarlierStep(const State: TInstallerState): Boolean;
var
  Step: TInstallerStep;
begin
  Result := False;
  if State.Current = Low(TInstallerStep) then
    Exit;
  for Step := Pred(State.Current) downto Low(TInstallerStep) do
    if InstallerStepAvailable(State, Step) then
      Exit(True);
end;

function InstallerCommandEnabled(const State: TInstallerState;
                                 Command: TInstallerCommand): Boolean;
begin
  if State.Cancelled then
    Exit((Command = icJournal) and State.Evidence.JournalAvailable);

  case Command of
    icBack:
      Result := HasEarlierStep(State);
    icNext:
      Result := HasLaterStep(State);
    icCancel:
      Result := True;
    icPreview:
      Result := True;
    icJournal:
      Result := State.Evidence.JournalAvailable;
  else
    Result := False;
  end;
end;

function MoveToNext(var State: TInstallerState): Boolean;
var
  Step: TInstallerStep;
begin
  Result := False;
  if State.Current = High(TInstallerStep) then
    Exit;
  for Step := Succ(State.Current) to High(TInstallerStep) do
    if InstallerStepAvailable(State, Step) then
    begin
      State.Current := Step;
      Exit(True);
    end;
end;

function MoveToPrevious(var State: TInstallerState): Boolean;
var
  Step: TInstallerStep;
begin
  Result := False;
  if State.Current = Low(TInstallerStep) then
    Exit;
  for Step := Pred(State.Current) downto Low(TInstallerStep) do
    if InstallerStepAvailable(State, Step) then
    begin
      State.Current := Step;
      Exit(True);
    end;
end;

function InstallerHandleCommand(var State: TInstallerState;
                                Command: TInstallerCommand): Boolean;
begin
  Result := False;
  if not InstallerCommandEnabled(State, Command) then
    Exit;

  case Command of
    icBack:
      Result := MoveToPrevious(State);
    icNext:
      Result := MoveToNext(State);
    icCancel:
      begin
        State.Cancelled := True;
        Result := True;
      end;
    icPreview:
      begin
        State.PreviewRequested := True;
        Result := True;
      end;
    icJournal:
      begin
        State.JournalRequested := True;
        Result := True;
      end;
  end;
end;

function InstallerProfileStateText(State: TProfileEvidenceState): string;
begin
  case State of
    ipsNoProfile:       Result := 'Профіль не обрано';
    ipsEvidenceMissing: Result := 'evidence.json відсутній';
    ipsEvidenceInvalid: Result := 'evidence.json не пройшов перевірку';
    ipsUnmatched:       Result := 'Профіль не збігається з поточним звітом';
    ipsAmbiguous:       Result := 'Збіг профілю неоднозначний';
    ipsValidated:       Result := 'Докази профілю перевірені'
  else
    Result := 'Стан профілю невідомий';
  end;
end;

function InstallerPreviewOnlyReason(const State: TInstallerState): string;
begin
  if State.EvidenceRestricted then
  begin
    if not State.Evidence.ReportPresent then
      Exit('Звіт wsm_hwcheck відсутній');
    if not State.Evidence.ReportFresh then
      Exit('Звіт обладнання не підтверджений як актуальний');
    if not State.Evidence.ProfileSelected then
      Exit('Апаратний профіль не обрано');
    if State.Evidence.ProfileState <> ipsValidated then
      Exit(InstallerProfileStateText(State.Evidence.ProfileState));
    if not State.Evidence.ProfileMatchesReport then
      Exit('Докази профілю не збігаються з точними байтами поточного звіту');
  end;
  Result := 'Навіть із валідним профілем APPLY недоступний: wsm_install.executor зараз preview-only.';
end;

function EvidenceDetailsOrPlaceholder(const Details: string): UTF8String;
begin
  if Details = '' then
    Result := UTF8String('деталі доказів не передані')
  else
    Result := UTF8String(Details);
end;

function InstallerProofSummary(const Evidence: TInstallerEvidence): UTF8String;
var
  ConsentIndexText: string;
  ProfileLabel: string;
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

  Result :=
    UTF8String('Report ID: ') + EvidenceDetailsOrPlaceholder(Evidence.ReportId) + UTF8String(LineEnding) +
    UTF8String('Версія схеми report: ') + EvidenceDetailsOrPlaceholder(Evidence.ReportSchemaVersion) + UTF8String(LineEnding) +
    UTF8String('Апаратний профіль: ') +
      UTF8String(ProfileLabel) + UTF8String(LineEnding) +
    UTF8String('Digest джерела профілю: ') + EvidenceDetailsOrPlaceholder(Evidence.ProfileSourceDigest) + UTF8String(LineEnding) +
    UTF8String('Зіставлення профілю: ') + EvidenceDetailsOrPlaceholder(Evidence.ProfileMatchDetails) + UTF8String(LineEnding) +
    UTF8String('Digest плану: ') + EvidenceDetailsOrPlaceholder(Evidence.PlanDigest) + UTF8String(LineEnding) +
    UTF8String('Крок згоди: ') + UTF8String(ConsentIndexText) +
      UTF8String(' — ') + EvidenceDetailsOrPlaceholder(Evidence.ConsentStepPurpose) + UTF8String(LineEnding) +
    UTF8String('Digest команди згоди: ') + EvidenceDetailsOrPlaceholder(Evidence.ConsentStepDigest) + UTF8String(LineEnding) +
    UTF8String('Підтверджено: ') + UTF8String(IntToStr(Evidence.ConfirmedCount)) + UTF8String(' — ') +
      EvidenceDetailsOrPlaceholder(Evidence.ConfirmedDetails) + UTF8String(LineEnding) +
    UTF8String('Відомі обмеження: ') + UTF8String(IntToStr(Evidence.KnownLimitationsCount)) + UTF8String(' — ') +
      EvidenceDetailsOrPlaceholder(Evidence.KnownLimitationsDetails) + UTF8String(LineEnding) +
    UTF8String('Не оцінювалося: ') + UTF8String(IntToStr(Evidence.NotAssessedCount)) + UTF8String(' — ') +
      EvidenceDetailsOrPlaceholder(Evidence.NotAssessedDetails);
end;

procedure AddFailure(var Failures: string; const Message: string);
begin
  if Failures <> '' then
    Failures := Failures + LineEnding;
  Failures := Failures + Message;
end;

function Expect(Condition: Boolean; var Failures: string;
                const Message: string): Boolean;
begin
  Result := Condition;
  if not Condition then
    AddFailure(Failures, Message);
end;

function InstallerSelfTest(out Failures: string): Boolean;
var
  State: TInstallerState;
  Evidence: TInstallerEvidence;
begin
  Failures := '';

  FillChar(Evidence, SizeOf(Evidence), 0);
  Evidence.ProfileState := ipsNoProfile;
  InstallerInit(State, Evidence);
  Expect(State.PreviewOnly, Failures, 'executor must remain preview-only');
  Expect(State.EvidenceRestricted, Failures, 'missing report/profile must restrict evidence-dependent steps');
  Expect(InstallerStepAvailable(State, isHardware), Failures, 'hardware page must be visible');
  Expect(InstallerStepAvailable(State, isProfile), Failures, 'profile page must explain absence');
  Expect(not InstallerStepAvailable(State, isTargetPreview), Failures, 'target page needs a fresh report');
  Expect(not InstallerCommandEnabled(State, icJournal), Failures, 'journal is disabled when unavailable');
  Expect(InstallerCommandEnabled(State, icPreview), Failures, 'preview must remain available');

  Evidence.ReportPresent := True;
  Evidence.ReportFresh := True;
  Evidence.ProfileSelected := False;
  Evidence.ProfileState := ipsNoProfile;
  Evidence.TargetIdentityCaptured := True;
  Evidence.PlanPreviewAvailable := True;
  Evidence.JournalAvailable := True;
  Evidence.ConfirmedCount := 2;
  Evidence.KnownLimitationsCount := 1;
  Evidence.NotAssessedCount := 7;
  Evidence.ConfirmedDetails := 'PCI inventory: pass; boot mode: UEFI';
  Evidence.KnownLimitationsDetails := 'GPU acceleration: fail';
  Evidence.NotAssessedDetails := 'suspend/resume; Wi-Fi audio';
  InstallerInit(State, Evidence);
  Expect(State.PreviewOnly, Failures, 'no selected profile must remain preview-only');
  Expect(not InstallerStepAvailable(State, isTargetPreview), Failures,
         'target preview must stay disabled without a selected profile');
  Expect(not InstallerStepAvailable(State, isPartitionPreview), Failures,
         'partition preview must stay disabled without a selected profile');
  Expect(not InstallerStepAvailable(State, isConsentPreview), Failures,
         'consent preview must stay disabled without a selected profile');
  Expect(Pos('профіль не обрано', LowerCase(InstallerStepDisabledReason(State, isTargetPreview))) > 0,
         Failures, 'disabled target step must explain the missing profile');
  Expect(Pos('профіль не обрано', LowerCase(InstallerStepDisabledReason(State, isPartitionPreview))) > 0,
         Failures, 'disabled partition step must explain the missing profile');

  Evidence.ProfileSelected := True;
  Evidence.ProfileState := ipsValidated;
  Evidence.ProfileMatchesReport := True;
  Evidence.ReportId := 'fixture-report-001';
  Evidence.ReportSchemaVersion := 'fixture-schema-1';
  Evidence.ProfileSlug := 'fixture/vendor/model';
  Evidence.ProfileVendor := 'FixtureVendor';
  Evidence.ProfileModel := 'FixtureModel';
  Evidence.ProfileSourceDigest := 'sha256:fixture-profile';
  Evidence.ProfileMatchDetails := 'one exact match (synthetic)';
  Evidence.PlanDigest := 'sha256:fixture-plan';
  Evidence.ConsentStepIndex := 4;
  Evidence.ConsentStepPurpose := 'synthetic destructive step';
  Evidence.ConsentStepDigest := 'sha256:fixture-step';
  InstallerInit(State, Evidence);
  Expect(InstallerEvidenceAllowsDownstream(Evidence), Failures,
         'fresh report and exactly matched validated evidence open downstream preview');
  Expect(InstallerStepAvailable(State, isTargetPreview), Failures,
         'target preview is enabled only after the evidence gate');
  Expect(InstallerStepAvailable(State, isPartitionPreview), Failures,
         'partition preview is enabled after evidence, identity and plan gates');
  Expect(InstallerStepAvailable(State, isConsentPreview), Failures,
         'consent digest preview is enabled after evidence, identity and plan gates');

  Evidence.TargetIdentityCaptured := False;
  InstallerInit(State, Evidence);
  Expect(not InstallerStepAvailable(State, isPartitionPreview), Failures,
         'partition preview requires captured disk identity');
  Expect(not InstallerStepAvailable(State, isConsentPreview), Failures,
         'consent preview requires captured disk identity');
  Expect(Pos('не ідентифіковано', LowerCase(InstallerStepDisabledReason(State, isPartitionPreview))) > 0,
         Failures, 'disabled partition step explains missing target identity');

  Evidence.TargetIdentityCaptured := True;
  Evidence.PlanPreviewAvailable := False;
  InstallerInit(State, Evidence);
  Expect(not InstallerStepAvailable(State, isPartitionPreview), Failures,
         'partition preview requires a read-only plan');
  Expect(not InstallerStepAvailable(State, isConsentPreview), Failures,
         'consent preview requires a read-only plan');
  Expect(Pos('попереднього перегляду плану', LowerCase(InstallerStepDisabledReason(State, isConsentPreview))) > 0,
         Failures, 'disabled consent step explains the absent plan');

  Evidence.PlanPreviewAvailable := True;
  Evidence.ReportFresh := False;
  InstallerInit(State, Evidence);
  Expect(not InstallerStepAvailable(State, isTargetPreview), Failures,
         'stale hardware report closes target preview despite a valid profile');
  Expect(not InstallerStepAvailable(State, isPartitionPreview), Failures,
         'stale hardware report closes partition preview despite captured identity');
  Expect(not InstallerStepAvailable(State, isConsentPreview), Failures,
         'stale hardware report closes consent preview despite a plan');
  Expect(Pos('застарів', LowerCase(InstallerStepDisabledReason(State, isTargetPreview))) > 0,
         Failures, 'stale report has a visible disabled reason');

  Evidence.ReportFresh := True;
  Evidence.ProfileState := ipsEvidenceInvalid;
  InstallerInit(State, Evidence);
  Expect(not InstallerStepAvailable(State, isTargetPreview), Failures,
         'invalid profile evidence closes target preview');
  Evidence.ProfileState := ipsAmbiguous;
  InstallerInit(State, Evidence);
  Expect(not InstallerStepAvailable(State, isTargetPreview), Failures,
         'ambiguous profile evidence closes target preview');
  Evidence.ProfileState := ipsUnmatched;
  InstallerInit(State, Evidence);
  Expect(not InstallerStepAvailable(State, isTargetPreview), Failures,
         'unmatched profile closes target preview');
  Evidence.ProfileState := ipsValidated;
  Evidence.ProfileMatchesReport := False;
  InstallerInit(State, Evidence);
  Expect(not InstallerStepAvailable(State, isTargetPreview), Failures,
         'profile/report mismatch closes target preview');
  Expect(Pos('не відповідає', LowerCase(InstallerStepDisabledReason(State, isTargetPreview))) > 0,
         Failures, 'profile/report mismatch has a visible disabled reason');

  Evidence.ProfileMatchesReport := True;
  InstallerInit(State, Evidence);
  Expect(InstallerStepAvailable(State, isTargetPreview), Failures,
         'restored fresh matching profile/report reopens target preview');
  Expect(Pos(UTF8String('Підтверджено: 2'), InstallerProofSummary(Evidence)) > 0,
         Failures, 'confirmed evidence count must be shown separately');
  Expect(Pos(UTF8String('Відомі обмеження: 1'), InstallerProofSummary(Evidence)) > 0,
         Failures, 'known limitations must remain separate');
  Expect(Pos(UTF8String('Не оцінювалося: 7'), InstallerProofSummary(Evidence)) > 0,
         Failures, 'not-assessed count must remain separate');
  Expect(Pos('PCI inventory: pass', InstallerProofSummary(Evidence)) > 0,
         Failures, 'confirmed evidence details must be visible');
  Expect(Pos('GPU acceleration: fail', InstallerProofSummary(Evidence)) > 0,
         Failures, 'known limitation details must be visible');
  Expect(Pos('suspend/resume; Wi-Fi audio', InstallerProofSummary(Evidence)) > 0,
         Failures, 'not-assessed details must be visible');
  Expect(Pos('fixture-report-001', InstallerProofSummary(Evidence)) > 0,
         Failures, 'report identifier must be shown to the operator');
  Expect(Pos('fixture/vendor/model', InstallerProofSummary(Evidence)) > 0,
         Failures, 'selected profile identity must be shown');
  Expect(Pos('sha256:fixture-plan', InstallerProofSummary(Evidence)) > 0,
         Failures, 'canonical plan digest must be shown before consent');
  Expect(Pos('sha256:fixture-step', InstallerProofSummary(Evidence)) > 0,
         Failures, 'step digest must be shown before consent');
  Expect(Pos('synthetic destructive step', InstallerProofSummary(Evidence)) > 0,
         Failures, 'consent step purpose must be visible');

  Evidence.ProfileSelected := True;
  Evidence.ProfileState := ipsValidated;
  Evidence.ProfileMatchesReport := True;
  InstallerInit(State, Evidence);
  Expect(State.PreviewOnly, Failures, 'a validated profile must not enable APPLY while executor is preview-only');
  Expect(not State.EvidenceRestricted, Failures, 'a fresh matching validated bundle clears only the evidence restriction');
  Expect(Pos('wsm_install.executor', InstallerPreviewOnlyReason(State)) > 0,
         Failures, 'the preview reason must name the backend APPLY limitation');
  Expect(InstallerCommandEnabled(State, icNext), Failures, 'next is enabled when a later page exists');
  Expect(InstallerHandleCommand(State, icNext), Failures, 'next command is handled');
  Expect(State.Current = isProfile, Failures, 'next moves from hardware to profile');
  Expect(InstallerHandleCommand(State, icJournal), Failures, 'journal command is handled when available');
  Expect(State.JournalRequested, Failures, 'journal request is surfaced to the system');
  Expect(InstallerHandleCommand(State, icPreview), Failures, 'preview command is handled');
  Expect(State.PreviewRequested, Failures, 'preview request is surfaced to the system');
  Expect(InstallerHandleCommand(State, icBack), Failures, 'back command is handled');
  Expect(State.Current = isHardware, Failures, 'back returns to hardware');

  Evidence.ProfileState := ipsEvidenceInvalid;
  InstallerInit(State, Evidence);
  Expect(State.PreviewOnly, Failures, 'invalid evidence must remain preview-only');
  Expect(State.EvidenceRestricted, Failures, 'invalid evidence must restrict evidence-dependent steps');

  Evidence.ProfileState := ipsAmbiguous;
  InstallerInit(State, Evidence);
  Expect(State.PreviewOnly, Failures, 'ambiguous profile matching must remain preview-only');
  Expect(State.EvidenceRestricted, Failures, 'ambiguous matching must restrict evidence-dependent steps');

  Evidence.ProfileState := ipsValidated;
  Evidence.ProfileMatchesReport := False;
  InstallerInit(State, Evidence);
  Expect(State.PreviewOnly, Failures, 'report/profile byte mismatch must remain preview-only');
  Expect(State.EvidenceRestricted, Failures, 'report/profile mismatch must restrict evidence-dependent steps');

  Evidence.ProfileMatchesReport := True;
  InstallerInit(State, Evidence);
  Expect(InstallerHandleCommand(State, icCancel), Failures, 'cancel command is handled');
  Expect(State.Cancelled, Failures, 'cancel state is recorded');
  Expect(not InstallerCommandEnabled(State, icNext), Failures, 'all navigation stops after cancel');
  Expect(not InstallerCommandEnabled(State, icBack), Failures, 'back is disabled after cancel');
  Expect(InstallerCommandEnabled(State, icJournal), Failures,
         'read-only journal remains available after cancel');
  Expect(InstallerHandleCommand(State, icJournal), Failures,
         'journal can be opened after cancel when it exists');
  Expect(State.JournalRequested, Failures,
         'post-cancel journal request is surfaced to the system');

  Result := Failures = '';
end;

end.
