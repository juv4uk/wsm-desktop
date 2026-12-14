{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Семантичний каталог кроків WSM для глобального меню Вишні.

  Власник реальної моделі evidence/target/plan — vy_install.pas.
  Цей unit є її компактною проєкцією для перевірок доступності кроків:
  він не читає звіти, не перевіряє профілі та не приймає рішень безпеки.

  Команди тут мають лише стабільні ID. Локальних shortcut bindings немає:
  клавіші програми ще не ратифіковані; системний shell формує меню через
  WmAppReplaceMenu і доставляє app commands через чергу Вишні.
}
unit wsm_install_steps;

{$mode objfpc}{$H+}{$codepage UTF8}

interface

const
  StepMax = 6;
  CmdPerStepMax = 5;

  icBack    = 'installer.back';
  icNext    = 'installer.next';
  icCancel  = 'installer.cancel';
  icPreview = 'installer.preview';
  icJournal = 'installer.journal';

type
  TEvidence = (evProven, evKnownLimit, evNotAssessed);
  TMode = (moPreviewOnly, moEvidenceReady);

  TStepCommand = record
    Id: string;
    Enabled: Boolean;
    Reason: string;
  end;

  TStep = record
    Number: LongInt;
    Title: string;
    Evidence: TEvidence;
    CommandCount: LongInt;
    Command: array[0..CmdPerStepMax - 1] of TStepCommand;
  end;

  TStepModel = record
    Count: LongInt;
    Steps: array[0..StepMax - 1] of TStep;
  end;

{ Готовність вимагає свіжого hardware report і валідованого exact-match
  профілю. Це про доступ до read-only evidence preview, не про APPLY. }
function ModeFor(ReportPresent, ReportFresh, ProfileFound,
  ProfileHasEvidence, ProfileMatchesReport: Boolean): TMode;

function BuildModel(Mode: TMode): TStepModel;
function FindCommand(const Model: TStepModel; StepIndex: LongInt;
  const CmdId: string): LongInt;
function CanRun(const Model: TStepModel; StepIndex: LongInt;
  const CmdId: string): Boolean;

implementation

function ModeFor(ReportPresent, ReportFresh, ProfileFound,
  ProfileHasEvidence, ProfileMatchesReport: Boolean): TMode;
begin
  if ReportPresent and ReportFresh and ProfileFound and
     ProfileHasEvidence and ProfileMatchesReport then
    Result := moEvidenceReady
  else
    Result := moPreviewOnly;
end;

procedure AddCmd(var Step: TStep; const Id: string; Enabled: Boolean;
  const Reason: string);
var
  Index: LongInt;
begin
  if Step.CommandCount >= CmdPerStepMax then
    Exit;
  Index := Step.CommandCount;
  Step.Command[Index].Id := Id;
  Step.Command[Index].Enabled := Enabled;
  Step.Command[Index].Reason := Reason;
  Inc(Step.CommandCount);
end;

procedure AddStep(var Model: TStepModel; const Title: string;
  Evidence: TEvidence);
var
  Index: LongInt;
begin
  if Model.Count >= StepMax then
    Exit;
  Index := Model.Count;
  Model.Steps[Index].Number := Index;
  Model.Steps[Index].Title := Title;
  Model.Steps[Index].Evidence := Evidence;
  Model.Steps[Index].CommandCount := 0;
  Inc(Model.Count);
end;

function BuildModel(Mode: TMode): TStepModel;
var
  M: TStepModel;
begin
  FillChar(M, SizeOf(M), 0);

  AddStep(M, 'Огляд обладнання', evProven);
  AddCmd(M.Steps[0], icNext, True, '');
  AddCmd(M.Steps[0], icJournal, True, '');
  AddCmd(M.Steps[0], icCancel, True, '');

  AddStep(M, 'Апаратний профіль', evProven);
  AddCmd(M.Steps[1], icBack, True, '');
  AddCmd(M.Steps[1], icNext, Mode = moEvidenceReady,
    'потрібні свіжий звіт wsm_hwcheck і валідований exact-match evidence профілю');
  AddCmd(M.Steps[1], icPreview, True, '');
  AddCmd(M.Steps[1], icCancel, True, '');

  if Mode = moEvidenceReady then
  begin
    AddStep(M, 'Цільовий диск — read-only огляд', evNotAssessed);
    AddCmd(M.Steps[2], icBack, True, '');
    AddCmd(M.Steps[2], icNext, True, '');
    AddCmd(M.Steps[2], icPreview, True, '');

    AddStep(M, 'План розбиття — read-only огляд', evNotAssessed);
    AddCmd(M.Steps[3], icBack, True, '');
    AddCmd(M.Steps[3], icNext, True, '');
    AddCmd(M.Steps[3], icPreview, True, '');

    AddStep(M, 'Digest згоди — лише перегляд', evNotAssessed);
    AddCmd(M.Steps[4], icBack, True, '');
    AddCmd(M.Steps[4], icNext, True, '');
    AddCmd(M.Steps[4], icPreview, True, '');
  end;

  AddStep(M, 'Підсумок — APPLY недоступний', evNotAssessed);
  AddCmd(M.Steps[M.Count - 1], icBack, True, '');
  AddCmd(M.Steps[M.Count - 1], icPreview, True, '');
  AddCmd(M.Steps[M.Count - 1], icJournal, True, '');

  Result := M;
end;

function FindCommand(const Model: TStepModel; StepIndex: LongInt;
  const CmdId: string): LongInt;
var
  I: LongInt;
begin
  Result := -1;
  if (StepIndex < 0) or (StepIndex >= Model.Count) then
    Exit;
  for I := 0 to Model.Steps[StepIndex].CommandCount - 1 do
    if Model.Steps[StepIndex].Command[I].Id = CmdId then
      Exit(I);
end;

function CanRun(const Model: TStepModel; StepIndex: LongInt;
  const CmdId: string): Boolean;
var
  Index: LongInt;
begin
  Index := FindCommand(Model, StepIndex, CmdId);
  Result := (Index >= 0) and Model.Steps[StepIndex].Command[Index].Enabled;
end;

end.
