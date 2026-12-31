{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Правила кроків інсталятора Вишні: чи можна йти далі, чому ні, чому
  команда недоступна, скільки сторінок у списку дисків і чи збігаються
  докази з обладнанням. Тут лише дані (THwSnapshot, TInstallerEvidence),
  без TDialog і малювання.
  Виділено з vy_install_dlg.pas за правилом 4 #3390 (один модуль - одна
  відповідальність): побудова діалогу лишилась у vy_install_dlg.pas.
  Тіла перенесено дослівно, поведінка та сама.
}
unit vy_install_rules;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_install, vy_install_hw;

const
  InstPageRows = 14;

function InstallerReportEvidenceMatches(const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): Boolean;
function InstallerProfileEvidenceMatches(const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): Boolean;
function InstallerSelectedDiskBlockReason(const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): string;
function InstallerSelectedDiskEvidenceReady(const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): Boolean;
function InstallerStepAllowsNext(Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence): Boolean;
function InstallerNextBlockReason(Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence): string;
function InstallerCommandDisabledReason(Command: TInstallerCommand;
  Step: TInstallerStep; const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): string;
function InstallerDiskPageCount(const Hw: THwSnapshot): LongInt;

implementation

uses
  vy_os;

function InstallerReportEvidenceMatches(const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): Boolean;
begin
  { Це звірення provenance, не повторна валідація report.
    Backend result має стосуватися того самого report і schema, що й snapshot. }
  InstallerReportEvidenceMatches :=
    (OsTrim(Hw.ReportId) <> '') and
    (OsTrim(Ev.ReportId) <> '') and
    (Ev.ReportPresent = (Hw.Report <> hrsMissing)) and
    (Ev.ReportFresh = (Hw.Report = hrsFresh)) and
    (Ev.ReportId = Hw.ReportId) and
    (Ev.ReportSchemaVersion = Hw.SchemaVersion);
end;

function InstallerProfileEvidenceMatches(const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): Boolean;
begin
  { Уникнути застосування валідованого evidence іншого профілю. }
  InstallerProfileEvidenceMatches :=
    (Ev.ProfileSelected = (OsTrim(Hw.ProfileSlug) <> '')) and
    (Ev.ProfileSlug = Hw.ProfileSlug) and
    (Ev.ProfileMatchesReport = Hw.ProfileMatchesReport);
end;

function InstallerSelectedDiskBlockReason(const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): string;
var
  Index: LongInt;
begin
  if not InstallerReportEvidenceMatches(Hw, Ev) then
    Exit('Передані докази належать іншому звіту або версії схеми.');
  if not InstallerProfileEvidenceMatches(Hw, Ev) then
    Exit('Передані докази належать іншому апаратному профілю.');
  Index := Hw.SelectedDiskIndex;
  if Index < 0 then
    Exit('Цільовий диск не обрано.');
  if Index > High(Hw.Disks) then
    Exit('Індекс цільового диска поза межами знімка обладнання.');
  if not Hw.Disks[Index].IdentityEvaluated then
    Exit('Ідентичність вибраного диска не оцінено.');
  if Hw.Disks[Index].Removable then
    Exit('Знімний носій не може бути цільовим диском.');
  if not Hw.Disks[Index].IdentityMatched then
    Exit('Ідентичність вибраного диска не збігається з профілем.');
  if not Ev.TargetIdentityCaptured then
    Exit('Система ще не підтвердила ідентичність вибраного диска.');
  if Ev.SelectedDiskIndex <> Hw.SelectedDiskIndex then
    Exit('Доказ ідентичності належить іншому диску.');
  InstallerSelectedDiskBlockReason := '';
end;

function InstallerSelectedDiskEvidenceReady(const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): Boolean;
begin
  InstallerSelectedDiskEvidenceReady := InstallerReportEvidenceMatches(Hw, Ev)
    and InstallerProfileEvidenceMatches(Hw, Ev)
    and InstallerEvidenceAllowsDownstream(Ev)
    and Hw.ProfileHasEvidence and Hw.ProfileMatchesReport
    and HwSelectedDiskAvailable(Hw)
    and Ev.TargetIdentityCaptured
    and (Ev.SelectedDiskIndex = Hw.SelectedDiskIndex);
end;

function InstallerStepAllowsNext(Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence): Boolean;
var
  TargetReady: Boolean;
begin
  TargetReady := InstallerSelectedDiskEvidenceReady(Hw, Ev);
  case Step of
    isHardware:
      InstallerStepAllowsNext := InstallerReportEvidenceMatches(Hw, Ev)
        and HwAllowsProfile(Hw) and Ev.ReportPresent and Ev.ReportFresh;
    isProfile:
      InstallerStepAllowsNext := InstallerReportEvidenceMatches(Hw, Ev)
        and InstallerProfileEvidenceMatches(Hw, Ev)
        and InstallerEvidenceAllowsDownstream(Ev)
        and Hw.ProfileHasEvidence and Hw.ProfileMatchesReport;
    isTarget:
      InstallerStepAllowsNext := InstallerReportEvidenceMatches(Hw, Ev)
        and InstallerProfileEvidenceMatches(Hw, Ev)
        and InstallerEvidenceAllowsDownstream(Ev) and TargetReady;
    isPartition:
      InstallerStepAllowsNext := InstallerReportEvidenceMatches(Hw, Ev)
        and InstallerProfileEvidenceMatches(Hw, Ev)
        and InstallerEvidenceAllowsDownstream(Ev)
        and TargetReady and Ev.PlanPreviewAvailable
        and (OsTrim(Ev.PlanDigest) <> '');
    isConsent:
      InstallerStepAllowsNext := InstallerReportEvidenceMatches(Hw, Ev)
        and InstallerProfileEvidenceMatches(Hw, Ev)
        and InstallerEvidenceAllowsDownstream(Ev)
        and TargetReady and Ev.PlanPreviewAvailable
        and (OsTrim(Ev.PlanDigest) <> '')
        and (OsTrim(Ev.ConsentStepPurpose) <> '')
        and (OsTrim(Ev.ConsentStepDigest) <> '');
    isSummary:
      InstallerStepAllowsNext := False;
  else
    InstallerStepAllowsNext := False;
  end;
end;

function InstallerNextBlockReason(Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence): string;
begin
  InstallerNextBlockReason := '';
  if InstallerStepAllowsNext(Step, Hw, Ev) then
    Exit;

  case Step of
    isHardware:
      begin
        if Hw.Report = hrsMissing then
          InstallerNextBlockReason := 'Звіт wsm-hwcheck відсутній.'
        else if Hw.Report <> hrsFresh then
          InstallerNextBlockReason := 'Звіт wsm-hwcheck застарів або не пройшов перевірку.'
        else if OsTrim(Hw.ReportId) = '' then
          InstallerNextBlockReason := 'Звіт wsm-hwcheck не має ідентифікатора.'
        else if OsTrim(Ev.ReportId) = '' then
          InstallerNextBlockReason := 'Система перевірки не передала ідентифікатор звіту.'
        else if Ev.ReportId <> Hw.ReportId then
          InstallerNextBlockReason := 'Передані докази належать іншому звіту.'
        else if Ev.ReportSchemaVersion <> Hw.SchemaVersion then
          InstallerNextBlockReason := 'Передані докази належать іншій версії схеми звіту.'
        else if not InstallerReportEvidenceMatches(Hw, Ev) then
          InstallerNextBlockReason := 'Передані докази не підтверджують поточний звіт.'
        else
        begin
          InstallerNextBlockReason := HwBlockReason(Hw);
          if InstallerNextBlockReason = '' then
            InstallerNextBlockReason := 'Звіт про обладнання не підтверджено.';
        end;
      end;
    isProfile:
      begin
        if not InstallerReportEvidenceMatches(Hw, Ev) then
          InstallerNextBlockReason := 'Передані докази належать іншому звіту або версії схеми.'
        else if not InstallerProfileEvidenceMatches(Hw, Ev) then
          InstallerNextBlockReason := 'Передані докази належать іншому апаратному профілю.'
        else if not Ev.ProfileSelected then
          InstallerNextBlockReason := 'Профіль не обрано - обладнання не оцінено для цього профілю.'
        else if Ev.ProfileState <> ipsValidated then
          InstallerNextBlockReason := InstallerProfileStateText(Ev.ProfileState)
        else if not Ev.ProfileMatchesReport then
          InstallerNextBlockReason := 'Профіль не збігається з поточним звітом.'
        else
          InstallerNextBlockReason := 'Немає підтверджених доказів профілю.';
      end;
    isTarget:
      begin
        if not InstallerEvidenceAllowsDownstream(Ev) then
          InstallerNextBlockReason := 'Профіль не пройшов перевірку доказів і зіставлення.'
        else
          InstallerNextBlockReason := InstallerSelectedDiskBlockReason(Hw, Ev);
      end;
    isPartition:
      begin
        if not InstallerSelectedDiskEvidenceReady(Hw, Ev) then
          InstallerNextBlockReason := InstallerSelectedDiskBlockReason(Hw, Ev)
        else
          InstallerNextBlockReason := 'Перевірений план розмітки ще не передано.';
      end;
    isConsent:
      begin
        if not InstallerSelectedDiskEvidenceReady(Hw, Ev) then
          InstallerNextBlockReason := InstallerSelectedDiskBlockReason(Hw, Ev)
        else if OsTrim(Ev.PlanDigest) = '' then
          InstallerNextBlockReason := 'Немає відбитка плану.'
        else if OsTrim(Ev.ConsentStepPurpose) = '' then
          InstallerNextBlockReason := 'Немає призначення кроку згоди.'
        else if OsTrim(Ev.ConsentStepDigest) = '' then
          InstallerNextBlockReason := 'Немає відбитка конкретного кроку згоди.'
        else
          InstallerNextBlockReason := 'Передумови огляду згоди не підтверджено.';
      end;
    isSummary:
      InstallerNextBlockReason := 'Це останній крок.';
  end;
end;

function InstallerCommandDisabledReason(Command: TInstallerCommand;
  Step: TInstallerStep; const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): string;
begin
  case Command of
    icBack:
      if Step = isHardware then
        InstallerCommandDisabledReason := 'Це перший крок.'
      else
        InstallerCommandDisabledReason := '';
    icNext:
      InstallerCommandDisabledReason := InstallerNextBlockReason(Step, Hw, Ev);
    icCancel:
      if Step = isSummary then
        InstallerCommandDisabledReason := 'Сеанс перегляду завершено.'
      else
        InstallerCommandDisabledReason := '';
    icPreview:
      if not Ev.ReportPresent then
        InstallerCommandDisabledReason := 'Звіт wsm-hwcheck для перегляду відсутній.'
      else
        InstallerCommandDisabledReason := '';
    icJournal:
      if not Ev.JournalAvailable then
        InstallerCommandDisabledReason := 'Система перевірки не надала журнал для читання.'
      else
        InstallerCommandDisabledReason := '';
  else
    InstallerCommandDisabledReason := 'Команда недоступна на цьому кроці.';
  end;
end;

function InstallerDiskPageCount(const Hw: THwSnapshot): LongInt;
begin
  if Length(Hw.Disks) = 0 then
    Exit(0);
  InstallerDiskPageCount := (Length(Hw.Disks) + InstPageRows - 1) div InstPageRows;
end;

end.
