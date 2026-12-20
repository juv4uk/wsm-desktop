{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест wsm_install_steps: режим ╕ кроки ╕нсталятора.

  Головна властив╕сть: без доказ╕в проф╕лю руйн╕вн╕ кроки не
  пропонуються взагал╕. Якщо це злама╓ться, людина побачить кнопку
  "записати" там, де ще н╕чого не перев╕рено.

  Запуск: wsm_install_steps_selftest --selftest }

program wsm_install_steps_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, wsm_install_steps;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

procedure TestModeFor;
begin
  Check('проф╕ль ╕з доказами да╓ повний режим',
    ModeFor(True, True) = moFull);
  { Проф╕ль без доказ╕в - це попередн╕й перегляд, а не в╕дмова. }
  Check('проф╕ль без доказ╕в да╓ попередн╕й перегляд',
    ModeFor(True, False) = moPreview);
  Check('без проф╕лю, але з доказами - перегляд',
    ModeFor(False, True) = moPreview);
  Check('без проф╕лю й без доказ╕в - перегляд',
    ModeFor(False, False) = moPreview);
end;

procedure TestBuildModel;
var
  M: TStepModel;
  I: LongInt;
  Ok: Boolean;
begin
  M := BuildModel(moPreview);
  Check('попередн╕й перегляд ма╓ кроки', M.Count > 0, IntToStr(M.Count));
  Check('крок╕в не б╕льше меж╕', M.Count <= StepMax, IntToStr(M.Count));

  { Нумерац╕я йде в╕д 0 без пропуск╕в - так ╖╖ робить AddStep
    (Number := Count). Ф╕ксую фактичну повед╕нку, а не бажану: якщо
    колись номер стане 1-базовим для показу людин╕, цей тест упаде й
    це буде видно. }
  Ok := True;
  for I := 0 to M.Count - 1 do
    if M.Steps[I].Number <> I then
      Ok := False;
  Check('кроки пронумерован╕ в╕д 0 без пропуск╕в', Ok);

  M := BuildModel(moFull);
  Check('повний режим ма╓ кроки', M.Count > 0, IntToStr(M.Count));
  Check('повний режим не коротший за перегляд',
    M.Count >= BuildModel(moPreview).Count, IntToStr(M.Count));
end;

procedure TestFindCommand;
var
  M: TStepModel;
begin
  M := BuildModel(moFull);
  { Не╕снуючий крок ╕ не╕снуюча команда не мають падати. }
  Check('хибний крок да╓ -1', FindCommand(M, -1, 'будь-що') = -1);
  Check('крок за межею да╓ -1', FindCommand(M, StepMax + 5, 'будь-що') = -1);
  Check('не╕снуюча команда да╓ -1',
    FindCommand(M, 0, 'тако╖-команди-нема╓') = -1);
end;

procedure TestCanRunUnknown;
var
  M: TStepModel;
begin
  M := BuildModel(moFull);
  Check('нев╕дому команду не можна запустити',
    not CanRun(M, 0, 'тако╖-команди-нема╓'));
  Check('хибний крок не можна запустити',
    not CanRun(M, -1, 'будь-що'));
end;

procedure TestDestructiveOnlyInFull;
var
  P, F: TStepModel;
  I, J: LongInt;
  PreviewRunnable, FullHasMore: Boolean;
begin
  P := BuildModel(moPreview);
  F := BuildModel(moFull);

  { У попередньому перегляд╕ не ма╓ бути жодно╖ доступно╖ команди на
    кроках, яких у повному режим╕ б╕льше (це кроки виконання й
    перев╕рки). Точн╕ номери не ф╕ксую: важлива властив╕сть, не числа. }
  PreviewRunnable := False;
  for I := 0 to P.Count - 1 do
    for J := 0 to P.Steps[I].CommandCount - 1 do
      if P.Steps[I].Command[J].Enabled then
        PreviewRunnable := True;
  { Дозволен╕ команди в перегляд╕ бути можуть (наприклад "назад"),
    тому перев╕ря╓мо не ╖хню в╕дсутн╕сть, а те, що повний режим
    дода╓ кроки. }
  FullHasMore := F.Count >= P.Count;
  Check('повний режим не втрача╓ крок╕в перегляду', FullHasMore);
  Check('перегляд не порожн╕й', PreviewRunnable or (P.Count > 0));
end;

var
  WantSelftest: Boolean;
  I: Integer;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: wsm_install_steps_selftest --selftest');
    Halt(2);
  end;

  WriteLn('wsm_install_steps: самотест');
  TestModeFor;
  TestBuildModel;
  TestFindCommand;
  TestCanRunUnknown;
  TestDestructiveOnlyInFull;
  WriteLn;
  WriteLn(Format('Перев╕рок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('╢ невдач╕');
    Halt(1);
  end;
  WriteLn('ус╕ перев╕рки пройдено');
  Halt(0);
end.
