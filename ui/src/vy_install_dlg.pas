{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Побудова кроків інсталятора через наявний системний TDialog.

  Модуль заповнює TDialog засобами vy_ctrl. Самостійного вікна,
  малювання, циклу подій, читання файлів і запуску команд тут немає.
  Власник вікна - система "Вишня"; вона відкриває діалог через WmAddDialog.

  Довгі списки дисків обмежені сторінками по 14 рядків; сам список ніколи
  не перевищує системний ліміт 16 рядків по 47 байт.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
unit vy_install_dlg;

interface

uses
  vy_wm_types,
  SysUtils, vy_os, vy_ctrl, vy_install, vy_install_hw, vy_text, vy_wm;

const
  InstCmdBack       = CmdAppBase + 24;
  InstCmdNext       = CmdAppBase + 25;
  InstCmdCancel     = CmdAppBase + 26;
  InstCmdPreview    = CmdAppBase + 27;
  InstCmdJournal    = CmdAppBase + 28;
  InstCmdDiskPrev   = CmdAppBase + 32;
  InstCmdDiskNext   = CmdAppBase + 33;
  InstCmdImage      = CmdAppBase + 34; { записати образ системи у файл }
  InstCmdDraft      = CmdAppBase + 35; { чернетка профілю цієї машини }
  InstPageRows      = 14;

function InstallerBuildStep(var Dlg: TDialog; Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence;
  DiskPage: LongInt): LongInt; overload;
{ Типове значення DiskPage = 0 у fpc-режимі неможливе - окремий overload. }
function InstallerBuildStep(var Dlg: TDialog; Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence): LongInt; overload;

function InstallerStepAllowsNext(Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence): Boolean;
function InstallerNextBlockReason(Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence): string;
function InstallerCommandDisabledReason(Command: TInstallerCommand;
  Step: TInstallerStep; const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): string;
function InstallerDiskPageCount(const Hw: THwSnapshot): LongInt;
function InstallerDialogSelectedDiskIndex(const Dlg: TDialog;
  DiskPage: LongInt): LongInt;

function InstallerDialogSelfTest(var Failures: string): Boolean;

implementation

const
  TextMaxW = 360;      { видима ширина діалогу 380 без полів }

function ShortText(const S: string; MaxBytes: LongInt): string;
var
  N: LongInt;
begin
  N := Length(S);
  if N > MaxBytes then
    N := MaxBytes;
  while (N > 0) and (N < Length(S)) and
        ((Ord(S[N + 1]) and $C0) = $80) do
    Dec(N);
  ShortText := Copy(S, 1, N);
end;

{ Підпис не втрачає слів: елемент тримає лише 63 байти (близько 30 літер), тож довший текст
  переноситься на другий рядок (на 10 пікселів нижче) по останньому пробілу, а те, що не вмістилося
  й там, скорочується з "...". Раніше довге повідомлення різалося мовчки, навіть посеред літери. }
procedure Lbl(var Dlg: TDialog; X, Y: LongInt; const S: string);
const
  Per = 62;
var
  K: LongInt;
  A, B: string;
begin
  if Length(S) <= Per then
  begin
    DlgLabel(Dlg, X, Y, FitTextUtf8(S, TextMaxW + 4 - X));
    Exit;
  end;
  K := Per;
  while (K > 1) and (S[K] <> ' ') do
    Dec(K);
  if K <= 1 then
  begin
    K := Per;
    while (K > 0) and ((Ord(S[K + 1]) and $C0) = $80) do
      Dec(K);
  end;
  A := Copy(S, 1, K);
  B := Trim(Copy(S, K + 1, Length(S)));
  DlgLabel(Dlg, X, Y, FitTextUtf8(A, TextMaxW + 4 - X));
  if Length(B) > Per then
    B := FitTextUtf8(ShortText(B, Per - 3), TextMaxW + 4 - X) + '...';
  if B <> '' then
    DlgLabel(Dlg, X, Y + 10, FitTextUtf8(B, TextMaxW + 4 - X));
end;

function InstallerReportEvidenceMatches(const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): Boolean;
begin
  { Це звірення provenance, не повторна валідація report.
    Backend result має стосуватися того самого report і schema, що й snapshot. }
  InstallerReportEvidenceMatches :=
    (Trim(Hw.ReportId) <> '') and
    (Trim(Ev.ReportId) <> '') and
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
    (Ev.ProfileSelected = (Trim(Hw.ProfileSlug) <> '')) and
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
        and (Trim(Ev.PlanDigest) <> '');
    isConsent:
      InstallerStepAllowsNext := InstallerReportEvidenceMatches(Hw, Ev)
        and InstallerProfileEvidenceMatches(Hw, Ev)
        and InstallerEvidenceAllowsDownstream(Ev)
        and TargetReady and Ev.PlanPreviewAvailable
        and (Trim(Ev.PlanDigest) <> '')
        and (Trim(Ev.ConsentStepPurpose) <> '')
        and (Trim(Ev.ConsentStepDigest) <> '');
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
        else if Trim(Hw.ReportId) = '' then
          InstallerNextBlockReason := 'Звіт wsm-hwcheck не має ідентифікатора.'
        else if Trim(Ev.ReportId) = '' then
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
        else if Trim(Ev.PlanDigest) = '' then
          InstallerNextBlockReason := 'Немає відбитка плану.'
        else if Trim(Ev.ConsentStepPurpose) = '' then
          InstallerNextBlockReason := 'Немає призначення кроку згоди.'
        else if Trim(Ev.ConsentStepDigest) = '' then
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

function InstallerDialogSelectedDiskIndex(const Dlg: TDialog;
  DiskPage: LongInt): LongInt;
var
  I, RowIndex: LongInt;
begin
  InstallerDialogSelectedDiskIndex := -1;
  { Selection belongs to the list control, not to current keyboard focus.
    The host may inspect it after the user has moved focus to Next. }
  for I := 0 to Dlg.Count - 1 do
    if Dlg.Ctl[I].Kind = ckList then
    begin
      RowIndex := DlgListSel(Dlg, I);
      if (RowIndex >= 0) and (RowIndex < InstPageRows) then
        InstallerDialogSelectedDiskIndex := DiskPage * InstPageRows + RowIndex;
      Exit;
    end;
end;

procedure AddDiskList(var Dlg: TDialog; const Hw: THwSnapshot;
  DiskPage: LongInt; Y: LongInt);
var
  ListIndex, First, Last, I, PageCount: LongInt;
  Item: string;
begin
  PageCount := InstallerDiskPageCount(Hw);
  if PageCount = 0 then
  begin
    Lbl(Dlg, 4, Y, 'Диски: даних немає - не оцінено.');
    Exit;
  end;

  if DiskPage < 0 then DiskPage := 0;
  if DiskPage >= PageCount then DiskPage := PageCount - 1;
  First := DiskPage * InstPageRows;
  Last := First + InstPageRows - 1;
  if Last >= Length(Hw.Disks) then
    Last := High(Hw.Disks);
  if Last - First + 1 > ListMax then
    Last := First + ListMax - 1;

  ListIndex := DlgList(Dlg, 4, Y, 350, 112);
  if ListIndex >= 0 then
    Dlg.Ctl[ListIndex].Sel := -1; { Немає початкової цілі без дії людини. }
  for I := First to Last do
  begin
    { Рядок списку обмежений 47 байтами (кирилиця 2 байти): без "/dev/" і з короткими словами,
      щоб стан ідентичності не обрізався. }
    Item := Hw.Disks[I].Name;
    if Copy(Item, 1, 5) = '/dev/' then
      Item := Copy(Item, 6, Length(Item));
    Item := Item + ' ' + Hw.Disks[I].Model;
    if Hw.Disks[I].Removable then
      Item := Item + ' знімний';
    if not Hw.Disks[I].IdentityEvaluated then
      Item := Item + ' не оцінено'
    else if Hw.Disks[I].IdentityMatched then
      Item := Item + ' збігається'
    else
      Item := Item + ' не збігається';
    if I = Hw.SelectedDiskIndex then
      Item := '+ ' + Item;
    DlgListAdd(Dlg, ListIndex, ShortText(Item, 47));
  end;

  if (Hw.SelectedDiskIndex >= First) and (Hw.SelectedDiskIndex <= Last) then
    Dlg.Ctl[ListIndex].Sel := Hw.SelectedDiskIndex - First;
  Lbl(Dlg, 240, Y + 116, 'Сторінка ' + OsIntToStr(DiskPage + 1) + ' із ' + OsIntToStr(PageCount));
  if DiskPage > 0 then
    DlgButton(Dlg, 4, Y + 130, 72, 'Попередні', InstCmdDiskPrev, False);
  if DiskPage + 1 < PageCount then
    DlgButton(Dlg, 82, Y + 130, 72, 'Наступні', InstCmdDiskNext, False);
end;

procedure AddActionButtons(var Dlg: TDialog; Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence);
var
  CancelIndex, BackIndex: LongInt;
  BlockReason: string;
begin
  CancelIndex := -1;
  BackIndex := -1;
  if Step <> isHardware then
    BackIndex := DlgButton(Dlg, 4, 236, 48, InstallerCommandLabel(icBack),
      InstCmdBack, False);

  if Step <> isSummary then
  begin
    if InstallerStepAllowsNext(Step, Hw, Ev) then
      DlgButton(Dlg, 56, 236, 48, InstallerCommandLabel(icNext),
        InstCmdNext, False)
    else
    begin
      BlockReason := InstallerNextBlockReason(Step, Hw, Ev);
      if (Step = isHardware) or (Step = isTarget) then
        Lbl(Dlg, 4, 210, ShortText('Далі вимкнено: ' + BlockReason, 110))
      else
        Lbl(Dlg, 4, 188, ShortText('Далі вимкнено: ' + BlockReason, 110));
    end;
  end;

  { Образ у новий файл не чіпає дисків, тому звіт про обладнання йому не потрібен. }
  if (Step = isHardware) and Ev.ImageAvailable then
  begin
    DlgButton(Dlg, 222, 214, 150, 'Образ у файл', InstCmdImage, False);
    if Ev.ImageStatus <> '' then
      Lbl(Dlg, 4, 194, Ev.ImageStatus);
  end;

  { Попередній перегляд і журнал - окремі read-only команди. }
  if Ev.ReportPresent then
    DlgButton(Dlg, 108, 236, 78, 'Перегляд', InstCmdPreview, False);
  if Ev.JournalAvailable then
    DlgButton(Dlg, 190, 236, 78, 'Журнал', InstCmdJournal, False);

  if Step <> isSummary then
  begin
    CancelIndex := DlgButton(Dlg, 300, 236, 72,
      InstallerCommandLabel(icCancel), InstCmdCancel, False);
    Dlg.CancelCmd := InstCmdCancel;
    if CancelIndex >= 0 then
      Dlg.Focus := CancelIndex;
  end
  else
  begin
    { Підсумок не має команди "Скасувати": Esc повертає до перегляду згоди. }
    Dlg.CancelCmd := InstCmdBack;
    if BackIndex >= 0 then
      Dlg.Focus := BackIndex;
  end;
end;

function BuildHardware(var Dlg: TDialog; const Hw: THwSnapshot;
  DiskPage: LongInt): LongInt;
begin
  Lbl(Dlg, 4, 4, 'Обладнання');
  if Trim(Hw.CpuModel) = '' then
    Lbl(Dlg, 4, 15, 'Процесор: не оцінено')
  else
    Lbl(Dlg, 4, 15, ShortText('Процесор: ' + Hw.CpuModel, 100));
  if Hw.MemoryMiB <= 0 then
    Lbl(Dlg, 4, 26, 'Пам''ять: не оцінено')
  else
    Lbl(Dlg, 4, 26, 'Пам''ять: ' + OsIntToStr(Hw.MemoryMiB) + ' МіБ');
  if Trim(Hw.Firmware) = '' then
    Lbl(Dlg, 4, 37, 'Прошивка: не оцінено')
  else
    Lbl(Dlg, 4, 37, ShortText('Прошивка: ' + Hw.Firmware, 100));
  case Hw.Report of
    hrsFresh:
      Lbl(Dlg, 4, 48, ShortText('Звіт wsm-hwcheck: свіжий; ' + Hw.ReportId, 100));
    hrsStale:
      Lbl(Dlg, 4, 48, 'Звіт wsm-hwcheck: застарілий');
    hrsMissing:
      Lbl(Dlg, 4, 48, 'Звіт відсутній: не оцінено');
  end;
  if (Trim(Hw.SchemaVersion) = '') and (Trim(Hw.ReportSource) = '') then
    Lbl(Dlg, 4, 59, 'Схема та джерело: не оцінено')
  else if Trim(Hw.SchemaVersion) = '' then
    Lbl(Dlg, 4, 59, ShortText('Джерело: ' + Hw.ReportSource, 100))
  else
    Lbl(Dlg, 4, 59, ShortText('Схема: ' + Hw.SchemaVersion +
      '; джерело: ' + Hw.ReportSource, 100));
  AddDiskList(Dlg, Hw, DiskPage, 76);
  BuildHardware := Dlg.Count;
end;

function BuildProfile(var Dlg: TDialog; const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): LongInt;
var
  I: LongInt;
begin
  Lbl(Dlg, 4, 4, 'Профіль');
  if Hw.ProfileSlug = '' then
  begin
    Lbl(Dlg, 4, 20, 'Профілю цієї машини ще нема.');
    DlgButton(Dlg, 4, 40, 150, 'Створити чернетку', InstCmdDraft, False);
    BuildProfile := Dlg.Count;
    Exit;
  end;
  if Hw.ProfileEvidenceSource = HwDraftSource then
  begin
    Lbl(Dlg, 4, 20, 'ЧЕРНЕТКА, НЕ ПЕРЕВІРЕНО');
    Lbl(Dlg, 4, 36, ShortText(Ev.ProfileSlug, 60));
    { вікно має обмежене число елементів: кнопки йдуть після переліку }
    for I := 0 to High(Hw.NotAssessed) do
      if I < 8 then
        Lbl(Dlg, 4, 54 + I * 14, ShortText(Hw.NotAssessed[I], 60));
    BuildProfile := Dlg.Count;
    Exit;
  end;
  Lbl(Dlg, 4, 18, 'Стан: ' + InstallerProfileStateText(Ev.ProfileState));
  Lbl(Dlg, 4, 32, ShortText('Профіль: ' + Ev.ProfileSlug, 100));
  Lbl(Dlg, 4, 46, ShortText('Відбиток джерела доказів: ' + Ev.ProfileSourceDigest, 100));
  Lbl(Dlg, 4, 60, ShortText('Зіставлення: ' + Ev.ProfileMatchDetails, 100));
  if Length(Hw.KnownLimitations) > 0 then
    Lbl(Dlg, 4, 76, ShortText('Обмеження: ' + Hw.KnownLimitations[0], 100));
  if Length(Hw.NotAssessed) > 0 then
    Lbl(Dlg, 4, 90, ShortText('Не оцінено: ' + Hw.NotAssessed[0], 100));
  if Hw.ProfileEvidenceSource <> '' then
    Lbl(Dlg, 4, 212, ShortText('Джерело доказів: ' + Hw.ProfileEvidenceSource, 110))
  else
    Lbl(Dlg, 4, 212, 'Джерело доказів: звіт обладнання і профіль.');
  BuildProfile := Dlg.Count;
end;

function BuildTarget(var Dlg: TDialog; const Hw: THwSnapshot;
  const Ev: TInstallerEvidence; DiskPage: LongInt): LongInt;
begin
  Lbl(Dlg, 4, 4, 'Ціль (диск) - лише перегляд');
  Lbl(Dlg, 4, 18, 'Придатних незнімних дисків: ' + OsIntToStr(HwUsableDiskCount(Hw)));
  if HwSelectedDiskAvailable(Hw) then
  begin
    Lbl(Dlg, 4, 32, ShortText('Обрано: ' +
      Hw.Disks[Hw.SelectedDiskIndex].Name + ' ' +
      Hw.Disks[Hw.SelectedDiskIndex].Model, 100));
    if InstallerSelectedDiskEvidenceReady(Hw, Ev) then
      Lbl(Dlg, 4, 46, 'Ідентичність диска підтверджено')
    else if Ev.TargetIdentityCaptured then
      Lbl(Dlg, 4, 46, ShortText(
        InstallerSelectedDiskBlockReason(Hw, Ev), 100))
    else
      Lbl(Dlg, 4, 46, 'Ідентичність диска не перевірено');
  end
  else if Hw.SelectedDiskIndex < 0 then
    Lbl(Dlg, 4, 32, 'Цільовий диск ще не обрано')
  else
    Lbl(Dlg, 4, 32, 'Цільовий диск не має підтвердженої ідентичності');
  Lbl(Dlg, 4, 60, 'Джерело: ідентичність диска.');
  AddDiskList(Dlg, Hw, DiskPage, 78);
  BuildTarget := Dlg.Count;
end;

function SelectedDiskSummary(const Hw: THwSnapshot): string;
begin
  if HwSelectedDiskAvailable(Hw) then
    SelectedDiskSummary := 'Ціль: ' + Hw.Disks[Hw.SelectedDiskIndex].Name + ' ' +
      Hw.Disks[Hw.SelectedDiskIndex].Model
  else if Hw.SelectedDiskIndex < 0 then
    SelectedDiskSummary := 'Ціль: не обрано'
  else
    SelectedDiskSummary := 'Ціль: ідентичність не підтверджено';
end;

function BuildPartition(var Dlg: TDialog; const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): LongInt;
var
  Y, P: LongInt;
  Rest: string;
begin
  Lbl(Dlg, 4, 4, 'Розмітка (перегляд)');
  Lbl(Dlg, 4, 18, 'План: ' + BoolToStr(Ev.PlanPreviewAvailable, 'передано', 'відсутній'));
  Lbl(Dlg, 4, 32, ShortText('Відбиток плану: ' + Ev.PlanDigest, 110));
  Lbl(Dlg, 4, 46, 'Обмеження: ' + OsIntToStr(Ev.KnownLimitationsCount) + '; не оцінено: ' + OsIntToStr(Ev.NotAssessedCount));
  Lbl(Dlg, 4, 62, ShortText(SelectedDiskSummary(Hw), 100));
  Y := 80;
  Rest := Ev.PlanSummary;
  while (Rest <> '') and (Y < 190) do
  begin
    P := Pos(#10, Rest);
    if P = 0 then
      P := Length(Rest) + 1;
    Lbl(Dlg, 4, Y, ShortText(Copy(Rest, 1, P - 1), 100));
    Rest := Copy(Rest, P + 1, Length(Rest));
    Inc(Y, 14);
  end;
  if (Ev.PlanRefusal <> '') and not Ev.PlanPreviewAvailable then
  begin
    Lbl(Dlg, 4, 80, 'Плану нема:');
    Lbl(Dlg, 4, 94, ShortText(Ev.PlanRefusal, 100));
  end;
  Lbl(Dlg, 4, 212, 'Джерело доказу: план розмітки.');
  BuildPartition := Dlg.Count;
end;

{ Пакети покоління під згодою: що саме буде встановлено, або чому списку нема. Нічого не показуємо,
  коли джерело пакетів не підключено (Ev без полів пакетів): старі кадри лишаються без змін. }
procedure AddPackageLines(var Dlg: TDialog; const Ev: TInstallerEvidence; Y0: LongInt);
var
  Y, P: LongInt;
  Rest: string;
begin
  if Ev.PackagesAvailable and (Ev.PackagesSummary <> '') then
  begin
    Y := Y0;
    Rest := Ev.PackagesSummary;
    while (Rest <> '') and (Y < 200) do
    begin
      P := Pos(#10, Rest);
      if P = 0 then
        P := Length(Rest) + 1;
      Lbl(Dlg, 4, Y, ShortText(Copy(Rest, 1, P - 1), 60));
      Rest := Copy(Rest, P + 1, Length(Rest));
      Inc(Y, 12);
    end;
  end
  else if Ev.PackagesRefusal <> '' then
  begin
    Lbl(Dlg, 4, Y0, 'Пакетів нема:');
    Lbl(Dlg, 4, Y0 + 12, ShortText(Ev.PackagesRefusal, 100));
  end;
end;

function BuildConsent(var Dlg: TDialog; const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): LongInt;
begin
  Lbl(Dlg, 4, 4, 'Згода (перегляд; не підтвердження)');
  Lbl(Dlg, 4, 18, 'Крок згоди: ' + OsIntToStr(Ev.ConsentStepIndex));
  Lbl(Dlg, 4, 32, ShortText('Призначення: ' + Ev.ConsentStepPurpose, 110));
  Lbl(Dlg, 4, 46, ShortText('Відбиток плану: ' + Ev.PlanDigest, 110));
  Lbl(Dlg, 4, 60, ShortText('Відбиток кроку: ' + Ev.ConsentStepDigest, 110));
  Lbl(Dlg, 4, 76, ShortText(SelectedDiskSummary(Hw), 100));
  AddPackageLines(Dlg, Ev, 92);
  Lbl(Dlg, 4, 212, 'Джерело доказу: згода; FPC її не створює.');
  BuildConsent := Dlg.Count;
end;

function BuildSummary(var Dlg: TDialog; const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): LongInt;
begin
  Lbl(Dlg, 4, 4, 'Підсумок');
  Lbl(Dlg, 4, 18, ShortText('Звіт: ' + Ev.ReportId, 110));
  Lbl(Dlg, 4, 32, 'Профіль: ' + InstallerProfileStateText(Ev.ProfileState));
  Lbl(Dlg, 4, 46, ShortText('Відбиток плану: ' + Ev.PlanDigest, 110));
  Lbl(Dlg, 4, 60, ShortText('Відбиток згоди: ' + Ev.ConsentStepDigest, 110));
  Lbl(Dlg, 4, 74, 'Підтверджено: ' + OsIntToStr(Ev.ConfirmedCount) + '; обмеження: ' + OsIntToStr(Ev.KnownLimitationsCount) + '; не оцінено: ' + OsIntToStr(Ev.NotAssessedCount));
  Lbl(Dlg, 4, 96, ShortText(SelectedDiskSummary(Hw), 100));
  Lbl(Dlg, 4, 112, 'Запис на фізичний диск не виконується.');
  Lbl(Dlg, 4, 212, 'Джерела: звіт, докази, план, згода.');
  BuildSummary := Dlg.Count;
end;

function InstallerBuildStep(var Dlg: TDialog; Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence;
  DiskPage: LongInt): LongInt; overload;
begin
  DlgInit(Dlg);
  case Step of
    isHardware:  InstallerBuildStep := BuildHardware(Dlg, Hw, DiskPage);
    isProfile:   InstallerBuildStep := BuildProfile(Dlg, Hw, Ev);
    isTarget:    InstallerBuildStep := BuildTarget(Dlg, Hw, Ev, DiskPage);
    isPartition: InstallerBuildStep := BuildPartition(Dlg, Hw, Ev);
    isConsent:   InstallerBuildStep := BuildConsent(Dlg, Hw, Ev);
    isSummary:   InstallerBuildStep := BuildSummary(Dlg, Hw, Ev);
  else
    InstallerBuildStep := 0;
  end;
  AddActionButtons(Dlg, Step, Hw, Ev);
  InstallerBuildStep := Dlg.Count;
end;

function InstallerBuildStep(var Dlg: TDialog; Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence): LongInt; overload;
begin
  InstallerBuildStep := InstallerBuildStep(Dlg, Step, Hw, Ev, 0);
end;

procedure DialogFailure(var Failures: string; const S: string);
begin
  if Failures <> '' then
    Failures := Failures + LineEnding;
  Failures := Failures + S;
end;

procedure DialogExpect(Condition: Boolean; var Failures: string;
  const S: string);
begin
  if not Condition then
    DialogFailure(Failures, S);
end;

function DialogHasDisabledReason(const Dlg: TDialog): Boolean;
var
  I: LongInt;
begin
  DialogHasDisabledReason := False;
  for I := 0 to Dlg.Count - 1 do
    if (Dlg.Ctl[I].Kind = ckLabel) and
       ((Dlg.Ctl[I].Y = 188) or (Dlg.Ctl[I].Y = 210) or
        (Dlg.Ctl[I].Y = 220)) and
       (Trim(Dlg.Ctl[I].Text) <> '') then
      Exit(True);
end;

function DialogContains(const Dlg: TDialog; const Needle: string): Boolean;
var
  I: LongInt;
begin
  DialogContains := False;
  for I := 0 to Dlg.Count - 1 do
    if Pos(Needle, Dlg.Ctl[I].Text) > 0 then
      Exit(True);
end;

procedure EvidenceForSnapshot(const Hw: THwSnapshot;
  var Ev: TInstallerEvidence);
begin
  InstallerEvidenceClear(Ev);
  Ev.ReportPresent := Hw.Report <> hrsMissing;
  Ev.ReportFresh := Hw.Report = hrsFresh;
  Ev.ReportId := Hw.ReportId;
  Ev.ReportSchemaVersion := Hw.SchemaVersion;
  Ev.ProfileSelected := Hw.ProfileSlug <> '';
  Ev.ProfileSlug := Hw.ProfileSlug;
  Ev.ProfileState := ipsNoProfile;
  if Ev.ProfileSelected then
  begin
    if not Hw.ProfileHasEvidence then
      Ev.ProfileState := ipsEvidenceMissing
    else if not Hw.ProfileMatchesReport then
      Ev.ProfileState := ipsUnmatched
    else
      Ev.ProfileState := ipsValidated;
  end;
  Ev.ProfileMatchesReport := Hw.ProfileMatchesReport;
  Ev.SelectedDiskIndex := Hw.SelectedDiskIndex;
  Ev.TargetIdentityCaptured := HwSelectedDiskAvailable(Hw);
  Ev.PlanPreviewAvailable := Hw.ProfileHasEvidence and Hw.ProfileMatchesReport
    and HwSelectedDiskAvailable(Hw);
  Ev.PlanDigest := 'synthetic-plan-digest';
  Ev.ConsentStepIndex := 1;
  Ev.ConsentStepPurpose := 'synthetic consent preview';
  Ev.ConsentStepDigest := 'synthetic-consent-digest';
end;

function InstallerDialogSelfTest(var Failures: string): Boolean;
var
  Machines: array[0..3] of THwSnapshot;
  Names: array[0..3] of string;
  Evidence: TInstallerEvidence;
  State: TInstallerState;
  Dlg: TDialog;
  Step: TInstallerStep;
  MachineIndex: LongInt;
  Provider: TStaticHwProvider;
  Snapshot: THwSnapshot;
  Pages: LongInt;
begin
  Failures := '';
  Machines[0] := SyntheticVerified;
  Machines[1] := SyntheticNoProfile;
  Machines[2] := SyntheticNoReport;
  Machines[3] := SyntheticIdentityMismatch;
  Names[0] := 'звіт і профіль';
  Names[1] := 'звіт без профілю';
  Names[2] := 'без звіту';
  Names[3] := 'ідентичність диска не збігається';

  DialogExpect((Machines[2].CpuModel = '') and
    (Machines[2].MemoryMiB = 0) and (Machines[2].Firmware = '') and
    (Length(Machines[2].Disks) = 0),
    Failures, 'без звіту жодна характеристика відомої машини не успадковується');

  { Відсутній report не може успадкувати синтетичні апаратні дані. }
  DialogExpect(Machines[2].CpuModel = '', Failures,
    'без звіту процесор має бути не оцінений');
  DialogExpect(Machines[2].MemoryMiB = 0, Failures,
    'без звіту обсяг пам''яті не має вигадуватися');
  DialogExpect(Machines[2].Firmware = '', Failures,
    'без звіту режим прошивки має бути не оцінений');
  DialogExpect(Length(Machines[2].Disks) = 0, Failures,
    'без звіту список дисків не має містити синтетичні значення');

  EvidenceForSnapshot(Machines[2], Evidence);
  InstallerBuildStep(Dlg, isHardware, Machines[2], Evidence);
  DialogExpect(DialogContains(Dlg, 'Процесор: не оцінено'), Failures,
    'екран обладнання показує невідомий процесор як не оцінений');
  DialogExpect(DialogContains(Dlg, 'Пам''ять: не оцінено'), Failures,
    'екран обладнання не показує 0 МіБ як виміряне значення');
  DialogExpect(DialogContains(Dlg, 'Прошивка: не оцінено'), Failures,
    'екран обладнання показує невідомий режим прошивки як не оцінений');
  DialogExpect(DialogContains(Dlg, 'Схема та джерело: не оцінено'), Failures,
    'екран обладнання показує відсутнє походження report як не оцінене');
  DialogExpect(DialogContains(Dlg, 'Диски: даних немає - не оцінено.'), Failures,
    'відсутні диски не подаються як успішно перевірені');

  { Свіжий звіт без ID не може активувати "Далі". }
  Snapshot := Machines[0];
  Snapshot.ReportId := '';
  EvidenceForSnapshot(Snapshot, Evidence);
  InstallerBuildStep(Dlg, isHardware, Snapshot, Evidence);
  DialogExpect(not InstallerStepAllowsNext(isHardware, Snapshot, Evidence),
    Failures, 'свіжий звіт без ідентифікатора блокує "Далі"');
  DialogExpect(Pos('ідентифікатора',
    LowerCase(InstallerNextBlockReason(isHardware, Snapshot, Evidence))) > 0,
    Failures, 'відсутній ID звіту має окрему причину блокування');
  DialogExpect(DialogHasDisabledReason(Dlg), Failures,
    'діалог показує причину блокування звіту без ID');

  for MachineIndex := 0 to High(Machines) do
  begin
    EvidenceForSnapshot(Machines[MachineIndex], Evidence);
    for Step := Low(TInstallerStep) to High(TInstallerStep) do
    begin
      InstallerBuildStep(Dlg, Step, Machines[MachineIndex], Evidence);
      DialogExpect(Dlg.Count > 0, Failures,
        Names[MachineIndex] + ': діалог кожного кроку має вміст');
      DialogExpect(Dlg.Count <= CtlMax, Failures,
        Names[MachineIndex] + ': діалог не перевищує 16 елементів');
      if (MachineIndex = 2) and (Step = isHardware) then
      begin
        DialogExpect(DialogContains(Dlg, 'Процесор: не оцінено'), Failures,
          'без звіту процесор показується як не оцінений');
        DialogExpect(DialogContains(Dlg, 'Пам''ять: не оцінено'), Failures,
          'без звіту пам''ять показується як не оцінена');
        DialogExpect(DialogContains(Dlg, 'Прошивка: не оцінено'), Failures,
          'без звіту прошивка показується як не оцінена');
        DialogExpect(DialogContains(Dlg, 'Схема та джерело: не оцінено'), Failures,
          'без звіту схема та джерело лишаються не оціненими');
        DialogExpect(not DialogContains(Dlg, 'Synthetic'), Failures,
          'без звіту діалог не показує характеристики іншої машини');
      end;
      if not InstallerStepAllowsNext(Step, Machines[MachineIndex], Evidence) then
      begin
        DialogExpect(InstallerNextBlockReason(Step, Machines[MachineIndex], Evidence) <> '',
          Failures, Names[MachineIndex] + ': недоступне "Далі" має причину');
        if Step <> isSummary then
          DialogExpect(DialogHasDisabledReason(Dlg),
            Failures, Names[MachineIndex] + ': причина вимкнення видима в діалозі');
      end;
    end;
  end;

  EvidenceForSnapshot(Machines[1], Evidence);
  InstallerInit(State, Evidence);
  DialogExpect(InstallerHandleCommand(State, icNext), Failures,
    'свіжий звіт переводить на крок профілю');
  DialogExpect(State.Current = isProfile, Failures,
    'після звіту без профілю поточним є крок профілю');
  DialogExpect(not InstallerCommandEnabled(State, icNext), Failures,
    'без профілю "Далі" вимкнено');
  DialogExpect(not InstallerHandleCommand(State, icNext), Failures,
    'без профілю перехід до цілі/згоди відхиляється');
  DialogExpect(State.Current = isProfile, Failures,
    'без профілю модель лишається на кроці профілю');

  Snapshot := Machines[0];
  SetLength(Snapshot.Disks, 29);
  for MachineIndex := 0 to High(Snapshot.Disks) do
  begin
    Snapshot.Disks[MachineIndex].Name := '/dev/sd' + IntToStr(MachineIndex);
    Snapshot.Disks[MachineIndex].Model := 'Synthetic disk';
    Snapshot.Disks[MachineIndex].IdentityEvaluated := True;
    Snapshot.Disks[MachineIndex].IdentityMatched := True;
    Snapshot.Disks[MachineIndex].Removable := False;
  end;
  Snapshot.SelectedDiskIndex := 0;
  EvidenceForSnapshot(Snapshot, Evidence);
  Pages := InstallerDiskPageCount(Snapshot);
  DialogExpect(Pages = 3, Failures, 'довгий список дисків ділиться на три сторінки');
  InstallerBuildStep(Dlg, isHardware, Snapshot, Evidence, 2);
  DialogExpect(DialogContains(Dlg, 'Сторінка 3 із 3'), Failures,
    'діалог показує номер поточної сторінки дисків');
  InstallerBuildStep(Dlg, isTarget, Snapshot, Evidence, 2);
  for MachineIndex := 0 to Dlg.Count - 1 do
    if Dlg.Ctl[MachineIndex].Kind = ckList then
    begin
      Dlg.Focus := MachineIndex;
      Dlg.Ctl[MachineIndex].Sel := 0;
      Break;
    end;
  DialogExpect(InstallerDialogSelectedDiskIndex(Dlg, 2) = 28, Failures,
    'вибір зі сторінки повертає абсолютний індекс диска');
  for MachineIndex := 0 to Dlg.Count - 1 do
    if Dlg.Ctl[MachineIndex].Kind = ckButton then
    begin
      Dlg.Focus := MachineIndex;
      Break;
    end;
  DialogExpect((Dlg.Focus >= 0) and
    (Dlg.Ctl[Dlg.Focus].Kind = ckButton), Failures,
    'фокус після вибору диска має перейти на кнопку');
  DialogExpect(InstallerDialogSelectedDiskIndex(Dlg, 2) = 28, Failures,
    'вибір диска лишається доступним після переходу фокусу на кнопку');
  Snapshot := Machines[0];
  Snapshot.SelectedDiskIndex := -1;
  EvidenceForSnapshot(Snapshot, Evidence);
  InstallerBuildStep(Dlg, isTarget, Snapshot, Evidence);
  DialogExpect(InstallerDialogSelectedDiskIndex(Dlg, 0) = -1, Failures,
    'ціль не обирається автоматично до дії користувача');
  DialogExpect(not InstallerStepAllowsNext(isTarget, Snapshot, Evidence), Failures,
    'без явного вибору цілі перехід вимкнено');

  EvidenceForSnapshot(Machines[0], Evidence);
  Evidence.SelectedDiskIndex := 1;
  InstallerBuildStep(Dlg, isTarget, Machines[0], Evidence);
  DialogExpect(not InstallerStepAllowsNext(isTarget, Machines[0], Evidence),
    Failures, 'старий доказ не дозволяє перейти до цілі з іншим індексом');
  DialogExpect(InstallerNextBlockReason(isTarget, Machines[0], Evidence) <> '',
    Failures, 'заміна індексу має пояснену причину блокування');
  DialogExpect(DialogHasDisabledReason(Dlg), Failures,
    'старий доказ не відображається як підтвердження іншої цілі');

  EvidenceForSnapshot(Machines[3], Evidence);
  DialogExpect(not HwSelectedDiskAvailable(Machines[3]), Failures,
    'диск із невідповідною ідентичністю не може бути ціллю');
  DialogExpect(not InstallerStepAllowsNext(isTarget, Machines[3], Evidence), Failures,
    'невідповідність цілі блокує перехід до розмітки');
  DialogExpect(InstallerNextBlockReason(isTarget, Machines[3], Evidence) <> '',
    Failures, 'причина невідповідності диска показується явно');

  EvidenceForSnapshot(Machines[0], Evidence);
  Evidence.SelectedDiskIndex := 1;
  DialogExpect(not InstallerStepAllowsNext(isTarget, Machines[0], Evidence), Failures,
    'evidence іншого диска не може підтвердити поточну ціль');
  DialogExpect(InstallerNextBlockReason(isTarget, Machines[0], Evidence) <> '',
    Failures, 'невідповідність індексу evidence має пояснення');

  Snapshot := Machines[0];
  Snapshot.Disks[0].IdentityEvaluated := False;
  EvidenceForSnapshot(Snapshot, Evidence);
  DialogExpect(not InstallerStepAllowsNext(isTarget, Snapshot, Evidence), Failures,
    'невідома ідентичність не може вважатися pass');
  DialogExpect(InstallerNextBlockReason(isTarget, Snapshot, Evidence) <> '',
    Failures, 'невідома ідентичність має окрему причину блокування');
  InstallerBuildStep(Dlg, isTarget, Snapshot, Evidence);
  DialogExpect(DialogHasDisabledReason(Dlg), Failures,
    'перехід із невідомою ідентичністю явно вимкнений');
  DialogExpect(not Snapshot.Disks[0].IdentityEvaluated, Failures,
    'невідомий стан знімка лишається "не оцінено", а не pass');

  EvidenceForSnapshot(Machines[0], Evidence);
  Evidence.SelectedDiskIndex := 1;
  DialogExpect(not InstallerStepAllowsNext(isTarget, Machines[0], Evidence), Failures,
    'evidence іншого диска відхиляється для поточної цілі');

  InstallerBuildStep(Dlg, isSummary, Machines[0], Evidence);
  DialogExpect(Dlg.CancelCmd = InstCmdBack, Failures,
    'Esc на підсумку повертає назад');
  DialogExpect((Dlg.Focus >= 0) and
    (Dlg.Ctl[Dlg.Focus].Cmd = InstCmdBack), Failures,
    'фокус підсумку стоїть на безпечній команді "Назад"');
  for MachineIndex := 0 to Dlg.Count - 1 do
    DialogExpect(Dlg.Ctl[MachineIndex].Cmd <> InstCmdCancel, Failures,
      'на підсумку немає нечинної команди "Скасувати"');

  { Backend metadata must be bound to this exact report and profile. }
  EvidenceForSnapshot(Machines[0], Evidence);
  Evidence.ReportId := 'fixture-other-report';
  DialogExpect(not InstallerStepAllowsNext(isHardware, Machines[0], Evidence), Failures,
    'чужий report ID не дозволяє відкрити крок профілю');
  DialogExpect(Pos('іншому звіту', InstallerNextBlockReason(
    isHardware, Machines[0], Evidence)) > 0, Failures,
    'невідповідність report ID має пояснену причину');
  InstallerBuildStep(Dlg, isHardware, Machines[0], Evidence);
  DialogExpect(DialogHasDisabledReason(Dlg), Failures,
    'невідповідність report ID видно в діалозі');

  EvidenceForSnapshot(Machines[0], Evidence);
  Evidence.ReportSchemaVersion := 'fixture-other-schema';
  DialogExpect(not InstallerStepAllowsNext(isHardware, Machines[0], Evidence), Failures,
    'чужа версія схеми не дозволяє перейти до профілю');
  DialogExpect(Pos('версії схеми', InstallerNextBlockReason(
    isHardware, Machines[0], Evidence)) > 0, Failures,
    'невідповідність schema version має пояснену причину');

  EvidenceForSnapshot(Machines[0], Evidence);
  Evidence.ProfileSlug := 'fixture/other-profile';
  DialogExpect(not InstallerStepAllowsNext(isProfile, Machines[0], Evidence), Failures,
    'backend evidence іншого профілю не дозволяє перейти до цілі');
  DialogExpect(Pos('іншому апаратному профілю', InstallerNextBlockReason(
    isProfile, Machines[0], Evidence)) > 0, Failures,
    'невідповідність profile slug має пояснену причину');
  InstallerBuildStep(Dlg, isProfile, Machines[0], Evidence);
  DialogExpect(DialogHasDisabledReason(Dlg), Failures,
    'невідповідність profile slug видно в діалозі');

  Provider := TStaticHwProvider.Create(Machines[0]);
  Snapshot := Provider.Snapshot;
  DialogExpect(Snapshot.Report = hrsFresh, Failures,
    'абстрактний provider повертає готовий знімок без файлового читання');
  DialogExpect(Snapshot.ReportId = Machines[0].ReportId, Failures,
    'provider зберігає report ID');
  Provider.Free;

  InstallerDialogSelfTest := Failures = '';
end;

end.
