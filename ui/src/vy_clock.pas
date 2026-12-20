{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Годинник у стр╕чц╕ меню й стор╕нка "Дата й час". Формат вибира╓ людина: 24 години, 12 годин
  або не показувати. Форматування чисте (час переда╓ викликач), щоб його можна було перев╕ряти.
  Систему часу (пояс, синхрон╕зац╕я) цей модуль не зм╕ню╓.

  М╕сцевий час на Linux беремо з libc (`localtime_r`): вона чита╓ /etc/localtime, TZ ╕ TZDIR так,
  як решта системи. Власний розб╕р поясу в FPC на образ╕ Guix давав UTC, тому на нього не
  поклада╓мось. На ╕нших системах (зб╕рка й тести на Windows) працю╓ SysUtils.
}
unit vy_clock;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

const
  ClockFmtCount = 3;
  clk24 = 0;
  clk12 = 1;
  clkOff = 2;

var
  ClockFmt: LongInt = 0;

function ClockApply(Fmt: LongInt): Boolean;
{ "14:05", "2:05 PM" або '' для clkOff. }
function ClockFormat(Hour, Min, Fmt: LongInt): string;
{ "2026-12-14" або '' для не╕снуючо╖ дати. }
function ClockDateText(Year, Month, Day: LongInt): string;
{ "UTC+2", "UTC-3:30", "UTC": зсув в╕д UTC у хвилинах на сх╕д. }
function ClockZoneText(OffsetMinEast: LongInt): string;
{ Поточний м╕сцевий час. OffsetMinEast: зсув в╕д UTC у хвилинах на сх╕д. }
procedure ClockNowParts(out Y, Mo, D, H, M, S, OffsetMinEast: LongInt);
{ Те саме для екрана: у вибраному формат╕, дата, час ╕з секундами, пояс. }
function ClockNowText: string;
function ClockNowDateText: string;
function ClockNowTimeLong: string;
function ClockNowZoneText: string;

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

function Two(N: LongInt): string;
begin
  Result := OsIntToStr(N);
  if Length(Result) < 2 then
    Result := '0' + Result;
end;

function Four(N: LongInt): string;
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

function ClockFormat(Hour, Min, Fmt: LongInt): string;
var
  H: LongInt;
begin
  { Не маску╓мо пошкоджений системний час правдопод╕бним рядком. }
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

function ClockDateText(Year, Month, Day: LongInt): string;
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
  Result := Result + OsIntToStr(A div 60);
  if A mod 60 <> 0 then
    Result := Result + ':' + Two(A mod 60);
end;

procedure ClockNowParts(out Y, Mo, D, H, M, S, OffsetMinEast: LongInt);
{$IFDEF UNIX}
var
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
  { Не UNIX: час беремо з шару. У ядр╕ там RTC, який п╕дставить
    KMain; якщо не п╕дставили - нул╕, ╕ це чесно видно на екран╕. }
  if not OsClockNow(Y, Mo, D, H, M, S) then
  begin
    Y := 0; Mo := 0; D := 0; H := 0; M := 0; S := 0;
  end;
  OffsetMinEast := 0;
end;

function ClockNowText: string;
var
  Y, Mo, D, H, M, S, O: LongInt;
begin
  ClockNowParts(Y, Mo, D, H, M, S, O);
  Result := ClockFormat(H, M, ClockFmt);
end;

function ClockNowDateText: string;
var
  Y, Mo, D, H, M, S, O: LongInt;
begin
  ClockNowParts(Y, Mo, D, H, M, S, O);
  Result := ClockDateText(Y, Mo, D);
end;

function ClockNowTimeLong: string;
var
  Y, Mo, D, H, M, S, O: LongInt;
begin
  ClockNowParts(Y, Mo, D, H, M, S, O);
  Result := Two(H) + ':' + Two(M) + ':' + Two(S);
end;

function ClockNowZoneText: string;
var
  Y, Mo, D, H, M, S, O: LongInt;
begin
  ClockNowParts(Y, Mo, D, H, M, S, O);
  Result := ClockZoneText(O);
end;

end.
