{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест DockApply: які значення налаштувань доку приймаються.

  DockApply - єдина функція модуля, і саме вона вирішує, чи зміниться
  поведінка доку. Помилка тут не падає: вона просто лишає старі
  налаштування, і людина бачить, що перемикач не діє.

  Запуск: vy_dock_selftest --selftest }

program vy_dock_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_dock;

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

procedure Reset;
begin
  DockShow := dockAlways;
  DockInfo := dockInfoDock;
  DockLayoutShow := True;
end;

procedure TestAccepts;
begin
  Reset;
  DockApply(1, 0, 0);
  Check('прийнято 1 і 0', (DockShow = 1) and (DockInfo = 0),
    Format('%d/%d', [DockShow, DockInfo]));
  Check('нуль у Layout вимикає показ', not DockLayoutShow, '');

  Reset;
  DockApply(0, 1, 1);
  Check('прийнято 0 і 1', (DockShow = 0) and (DockInfo = 1),
    Format('%d/%d', [DockShow, DockInfo]));
  Check('ненульовий Layout вмикає показ', DockLayoutShow, '');
end;

procedure TestRejects;
begin
  { Хибні значення не мають міняти поточні: краще лишити як було, ніж
    поставити неіснуючий режим. }
  Reset;
  DockApply(-1, -1, 1);
  Check('від''ємні не прийнято',
    (DockShow = dockAlways) and (DockInfo = dockInfoDock),
    Format('%d/%d', [DockShow, DockInfo]));

  Reset;
  DockApply(DockShowCount, DockInfoCount, 1);
  Check('за межею не прийнято',
    (DockShow = dockAlways) and (DockInfo = dockInfoDock),
    Format('%d/%d', [DockShow, DockInfo]));

  Reset;
  DockApply(100, 100, 1);
  Check('далеко за межею не прийнято',
    (DockShow = dockAlways) and (DockInfo = dockInfoDock),
    Format('%d/%d', [DockShow, DockInfo]));
end;

procedure TestLayoutAlwaysApplied;
begin
  { Layout застосовується завжди: він не має "хибного" значення, нуль -
    це теж наказ вимкнути. }
  Reset;
  DockApply(-1, -1, 0);
  Check('Layout діє навіть коли інші відхилено', not DockLayoutShow, '');

  Reset;
  DockApply(99, 99, 7);
  Check('ненульовий Layout діє', DockLayoutShow, '');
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
    WriteLn('usage: vy_dock_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_dock: самотест DockApply');
  TestAccepts;
  TestRejects;
  TestLayoutAlwaysApplied;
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
