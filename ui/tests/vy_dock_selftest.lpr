{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест DockApply: як╕ значення налаштувань доку приймаються.

  DockApply - ╓дина функц╕я модуля, ╕ саме вона вир╕шу╓, чи зм╕ниться
  повед╕нка доку. Помилка тут не пада╓: вона просто лиша╓ стар╕
  налаштування, ╕ людина бачить, що перемикач не д╕╓.

  Запуск: vy_dock_selftest --selftest }

program vy_dock_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_dock;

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
  Check('прийнято 1 ╕ 0', (DockShow = 1) and (DockInfo = 0),
    Format('%d/%d', [DockShow, DockInfo]));
  Check('нуль у Layout вимика╓ показ', not DockLayoutShow);

  Reset;
  DockApply(0, 1, 1);
  Check('прийнято 0 ╕ 1', (DockShow = 0) and (DockInfo = 1),
    Format('%d/%d', [DockShow, DockInfo]));
  Check('ненульовий Layout вмика╓ показ', DockLayoutShow);
end;

procedure TestRejects;
begin
  { Хибн╕ значення не мають м╕няти поточн╕: краще лишити як було, н╕ж
    поставити не╕снуючий режим. }
  Reset;
  DockApply(-1, -1, 1);
  Check('в╕д''╓мн╕ не прийнято',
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
  { Layout застосову╓ться завжди: в╕н не ма╓ "хибного" значення, нуль -
    це теж наказ вимкнути. }
  Reset;
  DockApply(-1, -1, 0);
  Check('Layout д╕╓ нав╕ть коли ╕нш╕ в╕дхилено', not DockLayoutShow);

  Reset;
  DockApply(99, 99, 7);
  Check('ненульовий Layout д╕╓', DockLayoutShow);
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
    WriteLn('usage: vy_dock_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_dock: самотест DockApply');
  TestAccepts;
  TestRejects;
  TestLayoutAlwaysApplied;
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
