{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Чиста модель потоку інсталятора WSM.

  Це не UI, runner або міст до Python. Модуль зберігає лише стан,
  який майбутній системний frontend зможе показати через API Вишні.
  Він не створює вікон, меню, циклу подій, не читає введення, не запускає
  команди й не визначає безпечність операцій.

  Ідентифікатори команд тут є лише намірами UI. Поточні vy_cmd/vy_core
  не мають dispatcher-а обробників активного модуля, тому ці ID ще
  не зареєстровані як виконувані команди.

  executor.py наразі безумовно preview-only: жоден evidence bundle
  не може ввімкнути APPLY у цій моделі.
}
unit wsm_install_steps;

{$mode objfpc}{$H+}

interface

const
  StepMax = 5;
  CmdPerStepMax = 5;
  ObservationMax = 32;

  icBack    = 'installer.back';
  icNext    = 'installer.next';
  icCancel  = 'installer.cancel';
  icPreview = 'installer.preview';
  icJournal = 'installer.journal';

type
  TReportState = (rsMissing, rsValid, rsInvalid);
  TProfileState = (psAbsent, psWithoutEvidence, psInvalid, psValid);
  TTargetState = (tsUnknown, tsReady, tsAmbiguous, tsLiveMedia, tsChanged);
  TLayoutState = (lsUnavailable, lsReady, lsInvalid);

  TEvidenceState = (esConfirmed, esKnownLimitation, esNotAssessed);
  TEvidenceKind = (ekInventory, ekFunctionalTest, ekProfile, ekEnvironment);

  TStepId = (siHardware, siProfile, siTarget, siPartitionPreview, siReview);
  TMode = (moPreviewOnly);

  TObservation = record
    Step: TStepId;
    Kind: TEvidenceKind;
    State: TEvidenceState;
    Name: string;
    Value: string;
    Source: string;
    Detail: string;
  end;

  TInstallerContext = record
    ReportState: TReportState;
    ReportId: string;
    ReportSchema: string;
    ReportSource: string;
    ReportReason: string;

    ProfileState: TProfileState;
    ProfileSlug: string;
    ProfileSource: string;
    ProfileReason: string;

    TargetState: TTargetState;
    TargetPath: string;
    TargetReason: string;

    LayoutState: TLayoutState;
    LayoutReason: string;
    JournalAvailable: Boolean;

    ObservationCount: LongInt;
    Observation: array[0..ObservationMax - 1] of TObservation;
  end;

  TStepCommand = record
    Id: string;
    Enabled: Boolean;
    Reason: string;
  end;

  TStep = record
    Id: TStepId;
    Number: LongInt;
    Title: string;
    HardwareSummary: string;
    ProfileSummary: string;
    CommandCount: LongInt;
    Command: array[0..CmdPerStepMax - 1] of TStepCommand;
  end;

  TInstallerModel = record
    Mode: TMode;
    ReportState: TReportState;
    ProfileState: TProfileState;
    TargetState: TTargetState;
    LayoutState: TLayoutState;
    ReportId: string;
    ReportSchema: string;
    ProfileSlug: string;
    HardwareSummary: string;
    StepCount: LongInt;
    Step: array[0..StepMax - 1] of TStep;
    ObservationCount: LongInt;
    Observation: array[0..ObservationMax - 1] of TObservation;
  end;

function ModeFor(ReportState: TReportState;
  ProfileState: TProfileState): TMode;
function BuildModel(const Context: TInstallerContext): TInstallerModel;
function FindCommand(const Model: TInstallerModel; StepIndex: LongInt;
  const CmdId: string): LongInt;
function CanRun(const Model: TInstallerModel; StepIndex: LongInt;
  const CmdId: string): Boolean;
function CanApply(const Model: TInstallerModel): Boolean;

implementation

procedure AddCommand(var S: TStep; const Id: string; Enabled: Boolean;
  const Reason: string);
begin
  if S.CommandCount >= CmdPerStepMax then
    Exit;
  S.Command[S.CommandCount].Id := Id;
  S.Command[S.CommandCount].Enabled := Enabled;
  S.Command[S.CommandCount].Reason := Reason;
  Inc(S.CommandCount);
end;

procedure AddStep(var M: TInstallerModel; Id: TStepId; const Title,
  HardwareSummary, ProfileSummary: string);
var
  N: LongInt;
begin
  if M.StepCount >= StepMax then
    Exit;
  N := M.StepCount;
  M.Step[N].Id := Id;
  M.Step[N].Number := N;
  M.Step[N].Title := Title;
  M.Step[N].HardwareSummary := HardwareSummary;
  M.Step[N].ProfileSummary := ProfileSummary;
  M.Step[N].CommandCount := 0;
  Inc(M.StepCount);
end;

function ModeFor(ReportState: TReportState;
  ProfileState: TProfileState): TMode;
begin
  { Evidence is not authorization. Executor.py currently rejects APPLY. }
  Result := moPreviewOnly;
end;

function BuildModel(const Context: TInstallerContext): TInstallerModel;
var
  M: TInstallerModel;
  I, N: LongInt;
  CanContinueFromHardware, CanContinueFromProfile,
    CanContinueFromTarget, CanContinueFromLayout: Boolean;
  HardwareSummary, ProfileSummary, ReportWhy, ProfileWhy, Why: string;
begin
  M.StepCount := 0;
  M.ObservationCount := 0;
  M.Mode := ModeFor(Context.ReportState, Context.ProfileState);
  M.ReportState := Context.ReportState;
  M.ProfileState := Context.ProfileState;
  M.TargetState := Context.TargetState;
  M.LayoutState := Context.LayoutState;
  M.ReportId := Context.ReportId;
  M.ReportSchema := Context.ReportSchema;
  M.ProfileSlug := Context.ProfileSlug;

  N := Context.ObservationCount;
  if N < 0 then N := 0;
  if N > ObservationMax then N := ObservationMax;
  M.ObservationCount := N;
  for I := 0 to N - 1 do
    M.Observation[I] := Context.Observation[I];

  HardwareSummary := 'Звіт wsm_hwcheck: ';
  case Context.ReportState of
    rsMissing: HardwareSummary := HardwareSummary + 'відсутній';
    rsValid: HardwareSummary := HardwareSummary + 'формат перевірено';
    rsInvalid: HardwareSummary := HardwareSummary + 'некоректний або несумісний';
  end;
  if Context.ReportId <> '' then
    HardwareSummary := HardwareSummary + '; ID=' + Context.ReportId;
  if Context.ReportSchema <> '' then
    HardwareSummary := HardwareSummary + '; schema=' + Context.ReportSchema;
  if Context.ReportSource <> '' then
    HardwareSummary := HardwareSummary + '; source=' + Context.ReportSource;
  if Context.ReportReason <> '' then
    HardwareSummary := HardwareSummary + '; ' + Context.ReportReason;
  M.HardwareSummary := HardwareSummary;

  case Context.ProfileState of
    psAbsent: ProfileSummary := 'Профіль: не знайдено; лише діагностичний preview';
    psWithoutEvidence: ProfileSummary := 'Профіль: без evidence.json; лише preview';
    psInvalid: ProfileSummary := 'Профіль: evidence невалідний; не використовувати';
    psValid: ProfileSummary := 'Профіль: evidence валідний; це не дозвіл на APPLY';
  end;
  if Context.ProfileSlug <> '' then
    ProfileSummary := ProfileSummary + '; slug=' + Context.ProfileSlug;
  if Context.ProfileSource <> '' then
    ProfileSummary := ProfileSummary + '; source=' + Context.ProfileSource;
  if Context.ProfileReason <> '' then
    ProfileSummary := ProfileSummary + '; ' + Context.ProfileReason;

  CanContinueFromHardware := Context.ReportState = rsValid;
  ReportWhy := Context.ReportReason;
  if ReportWhy = '' then
    case Context.ReportState of
      rsMissing: ReportWhy := 'спершу потрібен звіт wsm_hwcheck';
      rsInvalid: ReportWhy := 'звіт wsm_hwcheck не пройшов перевірку';
      rsValid: ReportWhy := '';
    end;

  CanContinueFromProfile :=
    (Context.ReportState = rsValid) and (Context.ProfileState = psValid);
  ProfileWhy := Context.ProfileReason;
  if ProfileWhy = '' then
    if Context.ReportState <> rsValid then
      ProfileWhy := ReportWhy
    else
      case Context.ProfileState of
        psAbsent: ProfileWhy := 'спершу потрібно вибрати апаратний профіль';
        psWithoutEvidence: ProfileWhy := 'у профілю немає валідного evidence.json';
        psInvalid: ProfileWhy := 'evidence.json не пройшов перевірку';
        psValid: ProfileWhy := '';
      end;

  CanContinueFromTarget :=
    CanContinueFromProfile and (Context.TargetState = tsReady);
  CanContinueFromLayout :=
    CanContinueFromTarget and (Context.LayoutState = lsReady);

  AddStep(M, siHardware, 'Огляд обладнання', HardwareSummary, ProfileSummary);
  AddCommand(M.Step[0], icNext, CanContinueFromHardware, ReportWhy);
  AddCommand(M.Step[0], icPreview, True, '');
  AddCommand(M.Step[0], icJournal, Context.JournalAvailable,
    'журнал ще недоступний');
  AddCommand(M.Step[0], icCancel, True, '');

  AddStep(M, siProfile, 'Апаратний профіль і докази',
    HardwareSummary, ProfileSummary);
  AddCommand(M.Step[1], icBack, True, '');
  AddCommand(M.Step[1], icNext, CanContinueFromProfile, ProfileWhy);
  AddCommand(M.Step[1], icPreview, True, '');
  AddCommand(M.Step[1], icJournal, Context.JournalAvailable,
    'журнал ще недоступний');
  AddCommand(M.Step[1], icCancel, True, '');

  AddStep(M, siTarget, 'Цільовий диск', HardwareSummary, ProfileSummary);
  AddCommand(M.Step[2], icBack, True, '');
  Why := '';
  if not CanContinueFromProfile then
    Why := ProfileWhy
  else if Context.TargetReason <> '' then
    Why := Context.TargetReason
  else
    case Context.TargetState of
      tsUnknown: Why := 'ціль ще не ідентифіковано';
      tsAmbiguous: Why := 'ціль неоднозначна';
      tsLiveMedia: Why := 'live media не може бути ціллю';
      tsChanged: Why := 'ідентичність цілі змінилася; перевірку треба повторити';
      tsReady: Why := '';
    end;
  AddCommand(M.Step[2], icNext, CanContinueFromTarget, Why);
  AddCommand(M.Step[2], icPreview, True, '');
  AddCommand(M.Step[2], icJournal, Context.JournalAvailable,
    'журнал ще недоступний');
  AddCommand(M.Step[2], icCancel, True, '');

  AddStep(M, siPartitionPreview, 'Попередній перегляд розбиття',
    HardwareSummary, ProfileSummary);
  AddCommand(M.Step[3], icBack, True, '');
  Why := '';
  if not CanContinueFromTarget then
  begin
    if not CanContinueFromProfile then
      Why := ProfileWhy
    else if Context.TargetReason <> '' then
      Why := Context.TargetReason
    else
      case Context.TargetState of
        tsUnknown: Why := 'ціль ще не ідентифіковано';
        tsAmbiguous: Why := 'ціль неоднозначна';
        tsLiveMedia: Why := 'live media не може бути ціллю';
        tsChanged: Why := 'ідентичність цілі змінилася; перевірку треба повторити';
        tsReady: Why := '';
      end;
  end
  else if Context.LayoutReason <> '' then
    Why := Context.LayoutReason
  else
    case Context.LayoutState of
      lsUnavailable: Why := 'план розбиття ще не сформований';
      lsInvalid: Why := 'план розбиття некоректний';
      lsReady: Why := '';
    end;
  AddCommand(M.Step[3], icNext, CanContinueFromLayout, Why);
  AddCommand(M.Step[3], icPreview, True, '');
  AddCommand(M.Step[3], icJournal, Context.JournalAvailable,
    'журнал ще недоступний');
  AddCommand(M.Step[3], icCancel, True, '');

  AddStep(M, siReview, 'Перевірка плану', HardwareSummary, ProfileSummary);
  AddCommand(M.Step[4], icBack, True, '');
  AddCommand(M.Step[4], icPreview, True, '');
  AddCommand(M.Step[4], icJournal, Context.JournalAvailable,
    'журнал ще недоступний');
  AddCommand(M.Step[4], icNext, False,
    'APPLY безумовно вимкнено в wsm_install.executor.py');
  AddCommand(M.Step[4], icCancel, True, '');

  Result := M;
end;

function FindCommand(const Model: TInstallerModel; StepIndex: LongInt;
  const CmdId: string): LongInt;
var
  I: LongInt;
begin
  Result := -1;
  if (StepIndex < 0) or (StepIndex >= Model.StepCount) then
    Exit;
  for I := 0 to Model.Step[StepIndex].CommandCount - 1 do
    if Model.Step[StepIndex].Command[I].Id = CmdId then
      Exit(I);
end;

function CanRun(const Model: TInstallerModel; StepIndex: LongInt;
  const CmdId: string): Boolean;
var
  I: LongInt;
begin
  I := FindCommand(Model, StepIndex, CmdId);
  if I < 0 then
    Exit(False);
  Result := Model.Step[StepIndex].Command[I].Enabled;
end;

function CanApply(const Model: TInstallerModel): Boolean;
begin
  Result := False;
end;

end.
