{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Модель кроків інсталятора WSM (ADR 0012, docs/INSTALLER-UI.md).

  Це НЕ програма й не інтерфейс: жодного вікна, меню, циклу подій чи
  малювання. Тут лише дані — які є кроки, які команди діють на кожному
  кроці, які з них вимкнені й чому, і в якому режимі працює інсталятор.

  Навіщо окремо: малювання належить системі (vy_wm, vy_text), команди —
  реєстру vy_cmd. Модель можна перевірити статично, без екрана.

  Правило безпеки: цей модуль не вирішує, що безпечно. Рішення лишається
  за wsm_install (Python). Тут — лише те, що показується й коли доступне.
}
unit wsm_install_steps;

{$mode objfpc}{$H+}

interface

uses
  vy_cmd;

const
  StepMax = 8;
  CmdPerStepMax = 6;

  { Команди інсталятора. Не стандартні: реєстр vy_cmd дозволяє програмам
    додавати власні команди з Action = -1. }
  icBack     = 'installer.back';
  icNext     = 'installer.next';
  icCancel   = 'installer.cancel';
  icPreview  = 'installer.preview';
  icJournal  = 'installer.journal';

type
  { Категорія доказовості факту про обладнання (docs/INSTALLER-UI.md §2). }
  TEvidence = (evProven, evKnownLimit, evNotAssessed);

  { Режим роботи (docs/INSTALLER-UI.md §4). }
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

{ Режим за наявністю профілю та його доказів.
  Профіль без доказів дає попередній перегляд — не відмову. }
function ModeFor(ProfileFound, ProfileHasEvidence: Boolean): TMode;

{ Побудувати модель. Кроки 5 (виконання) і 6 (перевірка) доступні лише
  в повному режимі: без доказів руйнівні дії не пропонуються взагалі. }
function BuildModel(Mode: TMode): TStepModel;

{ Індекс команди на кроці або -1. }
function FindCommand(const Model: TStepModel; StepIndex: LongInt;
  const CmdId: string): LongInt;

{ Чи можна виконати команду на кроці. }
function CanRun(const Model: TStepModel; StepIndex: LongInt;
  const CmdId: string): Boolean;

{ Зареєструвати команди інсталятора в реєстрі системи (vy_cmd).
  Повертає порожній рядок, якщо все зареєстровано, інакше текст відмови.
  Реєстр сам відхиляє зайняту клавішу й повторну реєстрацію — ми ці
  правила не дублюємо. }
function RegisterInstallerCommands(var R: TCmdRegistry): string;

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

  AddStep(M, 'Огляд обладнання', evProven);
  AddCmd(M.Steps[0], icNext, True, '');
  AddCmd(M.Steps[0], icJournal, True, '');
  AddCmd(M.Steps[0], icCancel, True, '');

  AddStep(M, 'Вибір профілю', evProven);
  AddCmd(M.Steps[1], icNext, True, '');
  AddCmd(M.Steps[1], icBack, True, '');
  AddCmd(M.Steps[1], icCancel, True, '');

  AddStep(M, 'Цільовий диск', evNotAssessed);
  AddCmd(M.Steps[2], icNext, True, '');
  AddCmd(M.Steps[2], icBack, True, '');
  AddCmd(M.Steps[2], icPreview, True, '');

  AddStep(M, 'Розбиття', evNotAssessed);
  AddCmd(M.Steps[3], icNext, True, '');
  AddCmd(M.Steps[3], icBack, True, '');
  AddCmd(M.Steps[3], icPreview, True, '');

  AddStep(M, 'Підтвердження', evNotAssessed);
  AddCmd(M.Steps[4], icNext, not Destroyed, 'немає профілю з доказами');
  AddCmd(M.Steps[4], icBack, True, '');
  AddCmd(M.Steps[4], icCancel, True, '');

  AddStep(M, 'Виконання', evNotAssessed);
  AddCmd(M.Steps[5], icJournal, True, '');
  AddCmd(M.Steps[5], icCancel, True, '');

  AddStep(M, 'Перевірка', evNotAssessed);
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

function RegisterInstallerCommands(var R: TCmdRegistry): string;
var
  E: string;
begin
  E := RegisterCommand(R, icBack, 'alt+b');
  if E <> '' then Exit('back: ' + E);
  E := RegisterCommand(R, icNext, 'alt+n');
  if E <> '' then Exit('next: ' + E);
  E := RegisterCommand(R, icCancel, 'alt+c');
  if E <> '' then Exit('cancel: ' + E);
  E := RegisterCommand(R, icPreview, 'alt+p');
  if E <> '' then Exit('preview: ' + E);
  E := RegisterCommand(R, icJournal, 'alt+j');
  if E <> '' then Exit('journal: ' + E);
  Result := '';
end;

end.
