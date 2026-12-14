{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Годинник у стрічці меню й сторінка «Дата й час». Формат вибирає людина: 24 години, 12 годин
  або не показувати. Форматування чисте (час передає викликач), щоб його можна було перевіряти.
  Систему часу (пояс, синхронізація) цей модуль не змінює.
}
unit vy_clock;

{$mode objfpc}{$H+}

interface

const
  ClockFmtCount = 3;
  clk24 = 0;
  clk12 = 1;
  clkOff = 2;

var
  ClockFmt: LongInt = 0;

function ClockApply(Fmt: LongInt): Boolean;
{ «14:05», «2:05 PM» або '' для clkOff. }
function ClockFormat(Hour, Min, Fmt: LongInt): string;
{ «2026-12-14». }
function ClockDateText(Year, Month, Day: LongInt): string;
{ Поточний місцевий час у вибраному форматі. }
function ClockNowText: string;
function ClockNowDateText: string;
function ClockNowTimeLong: string;   { з секундами, 24 години: для сторінки }
{ «UTC+2», «UTC-3:30», «UTC»: зсув місцевого часу від UTC, як його бачить система. }
function ClockZoneText(OffsetMinEast: LongInt): string;
function ClockNowZoneText: string;

implementation

uses
  SysUtils;

function Two(N: LongInt): string;
begin
  Result := IntToStr(N);
  if Length(Result) < 2 then
    Result := '0' + Result;
end;

function ClockApply(Fmt: LongInt): Boolean;
begin
  Result := (Fmt >= 0) and (Fmt < ClockFmtCount);
  if Result then
    ClockFmt := Fmt;
end;

function ClockFormat(Hour, Min, Fmt: LongInt): string;
var
  H: LongInt;
begin
  case Fmt of
    clk24: Result := Two(Hour) + ':' + Two(Min);
    clk12:
      begin
        H := Hour mod 12;
        if H = 0 then
          H := 12;
        Result := IntToStr(H) + ':' + Two(Min);
        if Hour >= 12 then
          Result := Result + ' PM'
        else
          Result := Result + ' AM';
      end;
  else
    Result := '';
  end;
end;

function ClockDateText(Year, Month, Day: LongInt): string;
begin
  Result := IntToStr(Year) + '-' + Two(Month) + '-' + Two(Day);
end;

function ClockNowText: string;
var
  H, M, S, Ms: Word;
begin
  DecodeTime(Now, H, M, S, Ms);
  Result := ClockFormat(H, M, ClockFmt);
end;

function ClockNowDateText: string;
var
  Y, Mo, D: Word;
begin
  DecodeDate(Date, Y, Mo, D);
  Result := ClockDateText(Y, Mo, D);
end;

function ClockZoneText(OffsetMinEast: LongInt): string;
var
  A: LongInt;
begin
  if OffsetMinEast = 0 then
    Exit('UTC');
  A := Abs(OffsetMinEast);
  if OffsetMinEast > 0 then
    Result := 'UTC+'
  else
    Result := 'UTC-';
  Result := Result + IntToStr(A div 60);
  if A mod 60 <> 0 then
    Result := Result + ':' + Two(A mod 60);
end;

function ClockNowZoneText: string;
begin
  Result := ClockZoneText(-GetLocalTimeOffset);   { FPC: хвилини на захід від UTC }
end;

function ClockNowTimeLong: string;
var
  H, M, S, Ms: Word;
begin
  DecodeTime(Now, H, M, S, Ms);
  Result := Two(H) + ':' + Two(M) + ':' + Two(S);
end;

end.
