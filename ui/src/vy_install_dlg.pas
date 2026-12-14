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

function InstallerStepAllowsNext(Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence): Boolean;
begin
  Result := False;
  case Step of
    isHardware:
      { Без свіжого звіту далі немає з чого будувати. }
      Result := HwAllowsProfile(Hw);
    isProfile:
      { Без профілю з доказами далі не можна. }
      Result := Ev.ProfileSelected and (Ev.ProfileState = ipsValidated);
    isTargetPreview:
      Result := HwUsableDiskCount(Hw) > 0;
    isPartitionPreview:
      Result := Ev.PlanPreviewAvailable;
    isConsentPreview:
      Result := Ev.PlanPreviewAvailable and Ev.ProfileSelected;
    isSummary:
      Result := False;  { останній крок: далі немає куди }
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
        Result := HwBlockReason(Hw);
        if Result = '' then
          Result := 'Звіт про обладнання не прийнято.';
      end;
    isProfile:
      if not Ev.ProfileSelected then
        Result := 'Профіль не обрано — лише попередній перегляд.'
      else
        Result := 'Профіль без доказів — лише попередній перегляд.';
    isTargetPreview:
      Result := 'Немає придатного диска: усі знімні або не збігається ідентичність.';
    isPartitionPreview:
      Result := 'Плану розмітки ще немає.';
    isConsentPreview:
      Result := 'Немає плану або профілю для згоди.';
    isSummary:
      Result := 'Це останній крок.';
  end;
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
begin
  canNext := InstallerStepAllowsNext(Step, Hw, Ev);

  if Step <> isHardware then
    DlgButton(Dlg, 4, 118, 22, 'Назад', InstCmdBack, False);

  { Кнопка «Далі» є завжди, але без доказу вона не є типовою:
    Enter її не натисне. }
  if Step <> isSummary then
    DlgButton(Dlg, 30, 118, 22, 'Далі', InstCmdNext, canNext);

  DlgButton(Dlg, 56, 118, 26, 'Скасувати', InstCmdCancel, not canNext);

  { Фокус — на «Скасувати»: безпечне значення за замовчуванням. }
  Dlg.CancelCmd := InstCmdCancel;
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
      if Hw.Disks[i].IdentityMatched then
        DlgListAdd(Dlg, Result - 1, Hw.Disks[i].Name + '  ' + Hw.Disks[i].Model)
      else
        DlgListAdd(Dlg, Result - 1, Hw.Disks[i].Name + '  (ідентичність не збігається)');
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
  const Ev: TInstallerEvidence): LongInt;
var
  s: string;
begin
  Result := 0;
  case Step of
    isTargetPreview: s := 'Ціль (диск)';
    isPartitionPreview: s := 'Розмітка — перегляд';
    isConsentPreview: s := 'Згода — перегляд';
    isSummary: s := 'Підсумок';
  else
    s := 'Крок';
  end;
  DlgLabel(Dlg, 4, 4, s);
  Inc(Result);
  DlgLabel(Dlg, 4, 20, 'План: ' + BoolToStr(Ev.PlanPreviewAvailable, 'є', 'немає'));
  Inc(Result);
  DlgLabel(Dlg, 4, 32, 'Журнал: ' + BoolToStr(Ev.JournalAvailable, 'доступний', 'недоступний'));
  Inc(Result);
  DlgLabel(Dlg, 4, 48, 'Запис на диск не виконується: це перегляд.');
  Inc(Result);
end;

function InstallerBuildStep(var Dlg: TDialog; Step: TInstallerStep;
  const Hw: THwSnapshot; const Ev: TInstallerEvidence): LongInt;
begin
  DlgInit(Dlg);
  case Step of
    isHardware:         Result := BuildHardware(Dlg, Hw);
    isProfile:          Result := BuildProfile(Dlg, Hw, Ev);
    isTargetPreview,
    isPartitionPreview,
    isConsentPreview,
    isSummary:          Result := BuildSimple(Dlg, Step, Ev);
  end;
  AddButtons(Dlg, Step, Hw, Ev);
  Inc(Result, 3);
end;

end.
