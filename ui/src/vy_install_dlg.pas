{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Побудова крок╕в ╕нсталятора через наявний системний TDialog.

  Модуль заповню╓ TDialog засобами vy_ctrl. Самост╕йного в╕кна,
  малювання, циклу под╕й, читання файл╕в ╕ запуску команд тут нема╓.
  Власник в╕кна - система "Вишня"; вона в╕дкрива╓ д╕алог через WmAddDialog.

  Довг╕ списки диск╕в обмежен╕ стор╕нками по 14 рядк╕в; сам список н╕коли
  не перевищу╓ системний л╕м╕т 16 рядк╕в по 47 байт.
}
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
unit vy_install_dlg;

interface

uses
  SysUtils, vy_ctrl, vy_install, vy_install_hw, vy_text, vy_wm;

const
  InstCmdBack       = CmdAppBase + 24;
  InstCmdNext       = CmdAppBase + 25;
  InstCmdCancel     = CmdAppBase + 26;
  InstCmdPreview    = CmdAppBase + 27;
  InstCmdJournal    = CmdAppBase + 28;
  InstCmdDiskPrev   = CmdAppBase + 32;
  InstCmdDiskNext   = CmdAppBase + 33;
  InstPageRows      = 14;

function InstallerBuildStep(var Dlg: TDialog; Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence;
  DiskPage: LongInt = 0): LongInt;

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

function InstallerDialogSelfTest(out Failures: string): Boolean;

implementation

const
  TextMaxW = 360;      { видима ширина д╕алогу 380 без пол╕в }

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
  Result := Copy(S, 1, N);
end;

{ П╕дпис не втрача╓ сл╕в: елемент трима╓ лише 63 байти (близько 30 л╕тер), тож довший текст
  переноситься на другий рядок (на 10 п╕ксел╕в нижче) по останньому проб╕лу, а те, що не вм╕стилося
  й там, скорочу╓ться з "...". Ран╕ше довге пов╕домлення р╕залося мовчки, нав╕ть посеред л╕тери. }
procedure Lbl(var Dlg: TDialog; X, Y: LongInt; const S: string);
const
  Per = 62;
var
  K: LongInt;
  A, B: string;
begin
  if Length(S) <= Per then
  begin
    DlgLabel(Dlg, X, Y, FitText(S, TextMaxW + 4 - X));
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
  DlgLabel(Dlg, X, Y, FitText(A, TextMaxW + 4 - X));
  if Length(B) > Per then
    B := FitText(ShortText(B, Per - 3), TextMaxW + 4 - X) + '...';
  if B <> '' then
    DlgLabel(Dlg, X, Y + 10, FitText(B, TextMaxW + 4 - X));
end;

function InstallerReportEvidenceMatches(const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): Boolean;
begin
  { Це зв╕рення provenance, не повторна вал╕дац╕я report.
    Backend result ма╓ стосуватися того самого report ╕ schema, що й snapshot. }
  Result :=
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
  { Уникнути застосування вал╕дованого evidence ╕ншого проф╕лю. }
  Result :=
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
    Exit('Передан╕ докази належать ╕ншому зв╕ту або верс╕╖ схеми.');
  if not InstallerProfileEvidenceMatches(Hw, Ev) then
    Exit('Передан╕ докази належать ╕ншому апаратному проф╕лю.');
  Index := Hw.SelectedDiskIndex;
  if Index < 0 then
    Exit('Ц╕льовий диск не обрано.');
  if Index > High(Hw.Disks) then
    Exit('╤ндекс ц╕льового диска поза межами зн╕мка обладнання.');
  if not Hw.Disks[Index].IdentityEvaluated then
    Exit('╤дентичн╕сть вибраного диска не оц╕нено.');
  if Hw.Disks[Index].Removable then
    Exit('Зн╕мний нос╕й не може бути ц╕льовим диском.');
  if not Hw.Disks[Index].IdentityMatched then
    Exit('╤дентичн╕сть вибраного диска не зб╕га╓ться з проф╕лем.');
  if not Ev.TargetIdentityCaptured then
    Exit('Система ще не п╕дтвердила ╕дентичн╕сть вибраного диска.');
  if Ev.SelectedDiskIndex <> Hw.SelectedDiskIndex then
    Exit('Доказ ╕дентичност╕ належить ╕ншому диску.');
  Result := '';
end;

function InstallerSelectedDiskEvidenceReady(const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): Boolean;
begin
  Result := InstallerReportEvidenceMatches(Hw, Ev)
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
      Result := InstallerReportEvidenceMatches(Hw, Ev)
        and HwAllowsProfile(Hw) and Ev.ReportPresent and Ev.ReportFresh;
    isProfile:
      Result := InstallerReportEvidenceMatches(Hw, Ev)
        and InstallerProfileEvidenceMatches(Hw, Ev)
        and InstallerEvidenceAllowsDownstream(Ev)
        and Hw.ProfileHasEvidence and Hw.ProfileMatchesReport;
    isTarget:
      Result := InstallerReportEvidenceMatches(Hw, Ev)
        and InstallerProfileEvidenceMatches(Hw, Ev)
        and InstallerEvidenceAllowsDownstream(Ev) and TargetReady;
    isPartition:
      Result := InstallerReportEvidenceMatches(Hw, Ev)
        and InstallerProfileEvidenceMatches(Hw, Ev)
        and InstallerEvidenceAllowsDownstream(Ev)
        and TargetReady and Ev.PlanPreviewAvailable
        and (Trim(Ev.PlanDigest) <> '');
    isConsent:
      Result := InstallerReportEvidenceMatches(Hw, Ev)
        and InstallerProfileEvidenceMatches(Hw, Ev)
        and InstallerEvidenceAllowsDownstream(Ev)
        and TargetReady and Ev.PlanPreviewAvailable
        and (Trim(Ev.PlanDigest) <> '')
        and (Trim(Ev.ConsentStepPurpose) <> '')
        and (Trim(Ev.ConsentStepDigest) <> '');
    isSummary:
      Result := False;
  else
    Result := False;
  end;
end;

function InstallerNextBlockReason(Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence): string;
begin
  Result := '';
  if InstallerStepAllowsNext(Step, Hw, Ev) then
    Exit;

  case Step of
    isHardware:
      begin
        if Hw.Report = hrsMissing then
          Result := 'Зв╕т wsm-hwcheck в╕дсутн╕й.'
        else if Hw.Report <> hrsFresh then
          Result := 'Зв╕т wsm-hwcheck застар╕в або не пройшов перев╕рку.'
        else if Trim(Hw.ReportId) = '' then
          Result := 'Зв╕т wsm-hwcheck не ма╓ ╕дентиф╕катора.'
        else if Trim(Ev.ReportId) = '' then
          Result := 'Система перев╕рки не передала ╕дентиф╕катор зв╕ту.'
        else if Ev.ReportId <> Hw.ReportId then
          Result := 'Передан╕ докази належать ╕ншому зв╕ту.'
        else if Ev.ReportSchemaVersion <> Hw.SchemaVersion then
          Result := 'Передан╕ докази належать ╕нш╕й верс╕╖ схеми зв╕ту.'
        else if not InstallerReportEvidenceMatches(Hw, Ev) then
          Result := 'Передан╕ докази не п╕дтверджують поточний зв╕т.'
        else
        begin
          Result := HwBlockReason(Hw);
          if Result = '' then
            Result := 'Зв╕т про обладнання не п╕дтверджено.';
        end;
      end;
    isProfile:
      begin
        if not InstallerReportEvidenceMatches(Hw, Ev) then
          Result := 'Передан╕ докази належать ╕ншому зв╕ту або верс╕╖ схеми.'
        else if not InstallerProfileEvidenceMatches(Hw, Ev) then
          Result := 'Передан╕ докази належать ╕ншому апаратному проф╕лю.'
        else if not Ev.ProfileSelected then
          Result := 'Проф╕ль не обрано - обладнання не оц╕нено для цього проф╕лю.'
        else if Ev.ProfileState <> ipsValidated then
          Result := InstallerProfileStateText(Ev.ProfileState)
        else if not Ev.ProfileMatchesReport then
          Result := 'Проф╕ль не зб╕га╓ться з поточним зв╕том.'
        else
          Result := 'Нема╓ п╕дтверджених доказ╕в проф╕лю.';
      end;
    isTarget:
      begin
        if not InstallerEvidenceAllowsDownstream(Ev) then
          Result := 'Проф╕ль не пройшов перев╕рку доказ╕в ╕ з╕ставлення.'
        else
          Result := InstallerSelectedDiskBlockReason(Hw, Ev);
      end;
    isPartition:
      begin
        if not InstallerSelectedDiskEvidenceReady(Hw, Ev) then
          Result := InstallerSelectedDiskBlockReason(Hw, Ev)
        else
          Result := 'Перев╕рений план розм╕тки ще не передано.';
      end;
    isConsent:
      begin
        if not InstallerSelectedDiskEvidenceReady(Hw, Ev) then
          Result := InstallerSelectedDiskBlockReason(Hw, Ev)
        else if Trim(Ev.PlanDigest) = '' then
          Result := 'Нема╓ в╕дбитка плану.'
        else if Trim(Ev.ConsentStepPurpose) = '' then
          Result := 'Нема╓ призначення кроку згоди.'
        else if Trim(Ev.ConsentStepDigest) = '' then
          Result := 'Нема╓ в╕дбитка конкретного кроку згоди.'
        else
          Result := 'Передумови огляду згоди не п╕дтверджено.';
      end;
    isSummary:
      Result := 'Це останн╕й крок.';
  end;
end;

function InstallerCommandDisabledReason(Command: TInstallerCommand;
  Step: TInstallerStep; const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): string;
begin
  case Command of
    icBack:
      if Step = isHardware then
        Result := 'Це перший крок.'
      else
        Result := '';
    icNext:
      Result := InstallerNextBlockReason(Step, Hw, Ev);
    icCancel:
      if Step = isSummary then
        Result := 'Сеанс перегляду завершено.'
      else
        Result := '';
    icPreview:
      if not Ev.ReportPresent then
        Result := 'Зв╕т wsm-hwcheck для перегляду в╕дсутн╕й.'
      else
        Result := '';
    icJournal:
      if not Ev.JournalAvailable then
        Result := 'Система перев╕рки не надала журнал для читання.'
      else
        Result := '';
  else
    Result := 'Команда недоступна на цьому кроц╕.';
  end;
end;

function InstallerDiskPageCount(const Hw: THwSnapshot): LongInt;
begin
  if Length(Hw.Disks) = 0 then
    Exit(0);
  Result := (Length(Hw.Disks) + InstPageRows - 1) div InstPageRows;
end;

function InstallerDialogSelectedDiskIndex(const Dlg: TDialog;
  DiskPage: LongInt): LongInt;
var
  I, RowIndex: LongInt;
begin
  Result := -1;
  { Selection belongs to the list control, not to current keyboard focus.
    The host may inspect it after the user has moved focus to Next. }
  for I := 0 to Dlg.Count - 1 do
    if Dlg.Ctl[I].Kind = ckList then
    begin
      RowIndex := DlgListSel(Dlg, I);
      if (RowIndex >= 0) and (RowIndex < InstPageRows) then
        Result := DiskPage * InstPageRows + RowIndex;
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
    Lbl(Dlg, 4, Y, 'Диски: даних нема╓ - не оц╕нено.');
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
    Dlg.Ctl[ListIndex].Sel := -1; { Нема╓ початково╖ ц╕л╕ без д╕╖ людини. }
  for I := First to Last do
  begin
    { Рядок списку обмежений 47 байтами (кирилиця 2 байти): без "/dev/" ╕ з короткими словами,
      щоб стан ╕дентичност╕ не обр╕зався. }
    Item := Hw.Disks[I].Name;
    if Copy(Item, 1, 5) = '/dev/' then
      Item := Copy(Item, 6, Length(Item));
    Item := Item + ' ' + Hw.Disks[I].Model;
    if Hw.Disks[I].Removable then
      Item := Item + ' зн╕мний';
    if not Hw.Disks[I].IdentityEvaluated then
      Item := Item + ' не оц╕нено'
    else if Hw.Disks[I].IdentityMatched then
      Item := Item + ' зб╕га╓ться'
    else
      Item := Item + ' не зб╕га╓ться';
    if I = Hw.SelectedDiskIndex then
      Item := '+ ' + Item;
    DlgListAdd(Dlg, ListIndex, ShortText(Item, 47));
  end;

  if (Hw.SelectedDiskIndex >= First) and (Hw.SelectedDiskIndex <= Last) then
    Dlg.Ctl[ListIndex].Sel := Hw.SelectedDiskIndex - First;
  Lbl(Dlg, 240, Y + 116, Format('Стор╕нка %d ╕з %d',
    [DiskPage + 1, PageCount]));
  if DiskPage > 0 then
    DlgButton(Dlg, 4, Y + 130, 72, 'Попередн╕', InstCmdDiskPrev, False);
  if DiskPage + 1 < PageCount then
    DlgButton(Dlg, 82, Y + 130, 72, 'Наступн╕', InstCmdDiskNext, False);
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
        Lbl(Dlg, 4, 210, ShortText('Дал╕ вимкнено: ' + BlockReason, 110))
      else
        Lbl(Dlg, 4, 188, ShortText('Дал╕ вимкнено: ' + BlockReason, 110));
    end;
  end;

  { Попередн╕й перегляд ╕ журнал - окрем╕ read-only команди. }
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
    { П╕дсумок не ма╓ команди "Скасувати": Esc поверта╓ до перегляду згоди. }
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
    Lbl(Dlg, 4, 15, 'Процесор: не оц╕нено')
  else
    Lbl(Dlg, 4, 15, ShortText('Процесор: ' + Hw.CpuModel, 100));
  if Hw.MemoryMiB <= 0 then
    Lbl(Dlg, 4, 26, 'Пам''ять: не оц╕нено')
  else
    Lbl(Dlg, 4, 26, Format('Пам''ять: %d М╕Б', [Hw.MemoryMiB]));
  if Trim(Hw.Firmware) = '' then
    Lbl(Dlg, 4, 37, 'Прошивка: не оц╕нено')
  else
    Lbl(Dlg, 4, 37, ShortText('Прошивка: ' + Hw.Firmware, 100));
  case Hw.Report of
    hrsFresh:
      Lbl(Dlg, 4, 48, ShortText('Зв╕т wsm-hwcheck: св╕жий; ' + Hw.ReportId, 100));
    hrsStale:
      Lbl(Dlg, 4, 48, 'Зв╕т wsm-hwcheck: застар╕лий');
    hrsMissing:
      Lbl(Dlg, 4, 48, 'Зв╕т в╕дсутн╕й: не оц╕нено');
  end;
  if (Trim(Hw.SchemaVersion) = '') and (Trim(Hw.ReportSource) = '') then
    Lbl(Dlg, 4, 59, 'Схема та джерело: не оц╕нено')
  else if Trim(Hw.SchemaVersion) = '' then
    Lbl(Dlg, 4, 59, ShortText('Джерело: ' + Hw.ReportSource, 100))
  else
    Lbl(Dlg, 4, 59, ShortText('Схема: ' + Hw.SchemaVersion +
      '; джерело: ' + Hw.ReportSource, 100));
  AddDiskList(Dlg, Hw, DiskPage, 76);
  Result := Dlg.Count;
end;

function BuildProfile(var Dlg: TDialog; const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): LongInt;
begin
  Lbl(Dlg, 4, 4, 'Проф╕ль');
  Lbl(Dlg, 4, 18, 'Стан: ' + InstallerProfileStateText(Ev.ProfileState));
  Lbl(Dlg, 4, 32, ShortText('Проф╕ль: ' + Ev.ProfileSlug, 100));
  Lbl(Dlg, 4, 46, ShortText('В╕дбиток джерела доказ╕в: ' + Ev.ProfileSourceDigest, 100));
  Lbl(Dlg, 4, 60, ShortText('З╕ставлення: ' + Ev.ProfileMatchDetails, 100));
  if Length(Hw.KnownLimitations) > 0 then
    Lbl(Dlg, 4, 76, ShortText('Обмеження: ' + Hw.KnownLimitations[0], 100));
  if Length(Hw.NotAssessed) > 0 then
    Lbl(Dlg, 4, 90, ShortText('Не оц╕нено: ' + Hw.NotAssessed[0], 100));
  if Hw.ProfileEvidenceSource <> '' then
    Lbl(Dlg, 4, 212, ShortText('Джерело доказ╕в: ' + Hw.ProfileEvidenceSource, 110))
  else
    Lbl(Dlg, 4, 212, 'Джерело доказ╕в: зв╕т обладнання ╕ проф╕ль.');
  Result := Dlg.Count;
end;

function BuildTarget(var Dlg: TDialog; const Hw: THwSnapshot;
  const Ev: TInstallerEvidence; DiskPage: LongInt): LongInt;
begin
  Lbl(Dlg, 4, 4, 'Ц╕ль (диск) - лише перегляд');
  Lbl(Dlg, 4, 18, Format('Придатних незн╕мних диск╕в: %d',
    [HwUsableDiskCount(Hw)]));
  if HwSelectedDiskAvailable(Hw) then
  begin
    Lbl(Dlg, 4, 32, ShortText('Обрано: ' +
      Hw.Disks[Hw.SelectedDiskIndex].Name + ' ' +
      Hw.Disks[Hw.SelectedDiskIndex].Model, 100));
    if InstallerSelectedDiskEvidenceReady(Hw, Ev) then
      Lbl(Dlg, 4, 46, '╤дентичн╕сть диска п╕дтверджено')
    else if Ev.TargetIdentityCaptured then
      Lbl(Dlg, 4, 46, ShortText(
        InstallerSelectedDiskBlockReason(Hw, Ev), 100))
    else
      Lbl(Dlg, 4, 46, '╤дентичн╕сть диска не перев╕рено');
  end
  else if Hw.SelectedDiskIndex < 0 then
    Lbl(Dlg, 4, 32, 'Ц╕льовий диск ще не обрано')
  else
    Lbl(Dlg, 4, 32, 'Ц╕льовий диск не ма╓ п╕дтверджено╖ ╕дентичност╕');
  Lbl(Dlg, 4, 60, 'Джерело: ╕дентичн╕сть диска.');
  AddDiskList(Dlg, Hw, DiskPage, 78);
  Result := Dlg.Count;
end;

function SelectedDiskSummary(const Hw: THwSnapshot): string;
begin
  if HwSelectedDiskAvailable(Hw) then
    Result := 'Ц╕ль: ' + Hw.Disks[Hw.SelectedDiskIndex].Name + ' ' +
      Hw.Disks[Hw.SelectedDiskIndex].Model
  else if Hw.SelectedDiskIndex < 0 then
    Result := 'Ц╕ль: не обрано'
  else
    Result := 'Ц╕ль: ╕дентичн╕сть не п╕дтверджено';
end;

function BuildPartition(var Dlg: TDialog; const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): LongInt;
var
  Y, P: LongInt;
  Rest: string;
begin
  Lbl(Dlg, 4, 4, 'Розм╕тка (перегляд)');
  Lbl(Dlg, 4, 18, 'План: ' + BoolToStr(Ev.PlanPreviewAvailable, 'передано', 'в╕дсутн╕й'));
  Lbl(Dlg, 4, 32, ShortText('В╕дбиток плану: ' + Ev.PlanDigest, 110));
  Lbl(Dlg, 4, 46, Format('Обмеження: %d; не оц╕нено: %d',
    [Ev.KnownLimitationsCount, Ev.NotAssessedCount]));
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
  Lbl(Dlg, 4, 212, 'Джерело доказу: план розм╕тки.');
  Result := Dlg.Count;
end;

{ Пакети покол╕ння п╕д згодою: що саме буде встановлено, або чому списку нема. Н╕чого не показу╓мо,
  коли джерело пакет╕в не п╕дключено (Ev без пол╕в пакет╕в): стар╕ кадри лишаються без зм╕н. }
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
    Lbl(Dlg, 4, Y0, 'Пакет╕в нема:');
    Lbl(Dlg, 4, Y0 + 12, ShortText(Ev.PackagesRefusal, 100));
  end;
end;

function BuildConsent(var Dlg: TDialog; const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): LongInt;
begin
  Lbl(Dlg, 4, 4, 'Згода (перегляд; не п╕дтвердження)');
  Lbl(Dlg, 4, 18, Format('Крок згоди: %d', [Ev.ConsentStepIndex]));
  Lbl(Dlg, 4, 32, ShortText('Призначення: ' + Ev.ConsentStepPurpose, 110));
  Lbl(Dlg, 4, 46, ShortText('В╕дбиток плану: ' + Ev.PlanDigest, 110));
  Lbl(Dlg, 4, 60, ShortText('В╕дбиток кроку: ' + Ev.ConsentStepDigest, 110));
  Lbl(Dlg, 4, 76, ShortText(SelectedDiskSummary(Hw), 100));
  AddPackageLines(Dlg, Ev, 92);
  Lbl(Dlg, 4, 212, 'Джерело доказу: згода; FPC ╖╖ не створю╓.');
  Result := Dlg.Count;
end;

function BuildSummary(var Dlg: TDialog; const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): LongInt;
begin
  Lbl(Dlg, 4, 4, 'П╕дсумок');
  Lbl(Dlg, 4, 18, ShortText('Зв╕т: ' + Ev.ReportId, 110));
  Lbl(Dlg, 4, 32, 'Проф╕ль: ' + InstallerProfileStateText(Ev.ProfileState));
  Lbl(Dlg, 4, 46, ShortText('В╕дбиток плану: ' + Ev.PlanDigest, 110));
  Lbl(Dlg, 4, 60, ShortText('В╕дбиток згоди: ' + Ev.ConsentStepDigest, 110));
  Lbl(Dlg, 4, 74, Format('П╕дтверджено: %d; обмеження: %d; не оц╕нено: %d',
    [Ev.ConfirmedCount, Ev.KnownLimitationsCount, Ev.NotAssessedCount]));
  Lbl(Dlg, 4, 96, ShortText(SelectedDiskSummary(Hw), 100));
  Lbl(Dlg, 4, 112, 'Запис на ф╕зичний диск не викону╓ться.');
  Lbl(Dlg, 4, 212, 'Джерела: зв╕т, докази, план, згода.');
  Result := Dlg.Count;
end;

function InstallerBuildStep(var Dlg: TDialog; Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence;
  DiskPage: LongInt): LongInt;
begin
  DlgInit(Dlg);
  case Step of
    isHardware:  Result := BuildHardware(Dlg, Hw, DiskPage);
    isProfile:   Result := BuildProfile(Dlg, Hw, Ev);
    isTarget:    Result := BuildTarget(Dlg, Hw, Ev, DiskPage);
    isPartition: Result := BuildPartition(Dlg, Hw, Ev);
    isConsent:   Result := BuildConsent(Dlg, Hw, Ev);
    isSummary:   Result := BuildSummary(Dlg, Hw, Ev);
  else
    Result := 0;
  end;
  AddActionButtons(Dlg, Step, Hw, Ev);
  Result := Dlg.Count;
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
  Result := False;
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
  Result := False;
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

function InstallerDialogSelfTest(out Failures: string): Boolean;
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
  Names[0] := 'зв╕т ╕ проф╕ль';
  Names[1] := 'зв╕т без проф╕лю';
  Names[2] := 'без зв╕ту';
  Names[3] := '╕дентичн╕сть диска не зб╕га╓ться';

  DialogExpect((Machines[2].CpuModel = '') and
    (Machines[2].MemoryMiB = 0) and (Machines[2].Firmware = '') and
    (Length(Machines[2].Disks) = 0),
    Failures, 'без зв╕ту жодна характеристика в╕домо╖ машини не успадкову╓ться');

  { В╕дсутн╕й report не може успадкувати синтетичн╕ апаратн╕ дан╕. }
  DialogExpect(Machines[2].CpuModel = '', Failures,
    'без зв╕ту процесор ма╓ бути не оц╕нений');
  DialogExpect(Machines[2].MemoryMiB = 0, Failures,
    'без зв╕ту обсяг пам''ят╕ не ма╓ вигадуватися');
  DialogExpect(Machines[2].Firmware = '', Failures,
    'без зв╕ту режим прошивки ма╓ бути не оц╕нений');
  DialogExpect(Length(Machines[2].Disks) = 0, Failures,
    'без зв╕ту список диск╕в не ма╓ м╕стити синтетичн╕ значення');

  EvidenceForSnapshot(Machines[2], Evidence);
  InstallerBuildStep(Dlg, isHardware, Machines[2], Evidence);
  DialogExpect(DialogContains(Dlg, 'Процесор: не оц╕нено'), Failures,
    'екран обладнання показу╓ нев╕домий процесор як не оц╕нений');
  DialogExpect(DialogContains(Dlg, 'Пам''ять: не оц╕нено'), Failures,
    'екран обладнання не показу╓ 0 М╕Б як вим╕ряне значення');
  DialogExpect(DialogContains(Dlg, 'Прошивка: не оц╕нено'), Failures,
    'екран обладнання показу╓ нев╕домий режим прошивки як не оц╕нений');
  DialogExpect(DialogContains(Dlg, 'Схема та джерело: не оц╕нено'), Failures,
    'екран обладнання показу╓ в╕дсутн╓ походження report як не оц╕нене');
  DialogExpect(DialogContains(Dlg, 'Диски: даних нема╓ - не оц╕нено.'), Failures,
    'в╕дсутн╕ диски не подаються як усп╕шно перев╕рен╕');

  { Св╕жий зв╕т без ID не може активувати "Дал╕". }
  Snapshot := Machines[0];
  Snapshot.ReportId := '';
  EvidenceForSnapshot(Snapshot, Evidence);
  InstallerBuildStep(Dlg, isHardware, Snapshot, Evidence);
  DialogExpect(not InstallerStepAllowsNext(isHardware, Snapshot, Evidence),
    Failures, 'св╕жий зв╕т без ╕дентиф╕катора блоку╓ "Дал╕"');
  DialogExpect(Pos('╕дентиф╕катора',
    LowerCase(InstallerNextBlockReason(isHardware, Snapshot, Evidence))) > 0,
    Failures, 'в╕дсутн╕й ID зв╕ту ма╓ окрему причину блокування');
  DialogExpect(DialogHasDisabledReason(Dlg), Failures,
    'д╕алог показу╓ причину блокування зв╕ту без ID');

  for MachineIndex := 0 to High(Machines) do
  begin
    EvidenceForSnapshot(Machines[MachineIndex], Evidence);
    for Step := Low(TInstallerStep) to High(TInstallerStep) do
    begin
      InstallerBuildStep(Dlg, Step, Machines[MachineIndex], Evidence);
      DialogExpect(Dlg.Count > 0, Failures,
        Names[MachineIndex] + ': д╕алог кожного кроку ма╓ вм╕ст');
      DialogExpect(Dlg.Count <= CtlMax, Failures,
        Names[MachineIndex] + ': д╕алог не перевищу╓ 16 елемент╕в');
      if (MachineIndex = 2) and (Step = isHardware) then
      begin
        DialogExpect(DialogContains(Dlg, 'Процесор: не оц╕нено'), Failures,
          'без зв╕ту процесор показу╓ться як не оц╕нений');
        DialogExpect(DialogContains(Dlg, 'Пам''ять: не оц╕нено'), Failures,
          'без зв╕ту пам''ять показу╓ться як не оц╕нена');
        DialogExpect(DialogContains(Dlg, 'Прошивка: не оц╕нено'), Failures,
          'без зв╕ту прошивка показу╓ться як не оц╕нена');
        DialogExpect(DialogContains(Dlg, 'Схема та джерело: не оц╕нено'), Failures,
          'без зв╕ту схема та джерело лишаються не оц╕неними');
        DialogExpect(not DialogContains(Dlg, 'Synthetic'), Failures,
          'без зв╕ту д╕алог не показу╓ характеристики ╕ншо╖ машини');
      end;
      if not InstallerStepAllowsNext(Step, Machines[MachineIndex], Evidence) then
      begin
        DialogExpect(InstallerNextBlockReason(Step, Machines[MachineIndex], Evidence) <> '',
          Failures, Names[MachineIndex] + ': недоступне "Дал╕" ма╓ причину');
        if Step <> isSummary then
          DialogExpect(DialogHasDisabledReason(Dlg),
            Failures, Names[MachineIndex] + ': причина вимкнення видима в д╕алоз╕');
      end;
    end;
  end;

  EvidenceForSnapshot(Machines[1], Evidence);
  InstallerInit(State, Evidence);
  DialogExpect(InstallerHandleCommand(State, icNext), Failures,
    'св╕жий зв╕т переводить на крок проф╕лю');
  DialogExpect(State.Current = isProfile, Failures,
    'п╕сля зв╕ту без проф╕лю поточним ╓ крок проф╕лю');
  DialogExpect(not InstallerCommandEnabled(State, icNext), Failures,
    'без проф╕лю "Дал╕" вимкнено');
  DialogExpect(not InstallerHandleCommand(State, icNext), Failures,
    'без проф╕лю перех╕д до ц╕л╕/згоди в╕дхиля╓ться');
  DialogExpect(State.Current = isProfile, Failures,
    'без проф╕лю модель лиша╓ться на кроц╕ проф╕лю');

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
  DialogExpect(Pages = 3, Failures, 'довгий список диск╕в д╕литься на три стор╕нки');
  InstallerBuildStep(Dlg, isHardware, Snapshot, Evidence, 2);
  DialogExpect(DialogContains(Dlg, 'Стор╕нка 3 ╕з 3'), Failures,
    'д╕алог показу╓ номер поточно╖ стор╕нки диск╕в');
  InstallerBuildStep(Dlg, isTarget, Snapshot, Evidence, 2);
  for MachineIndex := 0 to Dlg.Count - 1 do
    if Dlg.Ctl[MachineIndex].Kind = ckList then
    begin
      Dlg.Focus := MachineIndex;
      Dlg.Ctl[MachineIndex].Sel := 0;
      Break;
    end;
  DialogExpect(InstallerDialogSelectedDiskIndex(Dlg, 2) = 28, Failures,
    'виб╕р з╕ стор╕нки поверта╓ абсолютний ╕ндекс диска');
  for MachineIndex := 0 to Dlg.Count - 1 do
    if Dlg.Ctl[MachineIndex].Kind = ckButton then
    begin
      Dlg.Focus := MachineIndex;
      Break;
    end;
  DialogExpect((Dlg.Focus >= 0) and
    (Dlg.Ctl[Dlg.Focus].Kind = ckButton), Failures,
    'фокус п╕сля вибору диска ма╓ перейти на кнопку');
  DialogExpect(InstallerDialogSelectedDiskIndex(Dlg, 2) = 28, Failures,
    'виб╕р диска лиша╓ться доступним п╕сля переходу фокусу на кнопку');
  Snapshot := Machines[0];
  Snapshot.SelectedDiskIndex := -1;
  EvidenceForSnapshot(Snapshot, Evidence);
  InstallerBuildStep(Dlg, isTarget, Snapshot, Evidence);
  DialogExpect(InstallerDialogSelectedDiskIndex(Dlg, 0) = -1, Failures,
    'ц╕ль не обира╓ться автоматично до д╕╖ користувача');
  DialogExpect(not InstallerStepAllowsNext(isTarget, Snapshot, Evidence), Failures,
    'без явного вибору ц╕л╕ перех╕д вимкнено');

  EvidenceForSnapshot(Machines[0], Evidence);
  Evidence.SelectedDiskIndex := 1;
  InstallerBuildStep(Dlg, isTarget, Machines[0], Evidence);
  DialogExpect(not InstallerStepAllowsNext(isTarget, Machines[0], Evidence),
    Failures, 'старий доказ не дозволя╓ перейти до ц╕л╕ з ╕ншим ╕ндексом');
  DialogExpect(InstallerNextBlockReason(isTarget, Machines[0], Evidence) <> '',
    Failures, 'зам╕на ╕ндексу ма╓ пояснену причину блокування');
  DialogExpect(DialogHasDisabledReason(Dlg), Failures,
    'старий доказ не в╕добража╓ться як п╕дтвердження ╕ншо╖ ц╕л╕');

  EvidenceForSnapshot(Machines[3], Evidence);
  DialogExpect(not HwSelectedDiskAvailable(Machines[3]), Failures,
    'диск ╕з нев╕дпов╕дною ╕дентичн╕стю не може бути ц╕ллю');
  DialogExpect(not InstallerStepAllowsNext(isTarget, Machines[3], Evidence), Failures,
    'нев╕дпов╕дн╕сть ц╕л╕ блоку╓ перех╕д до розм╕тки');
  DialogExpect(InstallerNextBlockReason(isTarget, Machines[3], Evidence) <> '',
    Failures, 'причина нев╕дпов╕дност╕ диска показу╓ться явно');

  EvidenceForSnapshot(Machines[0], Evidence);
  Evidence.SelectedDiskIndex := 1;
  DialogExpect(not InstallerStepAllowsNext(isTarget, Machines[0], Evidence), Failures,
    'evidence ╕ншого диска не може п╕дтвердити поточну ц╕ль');
  DialogExpect(InstallerNextBlockReason(isTarget, Machines[0], Evidence) <> '',
    Failures, 'нев╕дпов╕дн╕сть ╕ндексу evidence ма╓ пояснення');

  Snapshot := Machines[0];
  Snapshot.Disks[0].IdentityEvaluated := False;
  EvidenceForSnapshot(Snapshot, Evidence);
  DialogExpect(not InstallerStepAllowsNext(isTarget, Snapshot, Evidence), Failures,
    'нев╕дома ╕дентичн╕сть не може вважатися pass');
  DialogExpect(InstallerNextBlockReason(isTarget, Snapshot, Evidence) <> '',
    Failures, 'нев╕дома ╕дентичн╕сть ма╓ окрему причину блокування');
  InstallerBuildStep(Dlg, isTarget, Snapshot, Evidence);
  DialogExpect(DialogHasDisabledReason(Dlg), Failures,
    'перех╕д ╕з нев╕домою ╕дентичн╕стю явно вимкнений');
  DialogExpect(not Snapshot.Disks[0].IdentityEvaluated, Failures,
    'нев╕домий стан зн╕мка лиша╓ться "не оц╕нено", а не pass');

  EvidenceForSnapshot(Machines[0], Evidence);
  Evidence.SelectedDiskIndex := 1;
  DialogExpect(not InstallerStepAllowsNext(isTarget, Machines[0], Evidence), Failures,
    'evidence ╕ншого диска в╕дхиля╓ться для поточно╖ ц╕л╕');

  InstallerBuildStep(Dlg, isSummary, Machines[0], Evidence);
  DialogExpect(Dlg.CancelCmd = InstCmdBack, Failures,
    'Esc на п╕дсумку поверта╓ назад');
  DialogExpect((Dlg.Focus >= 0) and
    (Dlg.Ctl[Dlg.Focus].Cmd = InstCmdBack), Failures,
    'фокус п╕дсумку сто╖ть на безпечн╕й команд╕ "Назад"');
  for MachineIndex := 0 to Dlg.Count - 1 do
    DialogExpect(Dlg.Ctl[MachineIndex].Cmd <> InstCmdCancel, Failures,
      'на п╕дсумку нема╓ нечинно╖ команди "Скасувати"');

  { Backend metadata must be bound to this exact report and profile. }
  EvidenceForSnapshot(Machines[0], Evidence);
  Evidence.ReportId := 'fixture-other-report';
  DialogExpect(not InstallerStepAllowsNext(isHardware, Machines[0], Evidence), Failures,
    'чужий report ID не дозволя╓ в╕дкрити крок проф╕лю');
  DialogExpect(Pos('╕ншому зв╕ту', InstallerNextBlockReason(
    isHardware, Machines[0], Evidence)) > 0, Failures,
    'нев╕дпов╕дн╕сть report ID ма╓ пояснену причину');
  InstallerBuildStep(Dlg, isHardware, Machines[0], Evidence);
  DialogExpect(DialogHasDisabledReason(Dlg), Failures,
    'нев╕дпов╕дн╕сть report ID видно в д╕алоз╕');

  EvidenceForSnapshot(Machines[0], Evidence);
  Evidence.ReportSchemaVersion := 'fixture-other-schema';
  DialogExpect(not InstallerStepAllowsNext(isHardware, Machines[0], Evidence), Failures,
    'чужа верс╕я схеми не дозволя╓ перейти до проф╕лю');
  DialogExpect(Pos('верс╕╖ схеми', InstallerNextBlockReason(
    isHardware, Machines[0], Evidence)) > 0, Failures,
    'нев╕дпов╕дн╕сть schema version ма╓ пояснену причину');

  EvidenceForSnapshot(Machines[0], Evidence);
  Evidence.ProfileSlug := 'fixture/other-profile';
  DialogExpect(not InstallerStepAllowsNext(isProfile, Machines[0], Evidence), Failures,
    'backend evidence ╕ншого проф╕лю не дозволя╓ перейти до ц╕л╕');
  DialogExpect(Pos('╕ншому апаратному проф╕лю', InstallerNextBlockReason(
    isProfile, Machines[0], Evidence)) > 0, Failures,
    'нев╕дпов╕дн╕сть profile slug ма╓ пояснену причину');
  InstallerBuildStep(Dlg, isProfile, Machines[0], Evidence);
  DialogExpect(DialogHasDisabledReason(Dlg), Failures,
    'нев╕дпов╕дн╕сть profile slug видно в д╕алоз╕');

  Provider := TStaticHwProvider.Create(Machines[0]);
  try
    Snapshot := Provider.Snapshot;
    DialogExpect(Snapshot.Report = hrsFresh, Failures,
      'абстрактний provider поверта╓ готовий зн╕мок без файлового читання');
    DialogExpect(Snapshot.ReportId = Machines[0].ReportId, Failures,
      'provider збер╕га╓ report ID');
  finally
    Provider.Free;
  end;

  Result := Failures = '';
end;

end.
