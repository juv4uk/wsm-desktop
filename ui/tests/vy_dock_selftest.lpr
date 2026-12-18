{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест DockApply: як╕ значення налаштувань доку приймаються.

  DockApply - ╓дина функц╕я модуля, ╕ саме вона вир╕шу╓, чи зм╕ниться
  повед╕нка доку. Помилка тут не пада╓: вона просто лиша╓ стар╕
  налаштування, ╕ людина бачить, що перемикач не д╕╓.

  Запуск: vy_dock_selftest --selftest }

program vy_dock_selftest;

{$mode objfpc}{$H+}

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
  Check(#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF' 1 '#$A6' 0', (DockShow = 1) and (DockInfo = 0),
    Format('%d/%d', [DockShow, DockInfo]));
  Check(#$CE#$D5#$CC#$D8' '#$D5' Layout '#$D7#$C9#$CD#$C9#$CB#$C1#$A4' '#$D0#$CF#$CB#$C1#$DA'', not DockLayoutShow);

  Reset;
  DockApply(0, 1, 1);
  Check(#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF' 0 '#$A6' 1', (DockShow = 0) and (DockInfo = 1),
    Format('%d/%d', [DockShow, DockInfo]));
  Check(#$CE#$C5#$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CA' Layout '#$D7#$CD#$C9#$CB#$C1#$A4' '#$D0#$CF#$CB#$C1#$DA'', DockLayoutShow);
end;

procedure TestRejects;
begin
  { Хибн╕ значення не мають м╕няти поточн╕: краще лишити як було, н╕ж
    поставити не╕снуючий режим. }
  Reset;
  DockApply(-1, -1, 1);
  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$A6' '#$CE#$C5' '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF'',
    (DockShow = dockAlways) and (DockInfo = dockInfoDock),
    Format('%d/%d', [DockShow, DockInfo]));

  Reset;
  DockApply(DockShowCount, DockInfoCount, 1);
  Check(#$DA#$C1' '#$CD#$C5#$D6#$C5#$C0' '#$CE#$C5' '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF'',
    (DockShow = dockAlways) and (DockInfo = dockInfoDock),
    Format('%d/%d', [DockShow, DockInfo]));

  Reset;
  DockApply(100, 100, 1);
  Check(#$C4#$C1#$CC#$C5#$CB#$CF' '#$DA#$C1' '#$CD#$C5#$D6#$C5#$C0' '#$CE#$C5' '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF'',
    (DockShow = dockAlways) and (DockInfo = dockInfoDock),
    Format('%d/%d', [DockShow, DockInfo]));
end;

procedure TestLayoutAlwaysApplied;
begin
  { Layout застосову╓ться завжди: в╕н не ма╓ "хибного" значення, нуль -
    це теж наказ вимкнути. }
  Reset;
  DockApply(-1, -1, 0);
  Check('Layout '#$C4#$A6#$A4' '#$CE#$C1#$D7#$A6#$D4#$D8' '#$CB#$CF#$CC#$C9' '#$A6#$CE#$DB#$A6' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', not DockLayoutShow);

  Reset;
  DockApply(99, 99, 7);
  Check(#$CE#$C5#$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CA' Layout '#$C4#$A6#$A4'', DockLayoutShow);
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
    WriteLn('usage: vy_dock_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_dock: '#$D3#$C1#$CD#$CF#$D4#$C5#$D3#$D4' DockApply');
  TestAccepts;
  TestRejects;
  TestLayoutAlwaysApplied;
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
