{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_clock: формати часу, дата, пояс, хибні входи.
  Модуль не змінюється — лише перевіряється.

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
  Check('24h опівночі', ClockFormat(0, 5, clk24) = '00:05', ClockFormat(0, 5, clk24));
  Check('24h полудень', ClockFormat(12, 0, clk24) = '12:00', ClockFormat(12, 0, clk24));
  Check('24h вечір', ClockFormat(13, 30, clk24) = '13:30', ClockFormat(13, 30, clk24));
  Check('24h остання хвилина', ClockFormat(23, 59, clk24) = '23:59',
    ClockFormat(23, 59, clk24));
end;

procedure TestFormat12;
begin
  Check('12h опівночі це 12 AM', ClockFormat(0, 5, clk12) = '12:05 AM',
    ClockFormat(0, 5, clk12));
  Check('12h ранок', ClockFormat(1, 0, clk12) = '1:00 AM', ClockFormat(1, 0, clk12));
  Check('12h полудень це 12 PM', ClockFormat(12, 0, clk12) = '12:00 PM',
    ClockFormat(12, 0, clk12));
  Check('12h вечір', ClockFormat(13, 30, clk12) = '1:30 PM', ClockFormat(13, 30, clk12));
  Check('12h остання година', ClockFormat(23, 59, clk12) = '11:59 PM',
    ClockFormat(23, 59, clk12));
end;

procedure TestBadFormat;
begin
  { Хибний номер формату не має повертати текст, схожий на час. }
  Check('хибний формат дає порожньо', ClockFormat(10, 0, 99) = '',
    ClockFormat(10, 0, 99));
  Check('від''ємний формат дає порожньо', ClockFormat(10, 0, -1) = '',
    ClockFormat(10, 0, -1));
  Check('від''ємна година дає порожньо', ClockFormat(-1, 0, clk24) = '',
    ClockFormat(-1, 0, clk24));
  Check('година 24 дає порожньо', ClockFormat(24, 0, clk24) = '',
    ClockFormat(24, 0, clk24));
  Check('від''ємна хвилина дає порожньо', ClockFormat(10, -1, clk24) = '',
    ClockFormat(10, -1, clk24));
  Check('хвилина 60 дає порожньо', ClockFormat(10, 60, clk24) = '',
    ClockFormat(10, 60, clk24));
end;

procedure TestDate;
begin
  Check('дата з доповненням нулями', ClockDateText(2026, 1, 5) = '2026-01-05',
    ClockDateText(2026, 1, 5));
  Check('рік має чотири цифри', ClockDateText(1, 1, 1) = '0001-01-01',
    ClockDateText(1, 1, 1));
  Check('високосні роки 2024 і 2000 приймаються',
    (ClockDateText(2024, 2, 29) = '2024-02-29') and
    (ClockDateText(2000, 2, 29) = '2000-02-29'));
  Check('століття 1900 і 2100 не є високосними',
    (ClockDateText(1900, 2, 29) = '') and
    (ClockDateText(2100, 2, 29) = ''));
  Check('невисокосний лютий не має 29-го дня',
    ClockDateText(2026, 2, 29) = '');
  Check('день не може виходити за межі місяця',
    (ClockDateText(2026, 4, 31) = '') and
    (ClockDateText(2026, 1, 32) = '') and
    (ClockDateText(2026, 2, 0) = ''));
  Check('неіснуючі рік і місяць відхиляються',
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

procedure TestTextBounds;
begin
  Check('найбільший додатний зсув не обрізається',
    ClockZoneText(High(LongInt)) = 'UTC+35791394:07',
    ClockZoneText(High(LongInt)));
  Check('найбільший від''ємний зсув не обрізається',
    ClockZoneText(-High(LongInt)) = 'UTC-35791394:07',
    ClockZoneText(-High(LongInt)));
  Check('найменший LongInt зсув не переповнює модуль',
    ClockZoneText(Low(LongInt)) = 'UTC-35791394:08',
    ClockZoneText(Low(LongInt)));
  Check('найдовша дата вкладається в тип',
    (ClockDateText(9999, 12, 31) = '9999-12-31') and
    (Length(ClockDateText(9999, 12, 31)) <= ClockDateTextMaxBytes));
  Check('найдовший час приймається без обрізання',
    ClockTimeLong(23, 59, 60) = '23:59:60');
  Check('некоректна година відхиляється',
    (ClockTimeLong(-1, 0, 0) = '') and (ClockTimeLong(24, 0, 0) = ''));
  Check('некоректна хвилина відхиляється',
    (ClockTimeLong(23, -1, 0) = '') and (ClockTimeLong(23, 60, 0) = ''));
  Check('некоректна секунда відхиляється',
    (ClockTimeLong(23, 59, -1) = '') and (ClockTimeLong(23, 59, 61) = ''));
  Check('поточний довгий час вкладається у тип',
    Length(ClockNowTimeLong) <= ClockTimeTextMaxBytes);
end;

procedure TestApply;
var
  Before: LongInt;
begin
  Before := ClockFmt;
  Check('вибір 24h приймається', ClockApply(clk24));
  Check('вибір 12h приймається', ClockApply(clk12));
  Check('після вибору формат змінився', ClockFmt = clk12, IntToStr(ClockFmt));
  { Хибний номер не має змінювати поточний формат. }
  Check('хибний формат відхиляється', not ClockApply(99));
  Check('хибний формат не змінив стан', ClockFmt = clk12, IntToStr(ClockFmt));
  Check('вимкнення годинника приймається', ClockApply(clkOff));
  ClockApply(Before);
end;

procedure TestNowParts;
var
  Y, Mo, D, H, M, S, Off: LongInt;
begin
  ClockNowParts(Y, Mo, D, H, M, S, Off);
  Check('рік правдоподібний', (Y >= 2020) and (Y <= 2200), IntToStr(Y));
  Check('місяць у межах', (Mo >= 1) and (Mo <= 12), IntToStr(Mo));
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
  TestTextBounds;
  TestApply;
  TestNowParts;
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
