{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Годинник у стрічці меню й сторінка «Дата й час». Формат вибирає людина: 24 години, 12 годин
  або не показувати. Форматування чисте (час передає викликач), щоб його можна було перевіряти.
  Систему часу (пояс, синхронізація) цей модуль не змінює.

  Місцевий час на Linux беремо з libc (`localtime_r`): вона читає /etc/localtime, TZ і TZDIR так,
  як решта системи. Власний розбір поясу в FPC на образі Guix давав UTC, тому на нього не
  покладаємось. На інших системах (збірка й тести на Windows) працює SysUtils.
}
unit vy_clock;

{$mode objfpc}{$H+}

interface

const
  ClockFmtCount = 3;
  clk24 = 0;
  clk12 = 1;
  clkOff = 2;
  ClockNumberTextMaxBytes = 11;
  ClockTimeTextMaxBytes = 8;
  ClockDateTextMaxBytes = 10;
  ClockZoneTextMaxBytes = 16;

type
  { Число — повний LongInt; час, дата й пояс мають власні межі формату. }
  TClockNumberText = string[ClockNumberTextMaxBytes];
  TClockTimeText = string[ClockTimeTextMaxBytes];
  TClockDateText = string[ClockDateTextMaxBytes];
  TClockZoneText = string[ClockZoneTextMaxBytes];

var
  ClockFmt: LongInt = 0;

function ClockApply(Fmt: LongInt): Boolean;
{ «14:05», «2:05 PM» або '' для clkOff. }
function ClockFormat(Hour, Min, Fmt: LongInt): TClockTimeText;
{ «2026-12-14» або '' для неіснуючої дати. }
function ClockDateText(Year, Month, Day: LongInt): TClockDateText;
{ «UTC+2», «UTC-3:30», «UTC»: зсув від UTC у хвилинах на схід. }
function ClockZoneText(OffsetMinEast: LongInt): TClockZoneText;
{ Поточний місцевий час. OffsetMinEast: зсув від UTC у хвилинах на схід. }
procedure ClockNowParts(out Y, Mo, D, H, M, S, OffsetMinEast: LongInt);
{ Те саме для екрана: у вибраному форматі, дата, час із секундами, пояс. }
function ClockNowText: TClockTimeText;
function ClockNowDateText: TClockDateText;
function ClockTimeLong(Hour, Min, Sec: LongInt): TClockTimeText;
function ClockNowTimeLong: TClockTimeText;
function ClockNowZoneText: TClockZoneText;

implementation

uses
  vy_os_types, vy_os{$IFDEF UNIX}, ctypes{$ENDIF};

{$IFDEF UNIX}
type
  TLibcTm = record
    Sec, Min, Hour, MDay, Mon, Year, WDay, YDay, IsDst: cint;
    GmtOff: clong;
    Zone: PChar;
  end;

function libc_time(T: Pointer): clong; cdecl; external 'c' name 'time';
function libc_localtime_r(var T: clong; var R: TLibcTm): Pointer; cdecl; external 'c' name 'localtime_r';
{$ENDIF}

function Two(N: LongInt): TClockNumberText;
begin
  Result := OsIntToStr(N);
  if Length(Result) < 2 then
    Result := '0' + Result;
end;

function Four(N: LongInt): TClockNumberText;
begin
  Result := OsIntToStr(N);
  while Length(Result) < 4 do
    Result := '0' + Result;
end;

function ClockApply(Fmt: LongInt): Boolean;
begin
  Result := (Fmt >= 0) and (Fmt < ClockFmtCount);
  if Result then
    ClockFmt := Fmt;
end;

function ClockFormat(Hour, Min, Fmt: LongInt): TClockTimeText;
var
  H: LongInt;
begin
  { Не маскуємо пошкоджений системний час правдоподібним рядком. }
  if (Hour < 0) or (Hour > 23) or (Min < 0) or (Min > 59) then
    Exit('');

  case Fmt of
    clk24: Result := Two(Hour) + ':' + Two(Min);
    clk12:
      begin
        H := Hour mod 12;
        if H = 0 then
          H := 12;
        Result := OsIntToStr(H) + ':' + Two(Min);
        if Hour >= 12 then
          Result := Result + ' PM'
        else
          Result := Result + ' AM';
      end;
  else
    Result := '';
  end;
end;

function ClockDaysInMonth(Year, Month: LongInt): LongInt;
begin
  case Month of
    1, 3, 5, 7, 8, 10, 12: Result := 31;
    4, 6, 9, 11: Result := 30;
    2:
      begin
        Result := 28;
        if ((Year mod 400) = 0) or
           (((Year mod 4) = 0) and ((Year mod 100) <> 0)) then
          Result := 29;
      end;
  else
    Result := 0;
  end;
end;

function ClockDateText(Year, Month, Day: LongInt): TClockDateText;
var
  MaxDay: LongInt;
begin
  Result := '';
  if (Year < 1) or (Year > 9999) or (Month < 1) or (Month > 12) then
    Exit;
  MaxDay := ClockDaysInMonth(Year, Month);
  if (Day < 1) or (Day > MaxDay) then
    Exit;
  Result := Four(Year) + '-' + Two(Month) + '-' + Two(Day);
end;

function ClockZoneText(OffsetMinEast: LongInt): TClockZoneText;
var
  A: Int64;
begin
  if OffsetMinEast = 0 then
    Exit('UTC');
  { Спершу розширюємо: Abs(Low(LongInt)) не вміщується в LongInt. }
  A := OffsetMinEast;
  if A < 0 then
    A := -A;
  if OffsetMinEast > 0 then
    Result := 'UTC+'
  else
    Result := 'UTC-';
  Result := Result + OsIntToStr64(A div 60);
  if A mod 60 <> 0 then
    Result := Result + ':' + Two(A mod 60);
end;

procedure ClockNowParts(out Y, Mo, D, H, M, S, OffsetMinEast: LongInt);
var
  YY, MM, DD, HH, NN, SS, MS: Word;
{$IFDEF UNIX}
  T: clong;
  R: TLibcTm;
{$ENDIF}
begin
{$IFDEF UNIX}
  T := libc_time(nil);
  FillChar(R, SizeOf(R), 0);
  if libc_localtime_r(T, R) <> nil then
  begin
    Y := R.Year + 1900;
    Mo := R.Mon + 1;
    D := R.MDay;
    H := R.Hour;
    M := R.Min;
    S := R.Sec;
    OffsetMinEast := R.GmtOff div 60;
    Exit;
  end;
{$ENDIF}
  { Не UNIX: час беремо з шару. У ядрі там RTC, який підставить
    KMain; якщо не підставили — нулі, і це чесно видно на екрані. }
  if not OsClockNow(Y, Mo, D, H, M, S) then
  begin
    Y := 0; Mo := 0; D := 0; H := 0; M := 0; S := 0;
  end;
  OffsetMinEast := 0;
end;

function ClockNowText: TClockTimeText;
var
  Y, Mo, D, H, M, S, O: LongInt;
begin
  ClockNowParts(Y, Mo, D, H, M, S, O);
  Result := ClockFormat(H, M, ClockFmt);
end;

function ClockNowDateText: TClockDateText;
var
  Y, Mo, D, H, M, S, O: LongInt;
begin
  ClockNowParts(Y, Mo, D, H, M, S, O);
  Result := ClockDateText(Y, Mo, D);
end;

function ClockTimeLong(Hour, Min, Sec: LongInt): TClockTimeText;
begin
  if (Hour < 0) or (Hour > 23) or (Min < 0) or (Min > 59) or
     (Sec < 0) or (Sec > 60) then
    Exit('');
  Result := Two(Hour) + ':' + Two(Min) + ':' + Two(Sec);
end;

function ClockNowTimeLong: TClockTimeText;
var
  Y, Mo, D, H, M, S, O: LongInt;
begin
  ClockNowParts(Y, Mo, D, H, M, S, O);
  Result := ClockTimeLong(H, M, S);
end;

function ClockNowZoneText: TClockZoneText;
var
  Y, Mo, D, H, M, S, O: LongInt;
begin
  ClockNowParts(Y, Mo, D, H, M, S, O);
  Result := ClockZoneText(O);
end;

end.
