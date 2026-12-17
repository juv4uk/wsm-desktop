{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест точного перетворення координат «світ стола ↔ екран». }
program vy_space_selftest;

{$mode objfpc}{$H+}{$codepage UTF8}

uses
  SysUtils, vy_space;

var
  Checks: LongInt = 0;
  Failures: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('ok   ', Name)
  else
  begin
    WriteLn('FAIL ', Name);
    Inc(Failures);
  end;
end;

procedure TestKnownCoordinates;
var
  SX, SY, WX, WY: LongInt;
begin
  Check('світ мінус огляд дає координати екрана',
    SpaceWorldToScreen(140, 75, 40, 15, SX, SY) and
    (SX = 100) and (SY = 60));
  Check('екран плюс огляд повертає початкову точку',
    SpaceScreenToWorld(100, 60, 40, 15, WX, WY) and
    (WX = 140) and (WY = 75));
  Check('від''ємні координати не змінюють напрямок',
    SpaceWorldToScreen(-120, -90, 30, -20, SX, SY) and
    (SX = -150) and (SY = -70));
  Check('домашній огляд є тотожним перетворенням',
    SpaceWorldToScreen(17, -23, 0, 0, SX, SY) and
    (SX = 17) and (SY = -23));
  Check('межі LongInt приймаються точно',
    SpaceWorldToScreen(Low(LongInt), High(LongInt), 0, 0, SX, SY) and
    (SX = Low(LongInt)) and (SY = High(LongInt)));
end;

procedure TestFailClosed;
var
  SX, SY, WX, WY: LongInt;
begin
  SX := 123;
  SY := 456;
  Check('переповнення екрана відхиляється',
    not SpaceWorldToScreen(Int64(High(LongInt)) + 1, 0, 0, 0, SX, SY));
  Check('відмова не залишає часткових координат',
    (SX = 0) and (SY = 0));

  Check('від''ємне переповнення екрана відхиляється',
    not SpaceWorldToScreen(Int64(Low(LongInt)) - 1, 0, 0, 0, SX, SY));

  WX := 123;
  WY := 456;
  Check('переповнення зворотного перетворення відхиляється',
    not SpaceScreenToWorld(1, 0, High(Int64), 0, WX, WY));
  Check('відмова зворотного перетворення очищує результат',
    (WX = 0) and (WY = 0));
  Check('від''ємне переповнення зворотного перетворення відхиляється',
    not SpaceScreenToWorld(-1, 0, Low(Int64), 0, WX, WY));

  Check('переповнення віднімання Int64 відхиляється',
    not SpaceWorldToScreen(Low(Int64), 0, 1, 0, SX, SY));
  Check('переповнення додавання Int64 відхиляється',
    not SpaceWorldToScreen(High(Int64), 0, -1, 0, SX, SY));
end;

procedure TestRoundTrips;
var
  I, J, SX, SY, WX, WY: LongInt;
  Ok: Boolean;
begin
  Ok := True;
  for I := -16 to 16 do
    for J := -16 to 16 do
    begin
      if not SpaceWorldToScreen(I * 1000003 + 17, J * 1000033 - 29,
        -I * 997, J * 1009, SX, SY) then
        Ok := False
      else if not SpaceScreenToWorld(SX, SY, -I * 997, J * 1009, WX, WY) then
        Ok := False
      else if (WX <> I * 1000003 + 17) or (WY <> J * 1000033 - 29) then
        Ok := False;
    end;
  Check('усі 1089 точок повертаються без втрати координат', Ok);
end;

begin
  WriteLn('vy_space: самоперевірка координат простору стола');
  TestKnownCoordinates;
  TestFailClosed;
  TestRoundTrips;
  WriteLn(Format('Перевірок: %d, невдач: %d', [Checks, Failures]));
  if Failures <> 0 then
    Halt(1);
  WriteLn('WSM_SPACE_SELFTEST_OK');
end.
