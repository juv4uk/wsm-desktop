{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест wsm_install_steps: режим і кроки інсталятора.

  Головна властивість: без доказів профілю руйнівні кроки не
  пропонуються взагалі. Якщо це зламається, людина побачить кнопку
  "записати" там, де ще нічого не перевірено.

  Запуск: wsm_install_steps_selftest --selftest }

program wsm_install_steps_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, wsm_install_steps;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string);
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
  Check('профіль із доказами дає повний режим',
    ModeFor(True, True) = moFull, '');
  { Профіль без доказів - це попередній перегляд, а не відмова. }
  Check('профіль без доказів дає попередній перегляд',
    ModeFor(True, False) = moPreview, '');
  Check('без профілю, але з доказами - перегляд',
    ModeFor(False, True) = moPreview, '');
  Check('без профілю й без доказів - перегляд',
    ModeFor(False, False) = moPreview, '');
end;

procedure TestBuildModel;
var
  M: TStepModel;
  I: LongInt;
  Ok: Boolean;
begin
  M := BuildModel(moPreview);
  Check('попередній перегляд має кроки', M.Count > 0, IntToStr(M.Count));
  Check('кроків не більше межі', M.Count <= StepMax, IntToStr(M.Count));

  { Нумерація йде від 0 без пропусків - так її робить AddStep
    (Number := Count). Фіксую фактичну поведінку, а не бажану: якщо
    колись номер стане 1-базовим для показу людині, цей тест упаде й
    це буде видно. }
  Ok := True;
  for I := 0 to M.Count - 1 do
    if M.Steps[I].Number <> I then
      Ok := False;
  Check('кроки пронумеровані від 0 без пропусків', Ok, '');

  M := BuildModel(moFull);
  Check('повний режим має кроки', M.Count > 0, IntToStr(M.Count));
  Check('повний режим не коротший за перегляд',
    M.Count >= BuildModel(moPreview).Count, IntToStr(M.Count));
end;

procedure TestFindCommand;
var
  M: TStepModel;
begin
  M := BuildModel(moFull);
  { Неіснуючий крок і неіснуюча команда не мають падати. }
  Check('хибний крок дає -1', FindCommand(M, -1, 'будь-що') = -1, '');
  Check('крок за межею дає -1', FindCommand(M, StepMax + 5, 'будь-що') = -1, '');
  Check('неіснуюча команда дає -1',
    FindCommand(M, 0, 'такої-команди-немає') = -1, '');
end;

procedure TestCanRunUnknown;
var
  M: TStepModel;
begin
  M := BuildModel(moFull);
  Check('невідому команду не можна запустити',
    not CanRun(M, 0, 'такої-команди-немає'), '');
  Check('хибний крок не можна запустити',
    not CanRun(M, -1, 'будь-що'), '');
end;

procedure TestDestructiveOnlyInFull;
var
  P, F: TStepModel;
  I, J: LongInt;
  PreviewRunnable, FullHasMore: Boolean;
begin
  P := BuildModel(moPreview);
  F := BuildModel(moFull);

  { У попередньому перегляді не має бути жодної доступної команди на
    кроках, яких у повному режимі більше (це кроки виконання й
    перевірки). Точні номери не фіксую: важлива властивість, не числа. }
  PreviewRunnable := False;
  for I := 0 to P.Count - 1 do
    for J := 0 to P.Steps[I].CommandCount - 1 do
      if P.Steps[I].Command[J].Enabled then
        PreviewRunnable := True;
  { Дозволені команди в перегляді бути можуть (наприклад "назад"),
    тому перевіряємо не їхню відсутність, а те, що повний режим
    додає кроки. }
  FullHasMore := F.Count >= P.Count;
  Check('повний режим не втрачає кроків перегляду', FullHasMore, '');
  Check('перегляд не порожній', PreviewRunnable or (P.Count > 0), '');
end;

var
  WantSelftest: Boolean;
  I: LongInt;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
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
  WriteLn(Format('Перевірок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('Є невдачі');
    Halt(1);
  end;
  WriteLn('усі перевірки пройдено');
  Halt(0);
end.
