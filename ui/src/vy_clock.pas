{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Годинник у стрічці меню й сторінка "Дата й час". Формат вибирає людина: 24 години, 12 годин
  або не показувати. Форматування чисте (час передає викликач), щоб його можна було перевіряти.
  Систему часу (пояс, синхронізація) цей модуль не змінює.

  Місцевий час на Linux беремо з libc (`localtime_r`): вона читає /etc/localtime, TZ і TZDIR так,
  як решта системи. Власний розбір поясу в FPC на образі Guix давав UTC, тому на нього не
  покладаємось. На інших системах (збірка й тести на Windows) працює SysUtils.
}
unit vy_clock;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

const
  ClockFmtCount = 3;
  clk24 = 0;
  clk12 = 1;
  clkOff = 2;

  { Пояси: стандартний зсув від UTC у хвилинах і чи діє європейський літній час
    (усі такі переходять одночасно, о 01:00 UTC). Решта поясів без літнього часу. }
  ClockZoneCount = 10;
  ClockZoneNames: array[0..ClockZoneCount - 1] of string = (
    'Київ', 'Варшава, Берлін', 'Лондон', 'UTC', 'UTC+4', 'UTC+5:30',
    'UTC+8', 'UTC+9', 'UTC-5', 'UTC-8');
  ClockZoneStdMin: array[0..ClockZoneCount - 1] of LongInt = (
    120, 60, 0, 0, 240, 330, 480, 540, -300, -480);
  ClockZoneEuDst: array[0..ClockZoneCount - 1] of Boolean = (
    True, True, True, False, False, False, False, False, False, False);

type
  TClockZoneHook = function: LongInt;

var
  ClockFmt: LongInt = 0;
  { Зсув від UTC у хвилинах там, де ОС його не дає: ядро ставить свій. }
  ClockZoneHook: TClockZoneHook = nil;
  ClockZone: LongInt = 0;
  { True там, де пояс вибирає сама «Вишня» (власне ядро). На Linux пояс дає система. }
  ClockZoneSettable: Boolean = False;

function ClockZoneApply(Zone: LongInt): Boolean;

function ClockApply(Fmt: LongInt): Boolean;
{ "14:05", "2:05 PM" або '' для clkOff. }
function ClockFormat(Hour, Min, Fmt: LongInt): string;
{ "2026-12-14" або '' для неіснуючої дати. }
function ClockDateText(Year, Month, Day: LongInt): string;
{ "UTC+2", "UTC-3:30", "UTC": зсув від UTC у хвилинах на схід. }
function ClockZoneText(OffsetMinEast: LongInt): string;
{ Поточний місцевий час. OffsetMinEast: зсув від UTC у хвилинах на схід. }
procedure ClockNowParts(var Y, Mo, D, H, M, S, OffsetMinEast: LongInt);
{ Те саме для екрана: у вибраному форматі, дата, час із секундами, пояс. }
function ClockNowText: string;
function ClockNowDateText: string;
function ClockNowTimeLong: string;
function ClockNowZoneText: string;

implementation

uses
  vy_os{$IFDEF UNIX}{$IFNDEF WSM_KERNEL}, ctypes{$ENDIF}{$ENDIF};

{$IFDEF UNIX}{$IFNDEF WSM_KERNEL}
type
  TLibcTm = record
    Sec, Min, Hour, MDay, Mon, Year, WDay, YDay, IsDst: cint;
    GmtOff: clong;
    Zone: PChar;
  end;

function libc_time(T: Pointer): clong; cdecl; external 'c' name 'time';
function libc_localtime_r(var T: clong; var R: TLibcTm): Pointer; cdecl; external 'c' name 'localtime_r';
{$ENDIF}{$ENDIF}

function Two(N: LongInt): string;
begin
  Two := OsIntToStr(N);
  if Length(Two) < 2 then
    Two := '0' + Two;
end;

function Four(N: LongInt): string;
begin
  Four := OsIntToStr(N);
  while Length(Four) < 4 do
    Four := '0' + Four;
end;

function ClockApply(Fmt: LongInt): Boolean;
begin
  ClockApply := (Fmt >= 0) and (Fmt < ClockFmtCount);
  if ClockApply then
    ClockFmt := Fmt;
end;

function ClockZoneApply(Zone: LongInt): Boolean;
begin
  ClockZoneApply := (Zone >= 0) and (Zone < ClockZoneCount);
  if ClockZoneApply then
    ClockZone := Zone;
end;

function ClockFormat(Hour, Min, Fmt: LongInt): string;
var
  H: LongInt;
begin
  { Не маскуємо пошкоджений системний час правдоподібним рядком. }
  if (Hour < 0) or (Hour > 23) or (Min < 0) or (Min > 59) then
    Exit('');

  case Fmt of
    clk24: ClockFormat := Two(Hour) + ':' + Two(Min);
    clk12:
      begin
        H := Hour mod 12;
        if H = 0 then
          H := 12;
        ClockFormat := OsIntToStr(H) + ':' + Two(Min);
        if Hour >= 12 then
          ClockFormat := ClockFormat + ' PM'
        else
          ClockFormat := ClockFormat + ' AM';
      end;
  else
    ClockFormat := '';
  end;
end;

function ClockDaysInMonth(Year, Month: LongInt): LongInt;
begin
  case Month of
    1, 3, 5, 7, 8, 10, 12: ClockDaysInMonth := 31;
    4, 6, 9, 11: ClockDaysInMonth := 30;
    2:
      begin
        ClockDaysInMonth := 28;
        if ((Year mod 400) = 0) or
           (((Year mod 4) = 0) and ((Year mod 100) <> 0)) then
          ClockDaysInMonth := 29;
      end;
  else
    ClockDaysInMonth := 0;
  end;
end;

function ClockDateText(Year, Month, Day: LongInt): string;
var
  MaxDay: LongInt;
begin
  ClockDateText := '';
  if (Year < 1) or (Year > 9999) or (Month < 1) or (Month > 12) then
    Exit;
  MaxDay := ClockDaysInMonth(Year, Month);
  if (Day < 1) or (Day > MaxDay) then
    Exit;
  ClockDateText := Four(Year) + '-' + Two(Month) + '-' + Two(Day);
end;

function ClockZoneText(OffsetMinEast: LongInt): string;
var
  A: LongInt;
begin
  if OffsetMinEast = 0 then
    Exit('UTC');
  A := Abs(OffsetMinEast);
  if OffsetMinEast > 0 then
    ClockZoneText := 'UTC+'
  else
    ClockZoneText := 'UTC-';
  ClockZoneText := ClockZoneText + OsIntToStr(A div 60);
  if A mod 60 <> 0 then
    ClockZoneText := ClockZoneText + ':' + Two(A mod 60);
end;

procedure ClockNowParts(var Y, Mo, D, H, M, S, OffsetMinEast: LongInt);
{$IFDEF UNIX}{$IFNDEF WSM_KERNEL}
var
  T: clong;
  R: TLibcTm;
{$ENDIF}{$ENDIF}
begin
{$IFDEF UNIX}{$IFNDEF WSM_KERNEL}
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
{$ENDIF}{$ENDIF}
  { Не UNIX: час беремо з шару. У ядрі там RTC, який підставить
    KMain; якщо не підставили - нулі, і це чесно видно на екрані. }
  if not OsClockNow(Y, Mo, D, H, M, S) then
  begin
    Y := 0; Mo := 0; D := 0; H := 0; M := 0; S := 0;
  end;
  OffsetMinEast := 0;
  if Assigned(ClockZoneHook) then
    OffsetMinEast := ClockZoneHook();
end;

function ClockNowText: string;
var
  Y, Mo, D, H, M, S, O: LongInt;
begin
  ClockNowParts(Y, Mo, D, H, M, S, O);
  ClockNowText := ClockFormat(H, M, ClockFmt);
end;

function ClockNowDateText: string;
var
  Y, Mo, D, H, M, S, O: LongInt;
begin
  ClockNowParts(Y, Mo, D, H, M, S, O);
  ClockNowDateText := ClockDateText(Y, Mo, D);
end;

function ClockNowTimeLong: string;
var
  Y, Mo, D, H, M, S, O: LongInt;
begin
  ClockNowParts(Y, Mo, D, H, M, S, O);
  ClockNowTimeLong := Two(H) + ':' + Two(M) + ':' + Two(S);
end;

function ClockNowZoneText: string;
var
  Y, Mo, D, H, M, S, O: LongInt;
begin
  ClockNowParts(Y, Mo, D, H, M, S, O);
  ClockNowZoneText := ClockZoneText(O);
end;

end.
