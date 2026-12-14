{ SPDX-License-Identifier: LicenseRef-Volnist }
{ Самоперевірка моделі кроків інсталятора. Запуск: inst_selftest --selftest

  Кожен тест ловить конкретну регресію. Без виправлення він червоний,
  з виправленням зелений. Це не демонстрація інтерфейсу — це перевірка
  правила, яке легко зламати непомітно. }

program inst_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, inst_steps;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure Check(const aName: string; aCondition: Boolean;
  const aDetail: string = '');
begin
  Inc(Checks);
  if aCondition then
    WriteLn('  PASS  ', aName)
  else
  begin
    WriteLn('  FAIL  ', aName, '  ', aDetail);
    Inc(Failures);
  end;
end;

function MakeState(aStep: TStepId): TInstallerState;
begin
  Result.Step := aStep;
  Result.HasProfile := False;
  Result.ProfileHasEvidence := False;
  Result.EvidenceLevel := elNone;
  Result.ApplyInProgress := False;
  Result.PlanAvailable := False;
end;

var
  S: TInstallerState;
begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: inst_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Модель кроків ==');

  { Регресія 1: на першому кроці «Назад» не має бути.
    Якщо хтось прибере перевірку IsFirstStep — цей тест почервоніє. }
  S := MakeState(stWelcome);
  Check('перший крок: Назад недоступний', not (cmdBack in AvailableCommands(S)));
  Check('перший крок: причина названа',
    Pos('перший', UnavailableReason(S, cmdBack)) > 0);

  { Регресія 2: на останньому кроці «Далі» не має бути. }
  S := MakeState(stDone);
  Check('останній крок: Далі недоступне', not (cmdNext in AvailableCommands(S)));

  { Регресія 3: посеред кроку «Назад» і «Далі» доступні. }
  S := MakeState(stPartition);
  Check('середній крок: Назад доступний', cmdBack in AvailableCommands(S));
  Check('середній крок: Далі доступне', cmdNext in AvailableCommands(S));

  WriteLn('== Журнал ==');

  { Регресія 4: журнал доступний у будь-якому стані, включно з apply. }
  S := MakeState(stApply);
  S.ApplyInProgress := True;
  Check('журнал доступний під час застосування',
    cmdJournal in AvailableCommands(S));

  WriteLn('== Руйнівна фаза ==');

  { Регресія 5: без профілю застосування заборонене. }
  S := MakeState(stConsent);
  Check('без профілю: застосування заборонене', not MayApply(S));

  { Регресія 6: профіль без доказів не дає права застосовувати.
    Це головне правило: «без доказів — лише перегляд». }
  S := MakeState(stConsent);
  S.HasProfile := True;
  S.ProfileHasEvidence := False;
  Check('профіль без доказів: застосування заборонене', not MayApply(S));

  { Регресія 7: профіль із доказами на кроці згоди — можна. }
  S.HasProfile := True;
  S.ProfileHasEvidence := True;
  Check('профіль із доказами на кроці згоди: можна', MayApply(S));

  { Регресія 8: профіль із доказами, але до кроку згоди — не можна. }
  S := MakeState(stTarget);
  S.HasProfile := True;
  S.ProfileHasEvidence := True;
  Check('до кроку згоди: застосування заборонене', not MayApply(S));

  WriteLn('== Зупинка посеред запису ==');

  { Регресія 9: під час застосування «Скасувати» недоступне. }
  S := MakeState(stApply);
  S.ApplyInProgress := True;
  Check('під час застосування: Скасувати недоступне',
    not (cmdCancel in AvailableCommands(S)));
  Check('під час застосування: причина названа',
    Pos('запис', UnavailableReason(S, cmdCancel)) > 0);

  { Регресія 10: крок apply не дає «Далі» навіть без ApplyInProgress. }
  S := MakeState(stApply);
  Check('крок apply: Далі недоступне', not (cmdNext in AvailableCommands(S)));

  WriteLn('== Перегляд ==');

  { Регресія 11: перегляд лише коли є план. }
  S := MakeState(stPartition);
  Check('без плану: перегляд недоступний', not (cmdPreview in AvailableCommands(S)));
  S.PlanAvailable := True;
  Check('з планом: перегляд доступний', cmdPreview in AvailableCommands(S));

  WriteLn('== Порядок кроків ==');

  { Регресія 12: послідовність кроків не має дір. }
  Check('перший крок за порядком', IsFirstStep(stWelcome));
  Check('останній крок за порядком', IsLastStep(stDone));
  Check('крок apply іде після consent',
    StepIndex(stApply) > StepIndex(stConsent));

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
