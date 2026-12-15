{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_clock: чисте форматування часу, дати й поясу.
  Час передає викликач, тому тест не залежить від системного годинника. }
program vy_clock_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_clock;

var
  Failures: LongInt;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

begin
  Failures := 0;

  { 24-годинний формат: провідні нулі на обох полях. }
  Check(ClockFormat(9, 5, clk24) = '09:05', '24г: 9:05 → 09:05');
  Check(ClockFormat(0, 0, clk24) = '00:00', '24г: північ → 00:00');
  Check(ClockFormat(23, 59, clk24) = '23:59', '24г: кінець доби → 23:59');

  { 12-годинний формат: північ це 12 AM, полудень це 12 PM. }
  Check(ClockFormat(0, 30, clk12) = '12:30 AM', '12г: 00:30 → 12:30 AM');
  Check(ClockFormat(12, 0, clk12) = '12:00 PM', '12г: 12:00 → 12:00 PM');
  Check(ClockFormat(13, 5, clk12) = '1:05 PM', '12г: 13:05 → 1:05 PM');
  Check(ClockFormat(11, 59, clk12) = '11:59 AM', '12г: 11:59 → 11:59 AM');
  Check(ClockFormat(23, 59, clk12) = '11:59 PM', '12г: 23:59 → 11:59 PM');

  { Невідомий формат — порожній рядок, а не вигаданий час. }
  Check(ClockFormat(9, 5, 99) = '', 'невідомий формат → порожній рядок');

  { Дата: місяць і день завжди двозначні. }
  Check(ClockDateText(2026, 12, 5) = '2026-12-05', 'дата: 2026-12-05');
  Check(ClockDateText(2026, 1, 1) = '2026-01-01', 'дата: 2026-01-01');

  { Пояс: нуль без знака, хвилини лише коли не кратні годині. }
  Check(ClockZoneText(0) = 'UTC', 'пояс 0 → UTC');
  Check(ClockZoneText(120) = 'UTC+2', 'пояс +120 → UTC+2');
  Check(ClockZoneText(-60) = 'UTC-1', 'пояс -60 → UTC-1');
  Check(ClockZoneText(-210) = 'UTC-3:30', 'пояс -210 → UTC-3:30');
  Check(ClockZoneText(330) = 'UTC+5:30', 'пояс +330 → UTC+5:30');

  WriteLn('vy_clock selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
