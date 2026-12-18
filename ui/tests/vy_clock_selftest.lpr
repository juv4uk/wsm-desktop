{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_clock: формати часу, дата, пояс, хибн╕ входи.
  Модуль не зм╕ню╓ться - лише перев╕ря╓ться.

  Запуск: vy_clock_selftest --selftest }

program vy_clock_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_clock;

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

procedure TestFormat24;
begin
  Check('24h '#$CF#$D0#$A6#$D7#$CE#$CF#$DE#$A6'', ClockFormat(0, 5, clk24) = '00:05', ClockFormat(0, 5, clk24));
  Check('24h '#$D0#$CF#$CC#$D5#$C4#$C5#$CE#$D8'', ClockFormat(12, 0, clk24) = '12:00', ClockFormat(12, 0, clk24));
  Check('24h '#$D7#$C5#$DE#$A6#$D2'', ClockFormat(13, 30, clk24) = '13:30', ClockFormat(13, 30, clk24));
  Check('24h '#$CF#$D3#$D4#$C1#$CE#$CE#$D1' '#$C8#$D7#$C9#$CC#$C9#$CE#$C1'', ClockFormat(23, 59, clk24) = '23:59',
    ClockFormat(23, 59, clk24));
end;

procedure TestFormat12;
begin
  Check('12h '#$CF#$D0#$A6#$D7#$CE#$CF#$DE#$A6' '#$C3#$C5' 12 AM', ClockFormat(0, 5, clk12) = '12:05 AM',
    ClockFormat(0, 5, clk12));
  Check('12h '#$D2#$C1#$CE#$CF#$CB'', ClockFormat(1, 0, clk12) = '1:00 AM', ClockFormat(1, 0, clk12));
  Check('12h '#$D0#$CF#$CC#$D5#$C4#$C5#$CE#$D8' '#$C3#$C5' 12 PM', ClockFormat(12, 0, clk12) = '12:00 PM',
    ClockFormat(12, 0, clk12));
  Check('12h '#$D7#$C5#$DE#$A6#$D2'', ClockFormat(13, 30, clk12) = '1:30 PM', ClockFormat(13, 30, clk12));
  Check('12h '#$CF#$D3#$D4#$C1#$CE#$CE#$D1' '#$C7#$CF#$C4#$C9#$CE#$C1'', ClockFormat(23, 59, clk12) = '11:59 PM',
    ClockFormat(23, 59, clk12));
end;

procedure TestBadFormat;
begin
  { Хибний номер формату не ма╓ повертати текст, схожий на час. }
  Check(#$C8#$C9#$C2#$CE#$C9#$CA' '#$C6#$CF#$D2#$CD#$C1#$D4' '#$C4#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF'', ClockFormat(10, 0, 99) = '',
    ClockFormat(10, 0, 99));
  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C9#$CA' '#$C6#$CF#$D2#$CD#$C1#$D4' '#$C4#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF'', ClockFormat(10, 0, -1) = '',
    ClockFormat(10, 0, -1));
  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C1' '#$C7#$CF#$C4#$C9#$CE#$C1' '#$C4#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF'', ClockFormat(-1, 0, clk24) = '',
    ClockFormat(-1, 0, clk24));
  Check(#$C7#$CF#$C4#$C9#$CE#$C1' 24 '#$C4#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF'', ClockFormat(24, 0, clk24) = '',
    ClockFormat(24, 0, clk24));
  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C1' '#$C8#$D7#$C9#$CC#$C9#$CE#$C1' '#$C4#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF'', ClockFormat(10, -1, clk24) = '',
    ClockFormat(10, -1, clk24));
  Check(#$C8#$D7#$C9#$CC#$C9#$CE#$C1' 60 '#$C4#$C1#$A4' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF'', ClockFormat(10, 60, clk24) = '',
    ClockFormat(10, 60, clk24));
end;

procedure TestDate;
begin
  Check(#$C4#$C1#$D4#$C1' '#$DA' '#$C4#$CF#$D0#$CF#$D7#$CE#$C5#$CE#$CE#$D1#$CD' '#$CE#$D5#$CC#$D1#$CD#$C9'', ClockDateText(2026, 1, 5) = '2026-01-05',
    ClockDateText(2026, 1, 5));
  Check(#$D2#$A6#$CB' '#$CD#$C1#$A4' '#$DE#$CF#$D4#$C9#$D2#$C9' '#$C3#$C9#$C6#$D2#$C9'', ClockDateText(1, 1, 1) = '0001-01-01',
    ClockDateText(1, 1, 1));
  Check(#$D7#$C9#$D3#$CF#$CB#$CF#$D3#$CE#$A6' '#$D2#$CF#$CB#$C9' 2024 '#$A6' 2000 '#$D0#$D2#$C9#$CA#$CD#$C1#$C0#$D4#$D8#$D3#$D1'',
    (ClockDateText(2024, 2, 29) = '2024-02-29') and
    (ClockDateText(2000, 2, 29) = '2000-02-29'));
  Check(#$D3#$D4#$CF#$CC#$A6#$D4#$D4#$D1' 1900 '#$A6' 2100 '#$CE#$C5' '#$A4' '#$D7#$C9#$D3#$CF#$CB#$CF#$D3#$CE#$C9#$CD#$C9'',
    (ClockDateText(1900, 2, 29) = '') and
    (ClockDateText(2100, 2, 29) = ''));
  Check(#$CE#$C5#$D7#$C9#$D3#$CF#$CB#$CF#$D3#$CE#$C9#$CA' '#$CC#$C0#$D4#$C9#$CA' '#$CE#$C5' '#$CD#$C1#$A4' 29-'#$C7#$CF' '#$C4#$CE#$D1'',
    ClockDateText(2026, 2, 29) = '');
  Check(#$C4#$C5#$CE#$D8' '#$CE#$C5' '#$CD#$CF#$D6#$C5' '#$D7#$C9#$C8#$CF#$C4#$C9#$D4#$C9' '#$DA#$C1' '#$CD#$C5#$D6#$A6' '#$CD#$A6#$D3#$D1#$C3#$D1'',
    (ClockDateText(2026, 4, 31) = '') and
    (ClockDateText(2026, 1, 32) = '') and
    (ClockDateText(2026, 2, 0) = ''));
  Check(#$CE#$C5#$A6#$D3#$CE#$D5#$C0#$DE#$A6' '#$D2#$A6#$CB' '#$A6' '#$CD#$A6#$D3#$D1#$C3#$D8' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$C0#$D4#$D8#$D3#$D1'',
    (ClockDateText(0, 1, 1) = '') and
    (ClockDateText(10000, 1, 1) = '') and
    (ClockDateText(2026, 0, 1) = '') and
    (ClockDateText(2026, 13, 1) = ''));
end;

procedure TestZone;
begin
  Check(#$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CA' '#$DA#$D3#$D5#$D7' '#$C3#$C5' UTC', ClockZoneText(0) = 'UTC', ClockZoneText(0));
  Check('+2 '#$C7#$CF#$C4#$C9#$CE#$C9'', ClockZoneText(120) = 'UTC+2', ClockZoneText(120));
  Check('-3 '#$C7#$CF#$C4#$C9#$CE#$C9'', ClockZoneText(-180) = 'UTC-3', ClockZoneText(-180));
  Check('+1:30', ClockZoneText(90) = 'UTC+1:30', ClockZoneText(90));
  Check('-3:30', ClockZoneText(-210) = 'UTC-3:30', ClockZoneText(-210));
  Check('+5:45', ClockZoneText(345) = 'UTC+5:45', ClockZoneText(345));
end;

procedure TestApply;
var
  Before: LongInt;
begin
  Before := ClockFmt;
  Check(#$D7#$C9#$C2#$A6#$D2' 24h '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', ClockApply(clk24));
  Check(#$D7#$C9#$C2#$A6#$D2' 12h '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', ClockApply(clk12));
  Check(#$D0#$A6#$D3#$CC#$D1' '#$D7#$C9#$C2#$CF#$D2#$D5' '#$C6#$CF#$D2#$CD#$C1#$D4' '#$DA#$CD#$A6#$CE#$C9#$D7#$D3#$D1'', ClockFmt = clk12, IntToStr(ClockFmt));
  { Хибний номер не ма╓ зм╕нювати поточний формат. }
  Check(#$C8#$C9#$C2#$CE#$C9#$CA' '#$C6#$CF#$D2#$CD#$C1#$D4' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not ClockApply(99));
  Check(#$C8#$C9#$C2#$CE#$C9#$CA' '#$C6#$CF#$D2#$CD#$C1#$D4' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C9#$D7' '#$D3#$D4#$C1#$CE'', ClockFmt = clk12, IntToStr(ClockFmt));
  Check(#$D7#$C9#$CD#$CB#$CE#$C5#$CE#$CE#$D1' '#$C7#$CF#$C4#$C9#$CE#$CE#$C9#$CB#$C1' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'', ClockApply(clkOff));
  ClockApply(Before);
end;

procedure TestNowParts;
var
  Y, Mo, D, H, M, S, Off: LongInt;
begin
  ClockNowParts(Y, Mo, D, H, M, S, Off);
  Check(#$D2#$A6#$CB' '#$D0#$D2#$C1#$D7#$C4#$CF#$D0#$CF#$C4#$A6#$C2#$CE#$C9#$CA'', (Y >= 2020) and (Y <= 2200), IntToStr(Y));
  Check(#$CD#$A6#$D3#$D1#$C3#$D8' '#$D5' '#$CD#$C5#$D6#$C1#$C8'', (Mo >= 1) and (Mo <= 12), IntToStr(Mo));
  Check(#$C4#$C5#$CE#$D8' '#$D5' '#$CD#$C5#$D6#$C1#$C8'', (D >= 1) and (D <= 31), IntToStr(D));
  Check(#$C7#$CF#$C4#$C9#$CE#$C1' '#$D7' '#$CD#$C5#$D6#$C1#$C8'', (H >= 0) and (H <= 23), IntToStr(H));
  Check(#$C8#$D7#$C9#$CC#$C9#$CE#$C1' '#$D7' '#$CD#$C5#$D6#$C1#$C8'', (M >= 0) and (M <= 59), IntToStr(M));
  Check(#$D3#$C5#$CB#$D5#$CE#$C4#$C1' '#$D7' '#$CD#$C5#$D6#$C1#$C8'', (S >= 0) and (S <= 60), IntToStr(S));
  Check(#$DA#$D3#$D5#$D7' '#$D5' '#$CD#$C5#$D6#$C1#$C8' '#$C4#$CF#$C2#$C9'', (Off >= -14 * 60) and (Off <= 14 * 60), IntToStr(Off));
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
    WriteLn('usage: vy_clock_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_clock: '#$D3#$C1#$CD#$CF#$D4#$C5#$D3#$D4'');
  TestFormat24;
  TestFormat12;
  TestBadFormat;
  TestDate;
  TestZone;
  TestApply;
  TestNowParts;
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
