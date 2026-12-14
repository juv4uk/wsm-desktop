{ SPDX-License-Identifier: LicenseRef-Volnist }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Інсталятор як модуль цілісної системи Вишня (ADR 0017).
  Модель окремо від малювання: тут кроки, доступність команд і причини.
  Вікна будує InstallerBuildStep у наявний TDialog; відкриває їх система.
  Нічого не пише на диск, не викликає зовнішніх команд, не парсить JSON. }
unit vy_install;

{$MODE OBJFPC}{$H+}

interface

uses
  SysUtils, vy_ctrl;

type
  { Кроки інсталятора. }
  TInstallStep = (isHardware, isProfile, isTarget, isPartition, isConsent, isSummary);

  { Стан доказовості. Не змішувати: невідоме не є «гаразд». }
  TProofState = (psProven, psLimited, psUnknown);

  { Команди меню інсталятора. }
  TInstallCmd = (icBack, icNext, icCancel, icPreview, icJournal, icProfile);

  { Знімок обладнання — дані, а не розбір. }
  THwSnapshot = record
    Present: Boolean;        { звіт wsm-hwcheck отримано }
    CpuName: string;
    MemMib: LongInt;
    DiskCount: LongInt;
    DiskNames: array[0..7] of string;
  end;

  { Уже перевірені Python-боком результати. FPC їх не обчислює. }
  TInstallerEvidence = record
    ProfilePresent: Boolean;
    ProfileName: string;
    Proof: TProofState;
    ProofNote: string;       { текст обмеження або причина «не оцінено» }
    DiskIdentityOk: Boolean;
    PlanValid: Boolean;
    ConsentGiven: Boolean;
    JournalPresent: Boolean;
  end;

  { Стан сесії інсталятора. }
  TInstaller = record
    Step: TInstallStep;
    Hw: THwSnapshot;
    Ev: TInstallerEvidence;
    Page: LongInt;           { сторінка переліку дисків }
  end;

  { Провайдер обладнання — як TFs у Командері: абстракція, тестована в пам'яті. }
  THwProvider = class
  public
    function Snapshot: THwSnapshot; virtual; abstract;
    function Evidence: TInstallerEvidence; virtual; abstract;
  end;

const
  PageSize = 8;              { рядків на сторінку; ліміт діалогу — 16 }

procedure InstallerInit(var I: TInstaller; Prov: THwProvider);
function Available(const I: TInstaller; Cmd: TInstallCmd): Boolean;
function DisabledReason(const I: TInstaller; Cmd: TInstallCmd): string;
function CanReachConsent(const I: TInstaller): Boolean;
procedure InstallerBuildStep(var D: TDialog; var I: TInstaller);
function SelfTest: LongInt;

implementation

procedure InstallerInit(var I: TInstaller; Prov: THwProvider);
begin
  I.Step := isHardware;
  I.Page := 0;
  I.Hw := Prov.Snapshot;
  I.Ev := Prov.Evidence;
end;

{ «Далі» доступне лише тоді, коли крок має доказ. }
function StepProven(const I: TInstaller): Boolean;
begin
  case I.Step of
    isHardware:  Result := I.Hw.Present;
    isProfile:   Result := I.Ev.ProfilePresent and (I.Ev.Proof = psProven);
    isTarget:    Result := I.Ev.DiskIdentityOk;
    isPartition: Result := I.Ev.PlanValid and (I.Ev.Proof = psProven);
    isConsent:   Result := I.Ev.ConsentGiven and (I.Ev.Proof = psProven)
                          and I.Ev.DiskIdentityOk and I.Ev.PlanValid;
    isSummary:   Result := False;
  else
    Result := False;
  end;
end;

function Available(const I: TInstaller; Cmd: TInstallCmd): Boolean;
begin
  case Cmd of
    icBack:    Result := I.Step <> isHardware;
    icNext:    Result := StepProven(I);
    icCancel:  Result := True;
    icPreview: Result := I.Ev.PlanValid;
    icJournal: Result := I.Ev.JournalPresent;
    icProfile: Result := True;
  else
    Result := False;
  end;
end;

{ Причина, чому пункт вимкнено. Порожній рядок — пункт доступний. }
function DisabledReason(const I: TInstaller; Cmd: TInstallCmd): string;
begin
  Result := '';
  if Available(I, Cmd) then Exit;
  case Cmd of
    icBack:
      Result := 'Це перший крок.';
    icNext:
      case I.Step of
        isHardware:
          Result := 'Немає звіту wsm-hwcheck.';
        isProfile:
          if not I.Ev.ProfilePresent then
            Result := 'Профіль обладнання не обрано.'
          else
            Result := 'Профіль без доказів: ' + I.Ev.ProofNote;
        isTarget:
          Result := 'Диск не збігається з ідентифікацією.';
        isPartition:
          Result := 'План розмітки не валідний.';
        isConsent:
          if not I.Ev.ConsentGiven then
            Result := 'Згоду не надано.'
          else
            Result := 'Бракує доказів профілю.';
        isSummary:
          Result := 'Це останній крок.';
      end;
    icPreview:
      Result := 'Немає плану для перегляду.';
    icJournal:
      Result := 'Журнал ще не створено.';
  end;
end;

{ Без підтвердженого профілю до «Згоди» дійти не можна. }
function CanReachConsent(const I: TInstaller): Boolean;
begin
  Result := I.Ev.ProfilePresent and (I.Ev.Proof = psProven)
            and I.Ev.DiskIdentityOk and I.Ev.PlanValid;
end;

{ Заповнює діалог для поточного кроку. Вікно відкриває система.
  Ліміти vy_ctrl: до 16 елементів, до 16 рядків списку по 47 байт. }
procedure InstallerBuildStep(var D: TDialog; var I: TInstaller);
var
  L, N: LongInt;
begin
  DlgInit(D);
  case I.Step of
    isHardware:
      begin
        DlgLabel(D, 0, 0, 'Обладнання');
        if I.Hw.Present then
        begin
          DlgLabel(D, 0, 2, 'Процесор: ' + I.Hw.CpuName);
          DlgLabel(D, 0, 3, 'Пам''ять: ' + IntToStr(I.Hw.MemMib) + ' МіБ');
          DlgLabel(D, 0, 4, 'Дисків: ' + IntToStr(I.Hw.DiskCount));
        end
        else
          DlgLabel(D, 0, 2, 'Звіту wsm-hwcheck немає — не оцінено.');
      end;
    isProfile:
      begin
        DlgLabel(D, 0, 0, 'Профіль обладнання');
        if not I.Ev.ProfilePresent then
          DlgLabel(D, 0, 2, 'Профіль не обрано.')
        else
        begin
          DlgLabel(D, 0, 2, I.Ev.ProfileName);
          case I.Ev.Proof of
            psProven:  DlgLabel(D, 0, 3, 'Підтверджено доказами.');
            psLimited: DlgLabel(D, 0, 3, 'Обмеження: ' + I.Ev.ProofNote);
            psUnknown: DlgLabel(D, 0, 3, 'Не оцінено.');
          end;
        end;
      end;
    isTarget:
      begin
        DlgLabel(D, 0, 0, 'Цільовий диск');
        L := DlgList(D, 0, 2, 40, PageSize);
        N := 0;
        while (N < PageSize) and (N < I.Hw.DiskCount) do
        begin
          DlgListAdd(D, L, I.Hw.DiskNames[N]);
          Inc(N);
        end;
      end;
    isPartition:
      begin
        DlgLabel(D, 0, 0, 'Розмітка — перегляд');
        DlgLabel(D, 0, 2, 'План не змінює диск. Запис — майбутня фаза.');
      end;
    isConsent:
      begin
        DlgLabel(D, 0, 0, 'Згода');
        if I.Ev.ConsentGiven then
          DlgLabel(D, 0, 2, 'Згоду надано.')
        else
          DlgLabel(D, 0, 2, 'Згоди немає.');
      end;
    isSummary:
      begin
        DlgLabel(D, 0, 0, 'Підсумок');
        DlgLabel(D, 0, 2, 'Запис на диск не виконувався.');
      end;
  end;
  { Безпечний фокус: «Скасувати» першим, «Далі» — лише коли є доказ. }
  DlgButton(D, 0, 11, 10, 'Скасувати', Ord(icCancel), True);
  if StepProven(I) then
    DlgButton(D, 12, 11, 10, 'Далі', Ord(icNext), False);
  if DisabledReason(I, icNext) <> '' then
    DlgLabel(D, 24, 11, DisabledReason(I, icNext));
end;

function SelfTest: LongInt;
var
  I: TInstaller;
  Failures: LongInt;

  procedure Check(const Cond: Boolean; const What: string);
  begin
    if not Cond then
    begin
      Inc(Failures);
      WriteLn('FAIL ', What);
    end;
  end;

  procedure Blank(var X: TInstaller);
  begin
    FillChar(X, SizeOf(X), 0);
    X.Step := isHardware;
  end;

begin
  Failures := 0;

  { 1. Без звіту «Далі» недоступне і причина названа. }
  Blank(I);
  Check(not Available(I, icNext), 'без звіту hw «Далі» мусить бути вимкненим');
  Check(DisabledReason(I, icNext) <> '', 'причина вимкнення мусить бути названа');

  { 2. Без профілю до «Згоди» не дійти. }
  I.Hw.Present := True;
  I.Hw.DiskCount := 1;
  I.Ev.DiskIdentityOk := True;
  I.Ev.PlanValid := True;
  I.Ev.ConsentGiven := True;
  Check(not CanReachConsent(I), 'без профілю «Згода» недосяжна');

  { 3. Профіль без доказів — теж не дійти. }
  I.Ev.ProfilePresent := True;
  I.Ev.Proof := psUnknown;
  Check(not CanReachConsent(I), 'профіль без доказів не дає «Згоди»');

  { 4. З доказами — можна. }
  I.Ev.Proof := psProven;
  Check(CanReachConsent(I), 'з доказами «Згода» досяжна');

  { 5. «Скасувати» доступне завжди, «Назад» — не на першому кроці. }
  Check(Available(I, icCancel), '«Скасувати» доступне завжди');
  I.Step := isHardware;
  Check(not Available(I, icBack), '«Назад» недоступне на першому кроці');

  { 6. Диск не збігається з ідентифікацією — «Далі» на кроці цілі вимкнене. }
  I.Step := isTarget;
  I.Ev.DiskIdentityOk := False;
  Check(not Available(I, icNext), 'невідповідний диск блокує «Далі»');

  WriteLn('vy_install selftest: ', Failures, ' збоїв');
  Result := Failures;
end;

end.
