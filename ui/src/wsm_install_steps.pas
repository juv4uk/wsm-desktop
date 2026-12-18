{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Модель крок╕в ╕нсталятора WSM (ADR 0012, docs/INSTALLER-UI.md).

  Це НЕ програма й не ╕нтерфейс: жодного в╕кна, меню, циклу под╕й чи
  малювання. Тут лише дан╕ - як╕ ╓ кроки, як╕ команди д╕ють на кожному
  кроц╕, як╕ з них вимкнен╕ й чому, ╕ в якому режим╕ працю╓ ╕нсталятор.

  Нав╕що окремо: малювання належить систем╕ (vy_wm, vy_text), команди -
  ре╓стру vy_cmd. Модель можна перев╕рити статично, без екрана.

  Правило безпеки: цей модуль не вир╕шу╓, що безпечно. Р╕шення лиша╓ться
  за wsm_install (Python). Тут - лише те, що показу╓ться й коли доступне.
}
unit wsm_install_steps;

{$mode objfpc}{$H+}

interface

const
  StepMax = 8;
  CmdPerStepMax = 6;

  { Команди ╕нсталятора. Не стандартн╕: ре╓стр vy_cmd дозволя╓ програмам
    додавати власн╕ команди з Action = -1. }
  icBack     = 'installer.back';
  icNext     = 'installer.next';
  icCancel   = 'installer.cancel';
  icPreview  = 'installer.preview';
  icJournal  = 'installer.journal';

type
  { Категор╕я доказовост╕ факту про обладнання (docs/INSTALLER-UI.md #2). }
  TEvidence = (evProven, evKnownLimit, evNotAssessed);

  { Режим роботи (docs/INSTALLER-UI.md #4). }
  TMode = (moPreview, moFull);

  TStepCommand = record
    Id: string;
    Enabled: Boolean;
    Reason: string;   { чому вимкнено; порожньо, якщо доступно }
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

{ Режим за наявн╕стю проф╕лю та його доказ╕в.
  Проф╕ль без доказ╕в да╓ попередн╕й перегляд - не в╕дмову. }
function ModeFor(ProfileFound, ProfileHasEvidence: Boolean): TMode;

{ Побудувати модель. Кроки 5 (виконання) ╕ 6 (перев╕рка) доступн╕ лише
  в повному режим╕: без доказ╕в руйн╕вн╕ д╕╖ не пропонуються взагал╕. }
function BuildModel(Mode: TMode): TStepModel;

{ ╤ндекс команди на кроц╕ або -1. }
function FindCommand(const Model: TStepModel; StepIndex: LongInt;
  const CmdId: string): LongInt;

{ Чи можна виконати команду на кроц╕. }
function CanRun(const Model: TStepModel; StepIndex: LongInt;
  const CmdId: string): Boolean;

implementation

function ModeFor(ProfileFound, ProfileHasEvidence: Boolean): TMode;
begin
  if ProfileFound and ProfileHasEvidence then
    Result := moFull
  else
    Result := moPreview;
end;

procedure AddCmd(var S: TStep; const Id: string; Enabled: Boolean;
  const Reason: string);
begin
  if S.CommandCount >= CmdPerStepMax then
    Exit;
  S.Command[S.CommandCount].Id := Id;
  S.Command[S.CommandCount].Enabled := Enabled;
  S.Command[S.CommandCount].Reason := Reason;
  Inc(S.CommandCount);
end;

procedure AddStep(var M: TStepModel; const Title: string; Ev: TEvidence);
begin
  if M.Count >= StepMax then
    Exit;
  M.Steps[M.Count].Number := M.Count;
  M.Steps[M.Count].Title := Title;
  M.Steps[M.Count].Evidence := Ev;
  M.Steps[M.Count].CommandCount := 0;
  Inc(M.Count);
end;

function BuildModel(Mode: TMode): TStepModel;
var
  M: TStepModel;
  Destroyed: Boolean;
begin
  M.Count := 0;
  Destroyed := Mode = moPreview;

  AddStep(M, #$EF#$C7#$CC#$D1#$C4' '#$CF#$C2#$CC#$C1#$C4#$CE#$C1#$CE#$CE#$D1'', evProven);
  AddCmd(M.Steps[0], icNext, True, '');
  AddCmd(M.Steps[0], icJournal, True, '');
  AddCmd(M.Steps[0], icCancel, True, '');

  AddStep(M, #$F7#$C9#$C2#$A6#$D2' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0'', evProven);
  AddCmd(M.Steps[1], icNext, True, '');
  AddCmd(M.Steps[1], icBack, True, '');
  AddCmd(M.Steps[1], icCancel, True, '');

  AddStep(M, #$E3#$A6#$CC#$D8#$CF#$D7#$C9#$CA' '#$C4#$C9#$D3#$CB'', evNotAssessed);
  AddCmd(M.Steps[2], icNext, True, '');
  AddCmd(M.Steps[2], icBack, True, '');
  AddCmd(M.Steps[2], icPreview, True, '');

  AddStep(M, #$F2#$CF#$DA#$C2#$C9#$D4#$D4#$D1'', evNotAssessed);
  AddCmd(M.Steps[3], icNext, True, '');
  AddCmd(M.Steps[3], icBack, True, '');
  AddCmd(M.Steps[3], icPreview, True, '');

  AddStep(M, #$F0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1'', evNotAssessed);
  AddCmd(M.Steps[4], icNext, not Destroyed, #$CE#$C5#$CD#$C1#$A4' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0' '#$DA' '#$C4#$CF#$CB#$C1#$DA#$C1#$CD#$C9'');
  AddCmd(M.Steps[4], icBack, True, '');
  AddCmd(M.Steps[4], icCancel, True, '');

  AddStep(M, #$F7#$C9#$CB#$CF#$CE#$C1#$CE#$CE#$D1'', evNotAssessed);
  AddCmd(M.Steps[5], icJournal, True, '');
  AddCmd(M.Steps[5], icCancel, True, '');

  AddStep(M, #$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C1'', evNotAssessed);
  AddCmd(M.Steps[6], icJournal, True, '');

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
  I: LongInt;
begin
  I := FindCommand(Model, StepIndex, CmdId);
  Result := (I >= 0) and Model.Steps[StepIndex].Command[I].Enabled;
end;

end.
