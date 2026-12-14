{ SPDX-License-Identifier: LicenseRef-Volnist }
{ Чиста модель інсталяторного модуля Вишні.

  Цей unit не малює, не відкриває вікон, не читає пристрої й не створює
  цикл подій. Він повертає стан кроку та набір семантичних команд для
  майбутнього in-process системного API.

  Стани звіту й профілю надходять від валідаторів wsm_install. Цей unit
  не читає JSON і не дублює schema/provenance перевірки.

  APPLY навмисно відсутній: executor.py зараз preview-only. Навіть валідний
  профіль не є дозволом на запис. }

unit inst_steps;

{$mode objfpc}{$H+}

interface

uses
  SysUtils;

type
  TInstallerStep = (
    stWelcome,
    stHardware,
    stProfile,
    stTarget,
    stPartition,
    stConsent,
    stPreview,
    stVerify,
    stDone
  );

  THardwareReportState = (
    hrsMissing,
    hrsInvalid,
    hrsInventoryOnly,
    hrsSchemaValidated
  );

  TProfileEvidenceState = (
    pesNotSelected,
    pesSelectedNoEvidence,
    pesEvidenceInvalid,
    pesEvidenceValidated
  );

  TProfileMatchState = (
    pmsNotChecked,
    pmsNoMatch,
    pmsExact,
    pmsAmbiguous
  );

  TInstallerCommand = (
    cmdBack,
    cmdNext,
    cmdCancel,
    cmdPreview,
    cmdJournal
  );

  TInstallerCommands = set of TInstallerCommand;

  TInstallerState = record
    Step: TInstallerStep;
    ReportState: THardwareReportState;
    ProfileState: TProfileEvidenceState;
    ProfileMatch: TProfileMatchState;
    ProfileMatchReason: string;
    ReportId: string;
    ProfileSlug: string;
    ProfileVendor: string;
    ProfileModel: string;
    VerifiedFunctions: string;
    KnownLimitations: string;
    NotAssessed: string;
    PlanDigest: string;
    TargetSelected: Boolean;
    PlanAvailable: Boolean;
    Cancelled: Boolean;
  end;

const
  InstallerStepOrder: array[0..8] of TInstallerStep = (
    stWelcome, stHardware, stProfile, stTarget, stPartition,
    stConsent, stPreview, stVerify, stDone
  );

function StepTitle(AStep: TInstallerStep): string;
function StepCode(AStep: TInstallerStep): string;
function CommandTitle(ACommand: TInstallerCommand): string;
function CommandId(ACommand: TInstallerCommand): string;
function ReportStateTitle(AState: THardwareReportState): string;
function ProfileStateTitle(AState: TProfileEvidenceState): string;
function ProfileMatchTitle(AState: TProfileMatchState): string;
function StepIndex(AStep: TInstallerStep): Integer;

function HasUsableReport(const AState: TInstallerState): Boolean;
function HasProfileForCurrentReport(const AState: TInstallerState): Boolean;
function IsPreviewOnly(const AState: TInstallerState): Boolean;
function PreviewReason(const AState: TInstallerState): string;

function CanAdvance(const AState: TInstallerState): Boolean;
function AvailableCommands(const AState: TInstallerState): TInstallerCommands;
function CommandAvailable(const AState: TInstallerState;
  ACommand: TInstallerCommand): Boolean;
function UnavailableReason(const AState: TInstallerState;
  ACommand: TInstallerCommand): string;

function Advance(var AState: TInstallerState): Boolean;
function GoBack(var AState: TInstallerState): Boolean;
function RequestCancel(var AState: TInstallerState): Boolean;
function RenderSnapshot(const AState: TInstallerState): string;

implementation

procedure AddLine(var AText: string; const ALine: string);
begin
  if AText <> '' then
    AText := AText + LineEnding;
  AText := AText + ALine;
end;

function StepTitle(AStep: TInstallerStep): string;
begin
  case AStep of
    stWelcome:   Result := 'Вітання';
    stHardware:  Result := 'Обладнання';
    stProfile:   Result := 'Апаратний профіль';
    stTarget:    Result := 'Цільовий диск';
    stPartition: Result := 'План розбиття';
    stConsent:   Result := 'Огляд digest згоди';
    stPreview:   Result := 'Попередній перегляд';
    stVerify:    Result := 'Стан перевірок';
    stDone:      Result := 'Завершено';
  else
    Result := 'Невідомий крок';
  end;
end;

function StepCode(AStep: TInstallerStep): string;
begin
  case AStep of
    stWelcome:   Result := 'welcome';
    stHardware:  Result := 'hardware';
    stProfile:   Result := 'profile';
    stTarget:    Result := 'target';
    stPartition: Result := 'partition';
    stConsent:   Result := 'consent-review';
    stPreview:   Result := 'preview';
    stVerify:    Result := 'verify-status';
    stDone:      Result := 'done';
  else
    Result := 'unknown';
  end;
end;

function CommandTitle(ACommand: TInstallerCommand): string;
begin
  case ACommand of
    cmdBack:    Result := 'Назад';
    cmdNext:    Result := 'Далі';
    cmdCancel:  Result := 'Скасувати';
    cmdPreview: Result := 'Попередній перегляд';
    cmdJournal: Result := 'Журнал';
  else
    Result := 'Невідома команда';
  end;
end;

function CommandId(ACommand: TInstallerCommand): string;
begin
  case ACommand of
    cmdBack:    Result := 'installer.back';
    cmdNext:    Result := 'installer.next';
    cmdCancel:  Result := 'installer.cancel';
    cmdPreview: Result := 'installer.preview';
    cmdJournal: Result := 'installer.journal';
  else
    Result := 'installer.unknown';
  end;
end;

function ReportStateTitle(AState: THardwareReportState): string;
begin
  case AState of
    hrsMissing:         Result := 'відсутній';
    hrsInvalid:         Result := 'невалідний';
    hrsInventoryOnly:   Result := 'inventory-only';
    hrsSchemaValidated: Result := 'schema-validated';
  else
    Result := 'невідомий';
  end;
end;

function ProfileStateTitle(AState: TProfileEvidenceState): string;
begin
  case AState of
    pesNotSelected:        Result := 'не вибрано';
    pesSelectedNoEvidence: Result := 'вибрано, доказів немає';
    pesEvidenceInvalid:    Result := 'bundle доказів невалідний';
    pesEvidenceValidated:  Result := 'bundle доказів валідований';
  else
    Result := 'невідомий';
  end;
end;

function ProfileMatchTitle(AState: TProfileMatchState): string;
begin
  case AState of
    pmsNotChecked: Result := 'не зіставлено';
    pmsNoMatch:    Result := 'збігу немає';
    pmsExact:      Result := 'єдиний профіль збігається';
    pmsAmbiguous:  Result := 'неоднозначний збіг';
  else
    Result := 'невідомий';
  end;
end;

function StepIndex(AStep: TInstallerStep): Integer;
var
  I: Integer;
begin
  for I := Low(InstallerStepOrder) to High(InstallerStepOrder) do
    if InstallerStepOrder[I] = AStep then
      Exit(I);
  Result := -1;
end;

function HasUsableReport(const AState: TInstallerState): Boolean;
begin
  Result := AState.ReportState in [hrsInventoryOnly, hrsSchemaValidated];
end;

function HasProfileForCurrentReport(const AState: TInstallerState): Boolean;
begin
  Result := (AState.ProfileState = pesEvidenceValidated)
    and (AState.ProfileMatch = pmsExact);
end;

function IsPreviewOnly(const AState: TInstallerState): Boolean;
begin
  { Важливо: ця умова не залежить від профілю.
    wsm_install/executor.py наразі відхиляє dry_run=False. }
  Result := True;
end;

function PreviewReason(const AState: TInstallerState): string;
begin
  if AState.ReportState = hrsMissing then
    Exit('Звіт wsm_hwcheck відсутній; апаратну придатність не оцінено.');
  if AState.ReportState = hrsInvalid then
    Exit('Звіт wsm_hwcheck не пройшов валідацію; використання заблоковано.');
  if AState.ProfileState = pesNotSelected then
    Exit('Апаратний профіль не вибрано; доступний лише діагностичний перегляд.');
  if AState.ProfileState = pesSelectedNoEvidence then
    Exit('Профіль не має перевіреного evidence bundle; доступний лише перегляд.');
  if AState.ProfileState = pesEvidenceInvalid then
    Exit('Evidence bundle профілю невалідний; доступний лише перегляд.');
  if AState.ProfileState = pesEvidenceValidated then
  begin
    if AState.ProfileMatch = pmsAmbiguous then
      Exit('Кілька профілів збігаються з report; автоматичний вибір заборонений.');
    if AState.ProfileMatch <> pmsExact then
      Exit('Немає єдиного строгого збігу профілю з поточним report; лише перегляд.');
  end;
  if not AState.PlanAvailable then
    Exit('План ще не сформовано; можна переглянути лише апаратний контекст.');
  Result := 'Backend wsm_install зараз preview-only; APPLY у цьому модулі відсутній.';
end;

function CanAdvance(const AState: TInstallerState): Boolean;
begin
  if AState.Cancelled then
    Exit(False);

  case AState.Step of
    stWelcome:
      Result := True;
    stHardware:
      Result := HasUsableReport(AState);
    stProfile:
      { Профіль оцінюється лише після придатного hardware report. }
      Result := HasUsableReport(AState);
    stTarget:
      Result := HasUsableReport(AState)
        and HasProfileForCurrentReport(AState) and AState.TargetSelected;
    stPartition:
      Result := HasUsableReport(AState) and HasProfileForCurrentReport(AState)
        and AState.TargetSelected and AState.PlanAvailable;
    stConsent:
      { Це огляд digest, не видача grant і не дозвіл на APPLY. }
      Result := HasUsableReport(AState)
        and HasProfileForCurrentReport(AState) and AState.TargetSelected
        and AState.PlanAvailable;
    stPreview, stVerify:
      Result := True;
    stDone:
      Result := False;
  else
    Result := False;
  end;
end;

function AvailableCommands(const AState: TInstallerState): TInstallerCommands;
begin
  Result := [];
  Include(Result, cmdJournal);

  if AState.Cancelled then
    Exit;

  if AState.Step <> stWelcome then
    Include(Result, cmdBack);

  if AState.Step <> stDone then
    Include(Result, cmdCancel);

  if CanAdvance(AState) then
    Include(Result, cmdNext);

  if HasUsableReport(AState) then
    Include(Result, cmdPreview);
end;

function CommandAvailable(const AState: TInstallerState;
  ACommand: TInstallerCommand): Boolean;
begin
  Result := ACommand in AvailableCommands(AState);
end;

function UnavailableReason(const AState: TInstallerState;
  ACommand: TInstallerCommand): string;
begin
  Result := '';
  if CommandAvailable(AState, ACommand) then
    Exit;

  case ACommand of
    cmdBack:
      if AState.Step = stWelcome then
        Result := 'Це перший крок.'
      else if AState.Cancelled then
        Result := 'Сеанс уже скасовано.';
    cmdNext:
      case AState.Step of
        stHardware, stProfile:
          Result := 'Потрібен придатний звіт wsm_hwcheck; невідоме не вгадується.';
        stTarget:
          Result := 'Потрібні придатний звіт, валідований evidence bundle, єдиний strict match і явно вибрана ціль.';
        stPartition:
          Result := 'Потрібні придатний звіт, єдиний strict match, вибрана ціль і план розбиття.';
        stConsent:
          Result := 'Потрібні придатний звіт, єдиний strict match, вибрана ціль і plan digest для огляду.';
        stDone:
          Result := 'Це останній крок.';
      else
        if AState.Cancelled then
          Result := 'Сеанс уже скасовано.';
      end;
    cmdCancel:
      if AState.Step = stDone then
        Result := 'Сеанс уже завершено.'
      else if AState.Cancelled then
        Result := 'Сеанс уже скасовано.';
    cmdPreview:
      if not HasUsableReport(AState) then
        Result := 'Немає придатного звіту для перегляду.';
    cmdJournal:
      Result := 'Журнал має бути доступний завжди.';
  end;
end;

function NextStep(const AState: TInstallerState): TInstallerStep;
begin
  case AState.Step of
    stWelcome:  Result := stHardware;
    stHardware: Result := stProfile;
    stProfile:
      if HasProfileForCurrentReport(AState) then
        Result := stTarget
      else
        Result := stPreview;
    stTarget:    Result := stPartition;
    stPartition: Result := stConsent;
    stConsent:   Result := stPreview;
    stPreview:   Result := stVerify;
    stVerify:    Result := stDone;
    stDone:      Result := stDone;
  else
    Result := stDone;
  end;
end;

function Advance(var AState: TInstallerState): Boolean;
begin
  Result := CanAdvance(AState);
  if Result then
    AState.Step := NextStep(AState);
end;

function GoBack(var AState: TInstallerState): Boolean;
var
  I: Integer;
begin
  Result := False;
  if AState.Cancelled then
    Exit;
  if AState.Step = stWelcome then
    Exit;

  if AState.Step = stPreview then
  begin
    if HasProfileForCurrentReport(AState) and AState.PlanAvailable then
      AState.Step := stConsent
    else
      AState.Step := stProfile;
    Exit(True);
  end;

  I := StepIndex(AState.Step);
  if I > 0 then
  begin
    AState.Step := InstallerStepOrder[I - 1];
    Result := True;
  end;
end;

function RequestCancel(var AState: TInstallerState): Boolean;
begin
  Result := AState.Step <> stDone;
  if Result then
    AState.Cancelled := True;
end;

function RenderSnapshot(const AState: TInstallerState): string;
var
  Commands: TInstallerCommand;
  CommandText: string;
begin
  Result := '';
  AddLine(Result, 'WSM INSTALLER / PREVIEW MODEL');
  AddLine(Result, 'Крок: ' + StepCode(AState.Step) + ' — ' + StepTitle(AState.Step));
  AddLine(Result, 'Звіт wsm_hwcheck: ' + ReportStateTitle(AState.ReportState));
  AddLine(Result, 'Report ID: ' + AState.ReportId);
  AddLine(Result, 'Профіль: ' + ProfileStateTitle(AState.ProfileState));
  AddLine(Result, 'Збіг із report: ' + ProfileMatchTitle(AState.ProfileMatch));
  AddLine(Result, 'Причина зіставлення: ' + AState.ProfileMatchReason);
  AddLine(Result, 'Модель: ' + AState.ProfileVendor + ' ' + AState.ProfileModel);
  AddLine(Result, 'Profile slug: ' + AState.ProfileSlug);
  AddLine(Result, 'Підтверджені функції: ' + AState.VerifiedFunctions);
  AddLine(Result, 'Відомі обмеження: ' + AState.KnownLimitations);
  AddLine(Result, 'Не оцінювалося: ' + AState.NotAssessed);
  AddLine(Result, 'Ціль вибрана: ' + BoolToStr(AState.TargetSelected, True));
  AddLine(Result, 'План доступний: ' + BoolToStr(AState.PlanAvailable, True));
  AddLine(Result, 'Digest плану: ' + AState.PlanDigest);
  AddLine(Result, 'Режим: ПОПЕРЕДНІЙ ПЕРЕГЛЯД');
  AddLine(Result, 'Причина: ' + PreviewReason(AState));

  CommandText := '';
  for Commands := Low(TInstallerCommand) to High(TInstallerCommand) do
    if CommandAvailable(AState, Commands) then
    begin
      if CommandText <> '' then
        CommandText := CommandText + ', ';
      CommandText := CommandText + CommandTitle(Commands);
    end;
  AddLine(Result, 'Команди глобального меню: ' + CommandText);
  AddLine(Result, 'APPLY: недоступний');
end;

end.
