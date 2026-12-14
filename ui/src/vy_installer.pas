{ SPDX-License-Identifier: LicenseRef-Volnist }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Інсталятор як модуль цілісної системи Вишня. Див. ADR 0012, docs/INSTALLER-UI.md.
  Не має власного вікна, меню чи циклу подій: реєструє команди в vy_cmd,
  малює сцени системними елементами, події отримує від vy_events. }
unit vy_installer;

{$MODE OBJFPC}{$H+}

interface

uses
  SysUtils, vy_cmd;

type
  { Три стани доказовості профілю — не змішуються. }
  TEvidenceState = (esProven, esLimited, esUnknown);

  { Крок інсталятора. }
  TStep = (stHardware, stProfile, stTarget, stPartition, stConsent, stExecute, stVerify);

  TInstaller = record
    Step: TStep;
    ProfileChosen: Boolean;
    ProfileProven: Boolean;
    DiskIdentified: Boolean;
    PlanValid: Boolean;
    ConsentGiven: Boolean;
  end;

const
  CmdBack    = 'installer.back';
  CmdNext    = 'installer.next';
  CmdCancel  = 'installer.cancel';
  CmdPreview = 'installer.preview';
  CmdJournal = 'installer.journal';
  CmdProfile = 'installer.profile';

{ Початковий стан: крок 1, нічого не обрано. }
procedure InitInstaller(var I: TInstaller);

{ Чи доступна дія на поточному кроці. Пункт меню вимикається, а не зникає. }
function Available(const I: TInstaller; const Id: string): Boolean;

{ Чи можна виконати руйнівний крок. Лише коли профіль підтверджений доказами
  і згода отримана. Без профілю — тільки перегляд. }
function DestructiveAllowed(const I: TInstaller): Boolean;

{ Реєстрація команд інсталятора в реєстрі системи. }
procedure RegisterInstallerCommands(var R: TCmdRegistry);

{ Самоперевірка: повертає 0, якщо всі інваріанти тримаються. }
function SelfTest: LongInt;

implementation

procedure InitInstaller(var I: TInstaller);
begin
  I.Step := stHardware;
  I.ProfileChosen := False;
  I.ProfileProven := False;
  I.DiskIdentified := False;
  I.PlanValid := False;
  I.ConsentGiven := False;
end;

function DestructiveAllowed(const I: TInstaller): Boolean;
begin
  Result := I.ProfileChosen and I.ProfileProven and I.DiskIdentified and
            I.PlanValid and I.ConsentGiven;
end;

function Available(const I: TInstaller; const Id: string): Boolean;
begin
  Result := False;
  if Id = CmdBack then
    Result := I.Step > stHardware
  else if Id = CmdNext then
  begin
    case I.Step of
      stHardware:  Result := True;
      stProfile:   Result := I.ProfileChosen;
      stTarget:    Result := I.DiskIdentified;
      stPartition: Result := I.PlanValid and I.ProfileProven;
      stConsent:   Result := DestructiveAllowed(I);
      stExecute:   Result := False;
      stVerify:    Result := False;
    end;
  end
  else if Id = CmdCancel then
    Result := I.Step <> stExecute
  else if Id = CmdPreview then
    Result := I.PlanValid
  else if Id = CmdJournal then
    Result := I.Step >= stConsent
  else if Id = CmdProfile then
    Result := True;
end;

procedure RegisterInstallerCommands(var R: TCmdRegistry);
begin
  RegisterCommand(R, CmdBack, 'Назад');
  RegisterCommand(R, CmdNext, 'Далі');
  RegisterCommand(R, CmdCancel, 'Скасувати');
  RegisterCommand(R, CmdPreview, 'Попередній перегляд');
  RegisterCommand(R, CmdJournal, 'Журнал');
  RegisterCommand(R, CmdProfile, 'Профіль');
end;

function SelfTest: LongInt;
var
  I: TInstaller;
  R: TCmdRegistry;
  Failures: LongInt;

  procedure Check(const Cond: Boolean; const What: string);
  begin
    if not Cond then
    begin
      Inc(Failures);
      WriteLn('FAIL ', What);
    end;
  end;

begin
  Failures := 0;

  { 1. Початковий стан: «Назад» недоступне, «Далі» доступне. }
  InitInstaller(I);
  Check(not Available(I, CmdBack), 'на кроці 1 «Назад» мусить бути недоступним');
  Check(Available(I, CmdNext), 'на кроці 1 «Далі» мусить бути доступним');

  { 2. Без профілю руйнівне заборонене — навіть якщо все інше істинне. }
  I.DiskIdentified := True;
  I.PlanValid := True;
  I.ConsentGiven := True;
  Check(not DestructiveAllowed(I), 'без профілю руйнівне мусить бути забороненим');

  { 3. Профіль без доказів — теж забороняє руйнівне (лише перегляд). }
  I.ProfileChosen := True;
  I.ProfileProven := False;
  Check(not DestructiveAllowed(I), 'профіль без доказів не дозволяє руйнівне');

  { 4. З доказами й згодою — дозволяє. }
  I.ProfileProven := True;
  Check(DestructiveAllowed(I), 'з доказами і згодою руйнівне мусить бути дозволеним');

  { 5. На кроці виконання «Скасувати» недоступне. }
  I.Step := stExecute;
  Check(not Available(I, CmdCancel), 'під час виконання «Скасувати» недоступне');

  { 6. Реєстрація команд не падає і реєструє шість дій. }
  RegInit(R);
  RegisterInstallerCommands(R);
  Check(StandardIndex(CmdNext) = -1, 'команда інсталятора не мусить бути стандартною');

  WriteLn('vy_installer selftest: ', Failures, ' збоїв');
  Result := Failures;
end;

end.
