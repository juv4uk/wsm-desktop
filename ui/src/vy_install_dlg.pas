{ SPDX-License-Identifier: LicenseRef-Volnist }
{ Побудова діалогу кроку інсталятора.

  Модуль лише ЗАПОВНЮЄ TDialog наявними засобами vy_ctrl. Вікно
  відкриває система через WmAddDialog; цей unit не малює, не має
  циклу подій і не вирішує, що безпечно.

  Обмеження vy_ctrl: до 16 елементів на діалог, до 16 рядків списку
  по 47 байт. Довші переліки дисків показуються сторінками.

  ADR 0017. }

unit vy_install_dlg;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, vy_ctrl, vy_install, vy_install_hw;

const
  { Команди інсталятора. Додатні — щоб не збігатися зі службовими
    значеннями TDialog. }
  InstCmdBack    = 100;
  InstCmdNext    = 101;
  InstCmdCancel  = 102;
  InstCmdPreview = 103;
  InstCmdJournal = 104;

  { Скільки рядків списку показуємо за раз. }
  InstPageRows = 14;

{ Заповнити діалог для кроку. Повертає кількість доданих елементів.
  Діалог мусить бути попередньо очищений DlgInit. }
function InstallerBuildStep(var Dlg: TDialog; Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence): LongInt;

{ Чи можна рухатися далі з цього кроку. Один предикат, щоб правило
  не розсипалося по коду. }
function InstallerStepAllowsNext(Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence): Boolean;

{ Причина, чому «Далі» вимкнено. Порожній рядок — можна. }
function InstallerNextBlockReason(Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence): string;

{ Скільки сторінок потрібно для переліку дисків. }
function InstallerDiskPageCount(const Hw: THwSnapshot): LongInt;

implementation

function InstallerProfileEvidenceReady(const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): Boolean;
begin
  Result := HwAllowsProfile(Hw)
    and Ev.ReportPresent and Ev.ReportFresh
    and Ev.ProfileSelected and (Ev.ProfileState = ipsValidated)
    and Ev.ProfileMatchesReport
    and Hw.ProfileHasEvidence and Hw.ProfileMatchesReport;
end;

function InstallerSelectedDiskUsable(const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): Boolean;
var
  Index: LongInt;
begin
  Index := Ev.SelectedDiskIndex;
  Result := Ev.TargetIdentityCaptured
    and (Index >= 0) and (Index < Length(Hw.Disks));
  if not Result then
    Exit;
  Result := Hw.Disks[Index].IdentityEvaluated
    and Hw.Disks[Index].IdentityMatched
    and (not Hw.Disks[Index].Removable);
end;

function InstallerStepAllowsNext(Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence): Boolean;
var
  ProfileReady, TargetReady: Boolean;
begin
  ProfileReady := InstallerProfileEvidenceReady(Hw, Ev);
  TargetReady := ProfileReady and InstallerSelectedDiskUsable(Hw, Ev);

  case Step of
    isHardware:
      Result := HwAllowsProfile(Hw) and Ev.ReportPresent and Ev.ReportFresh;
    isProfile:
      Result := ProfileReady;
    isTarget:
      Result := TargetReady;
    isPartition:
      Result := TargetReady and Ev.PlanPreviewAvailable
        and (Trim(Ev.PlanDigest) <> '');
    isConsent:
      Result := TargetReady and Ev.PlanPreviewAvailable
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
var
  Index: LongInt;
begin
  Result := '';
  if InstallerStepAllowsNext(Step, Hw, Ev) then
    Exit;

  if Step = isHardware then
  begin
    Result := HwBlockReason(Hw);
    if Result = '' then
      Result := 'Звіт не підтверджено як актуальний.';
    Exit;
  end;

  if not HwAllowsProfile(Hw) or (not Ev.ReportPresent) or (not Ev.ReportFresh) then
  begin
    if HwBlockReason(Hw) <> '' then
      Result := HwBlockReason(Hw)
    else
      Result := 'Немає свіжого звіту wsm-hwcheck.';
    Exit;
  end;

  if not Ev.ProfileSelected then
  begin
    Result := 'Апаратний профіль не обрано.';
    Exit;
  end;
  if not Hw.ProfileHasEvidence then
  begin
    Result := 'У профілі немає evidence.json; сумісність не оцінено.';
    Exit;
  end;
  if (Ev.ProfileState <> ipsValidated) then
  begin
    case Ev.ProfileState of
      ipsEvidenceMissing:
        Result := 'Evidence-пакет профілю відсутній.';
      ipsEvidenceInvalid:
        Result := 'Evidence-пакет профілю не пройшов перевірку.';
      ipsUnmatched:
        Result := 'Профіль не збігається з поточним звітом.';
      ipsAmbiguous:
        Result := 'Збіг профілю неоднозначний; автоматичний вибір заборонено.';
    else
      Result := 'Evidence-профіль не валідовано.';
    end;
    Exit;
  end;
  if (not Ev.ProfileMatchesReport) or (not Hw.ProfileMatchesReport) then
  begin
    Result := 'Профіль не збігається з поточним звітом обладнання.';
    Exit;
  end;

  if Step in [isTarget, isPartition, isConsent] then
  begin
    Index := Ev.SelectedDiskIndex;
    if (Index < 0) or (Index >= Length(Hw.Disks)) then
    begin
      Result := 'Цільовий диск не вибрано або його ідентичність не отримано.';
      Exit;
    end;
    if Hw.Disks[Index].Removable then
    begin
      Result := 'Знімний носій не може бути ціллю встановлення.';
      Exit;
    end;
    if not Hw.Disks[Index].IdentityEvaluated then
    begin
      Result := 'Ідентичність цільового диска не оцінено.';
      Exit;
    end;
    if not Hw.Disks[Index].IdentityMatched then
    begin
      Result := 'Ідентичність цільового диска не збігається з профілем.';
      Exit;
    end;
    if not Ev.TargetIdentityCaptured then
    begin
      Result := 'Ідентичність вибраного диска ще не зафіксована backend-ом.';
      Exit;
    end;
  end;

  if Step in [isPartition, isConsent] then
  begin
    if not Ev.PlanPreviewAvailable then
    begin
      Result := 'План розмітки ще не сформовано.';
      Exit;
    end;
    if Trim(Ev.PlanDigest) = '' then
    begin
      Result := 'Backend не передав digest плану.';
      Exit;
    end;
  end;

  if Step = isConsent then
  begin
    if Trim(Ev.ConsentStepPurpose) = '' then
    begin
      Result := 'Backend не передав призначення кроку згоди.';
      Exit;
    end;
    if Trim(Ev.ConsentStepDigest) = '' then
    begin
      Result := 'Backend не передав digest кроку згоди.';
      Exit;
    end;
  end;

  if Step = isSummary then
    Result := 'Це підсумковий крок.';
  if Result = '' then
    Result := 'Необхідний доказ відсутній або не оцінений.';
end;

function InstallerDiskPageCount(const Hw: THwSnapshot): LongInt;
begin
  if Length(Hw.Disks) = 0 then
    Exit(0);
  Result := (Length(Hw.Disks) + InstPageRows - 1) div InstPageRows;
end;

{ Спільний низ діалогу: кнопки. Фокус за замовчуванням — на
  «Скасувати», щоб випадкове Enter не рухало вперед. }
procedure AddButtons(var Dlg: TDialog; Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence);
var
  canNext: Boolean;
  BackButton, CancelButton: LongInt;
  Reason: string;
begin
  canNext := InstallerStepAllowsNext(Step, Hw, Ev);
  BackButton := -1;
  CancelButton := -1;

  if Step <> isHardware then
    BackButton := DlgButton(Dlg, 4, 118, 22, 'Назад', InstCmdBack, False);

  if Step <> isSummary then
  begin
    if canNext then
      DlgButton(Dlg, 30, 118, 22, 'Далі', InstCmdNext, False)
    else
    begin
      Reason := InstallerNextBlockReason(Step, Hw, Ev);
      DlgLabel(Dlg, 4, 100, Copy('Далі вимкнено: ' + Reason, 1, 63));
    end;
  end;

  DlgButton(Dlg, 56, 118, 26, 'Скасувати', InstCmdCancel, False);
  CancelButton := Dlg.Count - 1;
  Dlg.CancelCmd := InstCmdCancel;

  { Безпечний фокус не переходить на «Далі» автоматично. }
  if CancelButton >= 0 then
    Dlg.Focus := CancelButton
  else if BackButton >= 0 then
    Dlg.Focus := BackButton;
end;

function BuildHardware(var Dlg: TDialog; const Hw: THwSnapshot): LongInt;
var
  i, shown: LongInt;
begin
  Result := 0;
  DlgLabel(Dlg, 4, 4, 'Обладнання');
  Inc(Result);
  DlgLabel(Dlg, 4, 16, 'Процесор: ' + Hw.CpuModel);
  Inc(Result);
  DlgLabel(Dlg, 4, 28, Format('Пам''ять: %d МіБ', [Hw.MemoryMiB]));
  Inc(Result);
  DlgLabel(Dlg, 4, 40, 'Прошивка: ' + Hw.Firmware);
  Inc(Result);

  { Джерело доказу показуємо прямо: користувач має бачити, на чому
    стоїть рішення. }
  if Hw.Report = hrsFresh then
    DlgLabel(Dlg, 4, 56, 'Звіт: свіжий, ' + Hw.ReportId)
  else if Hw.Report = hrsStale then
    DlgLabel(Dlg, 4, 56, 'Звіт: застарілий')
  else
    DlgLabel(Dlg, 4, 56, 'Звіт: відсутній — обладнання не оцінено');
  Inc(Result);

  { Диски: не більше InstPageRows за раз. }
  shown := Length(Hw.Disks);
  if shown > InstPageRows then
    shown := InstPageRows;
  if shown > 0 then
  begin
    DlgList(Dlg, 4, 70, 120, shown);
    Inc(Result);
    for i := 0 to shown - 1 do
    begin
      if not Hw.Disks[i].IdentityEvaluated then
        DlgListAdd(Dlg, Result - 1, Copy(Hw.Disks[i].Name + '  (не оцінено)', 1, 47))
      else if not Hw.Disks[i].IdentityMatched then
        DlgListAdd(Dlg, Result - 1, Copy(Hw.Disks[i].Name + '  (не збігається)', 1, 47))
      else
        DlgListAdd(Dlg, Result - 1, Copy(Hw.Disks[i].Name + '  ' + Hw.Disks[i].Model, 1, 47));
    end;
    if Length(Hw.Disks) > InstPageRows then
    begin
      DlgLabel(Dlg, 4, 100, Format('Показано %d із %d — далі сторінками',
        [InstPageRows, Length(Hw.Disks)]));
      Inc(Result);
    end;
  end;
end;

function BuildProfile(var Dlg: TDialog; const Hw: THwSnapshot;
  const Ev: TInstallerEvidence): LongInt;
begin
  Result := 0;
  DlgLabel(Dlg, 4, 4, 'Профіль обладнання');
  Inc(Result);
  if not Ev.ProfileSelected then
    DlgLabel(Dlg, 4, 20, 'Не обрано — доступний лише попередній перегляд')
  else if not (Ev.ProfileState = ipsValidated) then
    DlgLabel(Dlg, 4, 20, 'Обрано без доказів — лише попередній перегляд')
  else
    DlgLabel(Dlg, 4, 20, 'Підтверджено доказами: ' + Ev.ProfileSlug);
  Inc(Result);
  if Length(Hw.KnownLimitations) > 0 then
  begin
    DlgLabel(Dlg, 4, 36, 'Відомі обмеження:');
    Inc(Result);
    DlgLabel(Dlg, 4, 48, Hw.KnownLimitations[0]);
    Inc(Result);
  end;
  if Length(Hw.NotAssessed) > 0 then
  begin
    DlgLabel(Dlg, 4, 64, 'Не оцінювалося:');
    Inc(Result);
    DlgLabel(Dlg, 4, 76, Hw.NotAssessed[0]);
    Inc(Result);
  end;
end;

function BuildSimple(var Dlg: TDialog; Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence): LongInt;
var
  Title, Detail: string;
begin
  Result := 0;
  case Step of
    isTarget: Title := 'Ціль (диск)';
    isPartition: Title := 'Розмітка — перегляд';
    isConsent: Title := 'Згода — перегляд';
    isSummary: Title := 'Підсумок';
  else
    Title := 'Крок';
  end;
  DlgLabel(Dlg, 4, 4, Title);
  Inc(Result);

  case Step of
    isTarget:
      begin
        if Ev.TargetIdentityCaptured then
          Detail := 'Ідентичність цілі зафіксовано backend-ом'
        else
          Detail := 'Ідентичність цілі не оцінено';
        DlgLabel(Dlg, 4, 20, Detail);
        Inc(Result);
        DlgLabel(Dlg, 4, 32, 'Профіль: ' + Ev.ProfileSlug);
        Inc(Result);
        if (Ev.SelectedDiskIndex >= 0) and
           (Ev.SelectedDiskIndex < Length(Hw.Disks)) then
          DlgLabel(Dlg, 4, 44, Copy(Hw.Disks[Ev.SelectedDiskIndex].Name, 1, 60))
        else
          DlgLabel(Dlg, 4, 44, 'Диск не вибрано');
        Inc(Result);
      end;
    isPartition:
      begin
        DlgLabel(Dlg, 4, 20, 'План: ' +
          BoolToStr(Ev.PlanPreviewAvailable, 'є', 'немає'));
        Inc(Result);
        DlgLabel(Dlg, 4, 32, 'Digest плану: ' + Copy(Ev.PlanDigest, 1, 47));
        Inc(Result);
        DlgLabel(Dlg, 4, 44, 'Запис на диск не виконується.');
        Inc(Result);
      end;
    isConsent:
      begin
        DlgLabel(Dlg, 4, 20, 'Digest плану: ' + Copy(Ev.PlanDigest, 1, 47));
        Inc(Result);
        DlgLabel(Dlg, 4, 32, 'Призначення: ' + Copy(Ev.ConsentStepPurpose, 1, 47));
        Inc(Result);
        DlgLabel(Dlg, 4, 44, 'Digest згоди: ' + Copy(Ev.ConsentStepDigest, 1, 47));
        Inc(Result);
      end;
    isSummary:
      begin
        DlgLabel(Dlg, 4, 20, 'Звіт: ' + Ev.ReportId);
        Inc(Result);
        DlgLabel(Dlg, 4, 32, 'Профіль: ' + Ev.ProfileSlug);
        Inc(Result);
        DlgLabel(Dlg, 4, 44, 'План лише для перегляду; APPLY відсутній.');
        Inc(Result);
      end;
  end;

  DlgLabel(Dlg, 4, 64, 'Журнал: ' +
    BoolToStr(Ev.JournalAvailable, 'доступний', 'недоступний'));
  Inc(Result);
end;

function InstallerBuildStep(var Dlg: TDialog; Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence): LongInt;
begin
  DlgInit(Dlg);
  case Step of
    isHardware:         Result := BuildHardware(Dlg, Hw);
    isProfile:          Result := BuildProfile(Dlg, Hw, Ev);
    isTarget,
    isPartition,
    isConsent,
    isSummary:          Result := BuildSimple(Dlg, Step, Hw, Ev);
  end;
  AddButtons(Dlg, Step, Hw, Ev);
  Result := Dlg.Count;
end;

end.
