{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_clock: формати часу, дата, пояс, хибн╕ входи.
  Модуль не зм╕ню╓ться - лише перев╕ря╓ться.

  Запуск: vy_clock_selftest --selftest }

program vy_clock_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
  Check('24h оп╕вноч╕', ClockFormat(0, 5, clk24) = '00:05', ClockFormat(0, 5, clk24));
  Check('24h полудень', ClockFormat(12, 0, clk24) = '12:00', ClockFormat(12, 0, clk24));
  Check('24h веч╕р', ClockFormat(13, 30, clk24) = '13:30', ClockFormat(13, 30, clk24));
  Check('24h остання хвилина', ClockFormat(23, 59, clk24) = '23:59',
    ClockFormat(23, 59, clk24));
end;

procedure TestFormat12;
begin
  Check('12h оп╕вноч╕ це 12 AM', ClockFormat(0, 5, clk12) = '12:05 AM',
    ClockFormat(0, 5, clk12));
  Check('12h ранок', ClockFormat(1, 0, clk12) = '1:00 AM', ClockFormat(1, 0, clk12));
  Check('12h полудень це 12 PM', ClockFormat(12, 0, clk12) = '12:00 PM',
    ClockFormat(12, 0, clk12));
  Check('12h веч╕р', ClockFormat(13, 30, clk12) = '1:30 PM', ClockFormat(13, 30, clk12));
  Check('12h остання година', ClockFormat(23, 59, clk12) = '11:59 PM',
    ClockFormat(23, 59, clk12));
end;

procedure TestBadFormat;
begin
  { Хибний номер формату не ма╓ повертати текст, схожий на час. }
  Check('хибний формат да╓ порожньо', ClockFormat(10, 0, 99) = '',
    ClockFormat(10, 0, 99));
  Check('в╕д''╓мний формат да╓ порожньо', ClockFormat(10, 0, -1) = '',
    ClockFormat(10, 0, -1));
  Check('в╕д''╓мна година да╓ порожньо', ClockFormat(-1, 0, clk24) = '',
    ClockFormat(-1, 0, clk24));
  Check('година 24 да╓ порожньо', ClockFormat(24, 0, clk24) = '',
    ClockFormat(24, 0, clk24));
  Check('в╕д''╓мна хвилина да╓ порожньо', ClockFormat(10, -1, clk24) = '',
    ClockFormat(10, -1, clk24));
  Check('хвилина 60 да╓ порожньо', ClockFormat(10, 60, clk24) = '',
    ClockFormat(10, 60, clk24));
end;

procedure TestDate;
begin
  Check('дата з доповненням нулями', ClockDateText(2026, 1, 5) = '2026-01-05',
    ClockDateText(2026, 1, 5));
  Check('р╕к ма╓ чотири цифри', ClockDateText(1, 1, 1) = '0001-01-01',
    ClockDateText(1, 1, 1));
  Check('високосн╕ роки 2024 ╕ 2000 приймаються',
    (ClockDateText(2024, 2, 29) = '2024-02-29') and
    (ClockDateText(2000, 2, 29) = '2000-02-29'));
  Check('стол╕ття 1900 ╕ 2100 не ╓ високосними',
    (ClockDateText(1900, 2, 29) = '') and
    (ClockDateText(2100, 2, 29) = ''));
  Check('невисокосний лютий не ма╓ 29-го дня',
    ClockDateText(2026, 2, 29) = '');
  Check('день не може виходити за меж╕ м╕сяця',
    (ClockDateText(2026, 4, 31) = '') and
    (ClockDateText(2026, 1, 32) = '') and
    (ClockDateText(2026, 2, 0) = ''));
  Check('не╕снуюч╕ р╕к ╕ м╕сяць в╕дхиляються',
    (ClockDateText(0, 1, 1) = '') and
    (ClockDateText(10000, 1, 1) = '') and
    (ClockDateText(2026, 0, 1) = '') and
    (ClockDateText(2026, 13, 1) = ''));
end;

procedure TestZone;
begin
  Check('нульовий зсув це UTC', ClockZoneText(0) = 'UTC', ClockZoneText(0));
  Check('+2 години', ClockZoneText(120) = 'UTC+2', ClockZoneText(120));
  Check('-3 години', ClockZoneText(-180) = 'UTC-3', ClockZoneText(-180));
  Check('+1:30', ClockZoneText(90) = 'UTC+1:30', ClockZoneText(90));
  Check('-3:30', ClockZoneText(-210) = 'UTC-3:30', ClockZoneText(-210));
  Check('+5:45', ClockZoneText(345) = 'UTC+5:45', ClockZoneText(345));
end;

procedure TestApply;
var
  Before: LongInt;
begin
  Before := ClockFmt;
  Check('виб╕р 24h прийма╓ться', ClockApply(clk24));
  Check('виб╕р 12h прийма╓ться', ClockApply(clk12));
  Check('п╕сля вибору формат зм╕нився', ClockFmt = clk12, IntToStr(ClockFmt));
  { Хибний номер не ма╓ зм╕нювати поточний формат. }
  Check('хибний формат в╕дхиля╓ться', not ClockApply(99));
  Check('хибний формат не зм╕нив стан', ClockFmt = clk12, IntToStr(ClockFmt));
  Check('вимкнення годинника прийма╓ться', ClockApply(clkOff));
  ClockApply(Before);
end;

procedure TestNowParts;
var
  Y, Mo, D, H, M, S, Off: LongInt;
begin
  ClockNowParts(Y, Mo, D, H, M, S, Off);
  Check('р╕к правдопод╕бний', (Y >= 2020) and (Y <= 2200), IntToStr(Y));
  Check('м╕сяць у межах', (Mo >= 1) and (Mo <= 12), IntToStr(Mo));
  Check('день у межах', (D >= 1) and (D <= 31), IntToStr(D));
  Check('година в межах', (H >= 0) and (H <= 23), IntToStr(H));
  Check('хвилина в межах', (M >= 0) and (M <= 59), IntToStr(M));
  Check('секунда в межах', (S >= 0) and (S <= 60), IntToStr(S));
  Check('зсув у межах доби', (Off >= -14 * 60) and (Off <= 14 * 60), IntToStr(Off));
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
    WriteLn('usage: vy_clock_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_clock: самотест');
  TestFormat24;
  TestFormat12;
  TestBadFormat;
  TestDate;
  TestZone;
  TestApply;
  TestNowParts;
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
