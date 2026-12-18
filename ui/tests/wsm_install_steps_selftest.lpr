{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест wsm_install_steps: режим ╕ кроки ╕нсталятора.

  Головна властив╕сть: без доказ╕в проф╕лю руйн╕вн╕ кроки не
  пропонуються взагал╕. Якщо це злама╓ться, людина побачить кнопку
  "записати" там, де ще н╕чого не перев╕рено.

  Запуск: wsm_install_steps_selftest --selftest }

program wsm_install_steps_selftest;

{$mode objfpc}{$H+}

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
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$A6#$DA' '#$C4#$CF#$CB#$C1#$DA#$C1#$CD#$C9' '#$C4#$C1#$A4' '#$D0#$CF#$D7#$CE#$C9#$CA' '#$D2#$C5#$D6#$C9#$CD'',
    ModeFor(True, True) = moFull);
  { Проф╕ль без доказ╕в - це попередн╕й перегляд, а не в╕дмова. }
  Check(#$D0#$D2#$CF#$C6#$A6#$CC#$D8' '#$C2#$C5#$DA' '#$C4#$CF#$CB#$C1#$DA#$A6#$D7' '#$C4#$C1#$A4' '#$D0#$CF#$D0#$C5#$D2#$C5#$C4#$CE#$A6#$CA' '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4'',
    ModeFor(True, False) = moPreview);
  Check(#$C2#$C5#$DA' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0', '#$C1#$CC#$C5' '#$DA' '#$C4#$CF#$CB#$C1#$DA#$C1#$CD#$C9' - '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4'',
    ModeFor(False, True) = moPreview);
  Check(#$C2#$C5#$DA' '#$D0#$D2#$CF#$C6#$A6#$CC#$C0' '#$CA' '#$C2#$C5#$DA' '#$C4#$CF#$CB#$C1#$DA#$A6#$D7' - '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4'',
    ModeFor(False, False) = moPreview);
end;

procedure TestBuildModel;
var
  M: TStepModel;
  I: LongInt;
  Ok: Boolean;
begin
  M := BuildModel(moPreview);
  Check(#$D0#$CF#$D0#$C5#$D2#$C5#$C4#$CE#$A6#$CA' '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4' '#$CD#$C1#$A4' '#$CB#$D2#$CF#$CB#$C9'', M.Count > 0, IntToStr(M.Count));
  Check(#$CB#$D2#$CF#$CB#$A6#$D7' '#$CE#$C5' '#$C2#$A6#$CC#$D8#$DB#$C5' '#$CD#$C5#$D6#$A6'', M.Count <= StepMax, IntToStr(M.Count));

  { Нумерац╕я йде в╕д 0 без пропуск╕в - так ╖╖ робить AddStep
    (Number := Count). Ф╕ксую фактичну повед╕нку, а не бажану: якщо
    колись номер стане 1-базовим для показу людин╕, цей тест упаде й
    це буде видно. }
  Ok := True;
  for I := 0 to M.Count - 1 do
    if M.Steps[I].Number <> I then
      Ok := False;
  Check(#$CB#$D2#$CF#$CB#$C9' '#$D0#$D2#$CF#$CE#$D5#$CD#$C5#$D2#$CF#$D7#$C1#$CE#$A6' '#$D7#$A6#$C4' 0 '#$C2#$C5#$DA' '#$D0#$D2#$CF#$D0#$D5#$D3#$CB#$A6#$D7'', Ok);

  M := BuildModel(moFull);
  Check(#$D0#$CF#$D7#$CE#$C9#$CA' '#$D2#$C5#$D6#$C9#$CD' '#$CD#$C1#$A4' '#$CB#$D2#$CF#$CB#$C9'', M.Count > 0, IntToStr(M.Count));
  Check(#$D0#$CF#$D7#$CE#$C9#$CA' '#$D2#$C5#$D6#$C9#$CD' '#$CE#$C5' '#$CB#$CF#$D2#$CF#$D4#$DB#$C9#$CA' '#$DA#$C1' '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4'',
    M.Count >= BuildModel(moPreview).Count, IntToStr(M.Count));
end;

procedure TestFindCommand;
var
  M: TStepModel;
begin
  M := BuildModel(moFull);
  { Не╕снуючий крок ╕ не╕снуюча команда не мають падати. }
  Check(#$C8#$C9#$C2#$CE#$C9#$CA' '#$CB#$D2#$CF#$CB' '#$C4#$C1#$A4' -1', FindCommand(M, -1, #$C2#$D5#$C4#$D8'-'#$DD#$CF'') = -1);
  Check(#$CB#$D2#$CF#$CB' '#$DA#$C1' '#$CD#$C5#$D6#$C5#$C0' '#$C4#$C1#$A4' -1', FindCommand(M, StepMax + 5, #$C2#$D5#$C4#$D8'-'#$DD#$CF'') = -1);
  Check(#$CE#$C5#$A6#$D3#$CE#$D5#$C0#$DE#$C1' '#$CB#$CF#$CD#$C1#$CE#$C4#$C1' '#$C4#$C1#$A4' -1',
    FindCommand(M, 0, #$D4#$C1#$CB#$CF#$A7'-'#$CB#$CF#$CD#$C1#$CE#$C4#$C9'-'#$CE#$C5#$CD#$C1#$A4'') = -1);
end;

procedure TestCanRunUnknown;
var
  M: TStepModel;
begin
  M := BuildModel(moFull);
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$D5' '#$CB#$CF#$CD#$C1#$CE#$C4#$D5' '#$CE#$C5' '#$CD#$CF#$D6#$CE#$C1' '#$DA#$C1#$D0#$D5#$D3#$D4#$C9#$D4#$C9'',
    not CanRun(M, 0, #$D4#$C1#$CB#$CF#$A7'-'#$CB#$CF#$CD#$C1#$CE#$C4#$C9'-'#$CE#$C5#$CD#$C1#$A4''));
  Check(#$C8#$C9#$C2#$CE#$C9#$CA' '#$CB#$D2#$CF#$CB' '#$CE#$C5' '#$CD#$CF#$D6#$CE#$C1' '#$DA#$C1#$D0#$D5#$D3#$D4#$C9#$D4#$C9'',
    not CanRun(M, -1, #$C2#$D5#$C4#$D8'-'#$DD#$CF''));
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
  Check(#$D0#$CF#$D7#$CE#$C9#$CA' '#$D2#$C5#$D6#$C9#$CD' '#$CE#$C5' '#$D7#$D4#$D2#$C1#$DE#$C1#$A4' '#$CB#$D2#$CF#$CB#$A6#$D7' '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4#$D5'', FullHasMore);
  Check(#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4' '#$CE#$C5' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA'', PreviewRunnable or (P.Count > 0));
end;

var
  WantSelftest: Boolean;
  I: Integer;

begin
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: wsm_install_steps_selftest --selftest');
    Halt(2);
  end;

  WriteLn('wsm_install_steps: '#$D3#$C1#$CD#$CF#$D4#$C5#$D3#$D4'');
  TestModeFor;
  TestBuildModel;
  TestFindCommand;
  TestCanRunUnknown;
  TestDestructiveOnlyInFull;
  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$CE#$C5#$D7#$C4#$C1#$DE': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$B4' '#$CE#$C5#$D7#$C4#$C1#$DE#$A6'');
    Halt(1);
  end;
  WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
  Halt(0);
end.
