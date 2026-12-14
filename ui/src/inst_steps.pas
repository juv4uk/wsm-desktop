{ SPDX-License-Identifier: LicenseRef-Volnist }
{ Модель кроків інсталятора WSM.

  Це ЧИСТА ЛОГІКА: жодного малювання, жодного циклу подій, жодного
  системного виклику. Модуль відповідає лише на одне питання —
  які команди доступні на цьому кроці й чому.

  Правила безпеки живуть у wsm_install/. Цей модуль їх не дублює
  і не послаблює: він лише не дає інтерфейсу обіцяти те, чого
  система не виконає.

  ADR 0011. }

unit inst_steps;

{$mode objfpc}{$H+}

interface

type
  { Рівень доказу. Порядок важливий: вищий рівень не доводиться нижчим. }
  TEvidenceLevel = (
    elNone,        { не оцінювалося }
    elSource,      { джерело прочитано }
    elEvaluation,  { Guix-модуль обчислюється }
    elBuild,       { пакет зібрано }
    elRuntime,     { програма працює }
    elQemu,        { гостьова система завантажується }
    elPhysical     { перевірено на обладнанні }
  );

  { Ідентичність кроку. Латинські ідентифікатори. }
  TStepId = (
    stWelcome, stHardware, stProfile, stTarget,
    stPartition, stConsent, stApply, stVerify, stDone
  );

  { Команда глобального меню. Це НЕ кнопки — це пункти меню Вишні. }
  TCommandId = (
    cmdBack, cmdNext, cmdCancel, cmdPreview, cmdJournal
  );

  TCommandSet = set of TCommandId;

  { Стан, у якому перебуває інсталятор на кроці. }
  TInstallerState = record
    Step: TStepId;
    HasProfile: Boolean;          { обрано апаратний профіль }
    ProfileHasEvidence: Boolean;  { профіль має evidence.json із доказами }
    EvidenceLevel: TEvidenceLevel;
    ApplyInProgress: Boolean;     { триває руйнівна фаза }
    PlanAvailable: Boolean;       { для кроку є план дій }
  end;

const
  { Порядок кроків. Один масив — одне джерело істини про послідовність. }
  StepOrder: array[0..8] of TStepId = (
    stWelcome, stHardware, stProfile, stTarget,
    stPartition, stConsent, stApply, stVerify, stDone
  );

function StepTitle(aStep: TStepId): string;
function CommandTitle(aCmd: TCommandId): string;
function StepIndex(aStep: TStepId): Integer;
function IsFirstStep(aStep: TStepId): Boolean;
function IsLastStep(aStep: TStepId): Boolean;

{ Головна функція модуля: що доступно зараз і чому. }
function AvailableCommands(const aState: TInstallerState): TCommandSet;

{ Чи можна взагалі щось змінювати на диску в цьому стані.
  Один предикат — щоб його не розсипати по коду. }
function MayApply(const aState: TInstallerState): Boolean;

{ Причина недоступності — для показу користувачеві, не для логу. }
function UnavailableReason(const aState: TInstallerState;
  aCmd: TCommandId): string;

implementation

function StepTitle(aStep: TStepId): string;
begin
  case aStep of
    stWelcome:   Result := 'Вітання';
    stHardware:  Result := 'Обладнання';
    stProfile:   Result := 'Профіль';
    stTarget:    Result := 'Ціль';
    stPartition: Result := 'Розбиття';
    stConsent:   Result := 'Згода';
    stApply:     Result := 'Застосування';
    stVerify:    Result := 'Перевірка';
    stDone:      Result := 'Готово';
  else
    Result := '?';
  end;
end;

function CommandTitle(aCmd: TCommandId): string;
begin
  case aCmd of
    cmdBack:    Result := 'Назад';
    cmdNext:    Result := 'Далі';
    cmdCancel:  Result := 'Скасувати';
    cmdPreview: Result := 'Попередній перегляд';
    cmdJournal: Result := 'Журнал';
  else
    Result := '?';
  end;
end;

function StepIndex(aStep: TStepId): Integer;
var
  i: Integer;
begin
  for i := Low(StepOrder) to High(StepOrder) do
    if StepOrder[i] = aStep then
      Exit(i);
  Result := -1;
end;

function IsFirstStep(aStep: TStepId): Boolean;
begin
  Result := StepIndex(aStep) = Low(StepOrder);
end;

function IsLastStep(aStep: TStepId): Boolean;
begin
  Result := StepIndex(aStep) = High(StepOrder);
end;

function MayApply(const aState: TInstallerState): Boolean;
begin
  { Руйнівна фаза можлива лише коли:
    - обрано профіль,
    - профіль має докази,
    - ми дійшли до кроку згоди або далі. }
  Result := aState.HasProfile
        and aState.ProfileHasEvidence
        and (StepIndex(aState.Step) >= StepIndex(stConsent));
end;

function AvailableCommands(const aState: TInstallerState): TCommandSet;
begin
  Result := [];

  { Журнал доступний завжди: це читання, не дія. }
  Include(Result, cmdJournal);

  { Назад недоступний на першому кроці й під час застосування. }
  if (not IsFirstStep(aState.Step)) and (not aState.ApplyInProgress) then
    Include(Result, cmdBack);

  { Далі недоступне на останньому кроці, під час застосування,
    і на кроці застосування — там рухає процес, не користувач. }
  if (not IsLastStep(aState.Step))
     and (not aState.ApplyInProgress)
     and (aState.Step <> stApply) then
    Include(Result, cmdNext);

  { Скасувати недоступне під час руйнівної фази: зупинка посеред
    запису гірша за завершення. }
  if not aState.ApplyInProgress then
    Include(Result, cmdCancel);

  { Перегляд доступний, коли для кроку є план дій. }
  if aState.PlanAvailable then
    Include(Result, cmdPreview);
end;

function UnavailableReason(const aState: TInstallerState;
  aCmd: TCommandId): string;
begin
  Result := '';
  if aCmd in AvailableCommands(aState) then
    Exit;

  case aCmd of
    cmdBack:
      if IsFirstStep(aState.Step) then
        Result := 'Це перший крок.'
      else if aState.ApplyInProgress then
        Result := 'Під час застосування назад не можна.';
    cmdNext:
      if IsLastStep(aState.Step) then
        Result := 'Це останній крок.'
      else if aState.Step = stApply then
        Result := 'Крок рухає процес застосування, не користувач.'
      else if aState.ApplyInProgress then
        Result := 'Триває застосування.';
    cmdCancel:
      if aState.ApplyInProgress then
        Result := 'Зупинка посеред запису гірша за завершення.';
    cmdPreview:
      if not aState.PlanAvailable then
        Result := 'Для цього кроку ще немає плану дій.';
    cmdJournal:
      Result := 'Журнал має бути доступний завжди — це помилка стану.';
  end;
end;

end.
