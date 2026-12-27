{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Час ядра. Апаратний годинник читається один раз на старті; далі час рахує таймер
  ядра. Усередині - секунди UTC від 1970-01-01, пояс і літній час накладаються лише
  для показу. Окремо є монотонний лічильник: його переставляння годинника не чіпає.

  Пояс поки один - Київ (UTC+2, влітку UTC+3; перехід о 01:00 UTC останньої неділі
  березня й жовтня). Постійного сховища для налаштувань ядро ще не має.

  Модуль чистий: ні портів, ні RTL-часу; такти таймера передає викликач.
}
unit wsm.time;

{$mode fpc}{$H-}{$J-}{$CODEPAGE UTF8}

interface

type
  TWsmCivil = record
    Year, Month, Day, Hour, Min, Sec: LongInt;
  end;

{ Дата й час -> секунди від 1970-01-01 і назад. Роки 1970..9999. }
function WsmCivilToUnix(const C: TWsmCivil): Int64;
procedure WsmUnixToCivil(T: Int64; var C: TWsmCivil);

{ Зсув Києва від UTC у хвилинах для миті в UTC. }
function WsmKyivOffsetMin(Utc: Int64): LongInt;

{ Пояс для ПОКАЗУ: стандартний зсув і чи діє європейський літній час. Типово Київ.
  Годинник плати читається, як і раніше, за київським часом. }
procedure WsmTimeSetZone(StdMin: LongInt; EuSummer: Boolean);
function WsmZoneOffsetMin(Utc: Int64): LongInt;

{ Такти PIT (дільник 1193) -> мілісекунди. Такт трохи коротший за мілісекунду. }
function WsmTicksToMs(Ticks: QWord): QWord;

{ Запам'ятати, котра година була на такті Ticks. LocalClock: годинник плати
  йде в місцевому часі (так його пише Windows), а не в UTC. }
procedure WsmTimeStart(const Rtc: TWsmCivil; LocalClock: Boolean; Ticks: QWord);
function WsmTimeKnown: Boolean;
function WsmTimeUtc(Ticks: QWord): Int64;
function WsmTimeLocal(Ticks: QWord; var C: TWsmCivil; var OffsetMin: LongInt): Boolean;

implementation

var
  BaseUtc: Int64 = 0;
  BaseMs: QWord = 0;
  Known: Boolean = False;
  ZoneStdMin: LongInt = 120;
  ZoneEuSummer: Boolean = True;

{ Дні від 1970-01-01. Рік рахується з березня, тож 29 лютого - останній його день. }
function DaysFromCivil(Y, M, D: LongInt): Int64;
var
  Era, Yoe, Doy, Doe: Int64;
begin
  if M <= 2 then
    Dec(Y);
  Era := Y div 400;
  Yoe := Y - Era * 400;
  if M > 2 then
    Doy := (153 * (M - 3) + 2) div 5 + D - 1
  else
    Doy := (153 * (M + 9) + 2) div 5 + D - 1;
  Doe := Yoe * 365 + Yoe div 4 - Yoe div 100 + Doy;
  DaysFromCivil := Era * 146097 + Doe - 719468;
end;

function WsmCivilToUnix(const C: TWsmCivil): Int64;
begin
  WsmCivilToUnix := DaysFromCivil(C.Year, C.Month, C.Day) * 86400 +
    Int64(C.Hour) * 3600 + Int64(C.Min) * 60 + C.Sec;
end;

procedure WsmUnixToCivil(T: Int64; var C: TWsmCivil);
var
  Days, Rest, Era, Doe, Yoe, Doy, Mp: Int64;
begin
  if T < 0 then
    T := 0;
  Days := T div 86400;
  Rest := T mod 86400;
  C.Hour := Rest div 3600;
  C.Min := (Rest mod 3600) div 60;
  C.Sec := Rest mod 60;
  Days := Days + 719468;
  Era := Days div 146097;
  Doe := Days - Era * 146097;
  Yoe := (Doe - Doe div 1460 + Doe div 36524 - Doe div 146096) div 365;
  Doy := Doe - (365 * Yoe + Yoe div 4 - Yoe div 100);
  Mp := (5 * Doy + 2) div 153;
  C.Day := Doy - (153 * Mp + 2) div 5 + 1;
  if Mp < 10 then
    C.Month := Mp + 3
  else
    C.Month := Mp - 9;
  C.Year := Yoe + Era * 400;
  if C.Month <= 2 then
    Inc(C.Year);
end;

{ Остання неділя місяця з 31 днем, о 01:00 UTC. 1970-01-01 був четвергом. }
function LastSunday0100(Year, Month: LongInt): Int64;
var
  Last: Int64;
begin
  Last := DaysFromCivil(Year, Month, 31);
  LastSunday0100 := (Last - (Last + 4) mod 7) * 86400 + 3600;
end;

function WsmKyivOffsetMin(Utc: Int64): LongInt;
var
  C: TWsmCivil;
begin
  WsmUnixToCivil(Utc, C);
  if (Utc >= LastSunday0100(C.Year, 3)) and (Utc < LastSunday0100(C.Year, 10)) then
    WsmKyivOffsetMin := 180
  else
    WsmKyivOffsetMin := 120;
end;

procedure WsmTimeSetZone(StdMin: LongInt; EuSummer: Boolean);
begin
  ZoneStdMin := StdMin;
  ZoneEuSummer := EuSummer;
end;

function WsmZoneOffsetMin(Utc: Int64): LongInt;
begin
  WsmZoneOffsetMin := ZoneStdMin;
  { Європа переходить тієї самої миті, що й Київ. }
  if ZoneEuSummer and (WsmKyivOffsetMin(Utc) = 180) then
    Inc(WsmZoneOffsetMin, 60);
end;

function WsmTicksToMs(Ticks: QWord): QWord;
begin
  WsmTicksToMs := Ticks * 1193000 div 1193182;
end;

procedure WsmTimeStart(const Rtc: TWsmCivil; LocalClock: Boolean; Ticks: QWord);
var
  T: Int64;
begin
  T := WsmCivilToUnix(Rtc);
  if LocalClock then
  begin
    { Спершу літній зсув: у подвоєну осінню годину беремо перше її проходження. }
    if WsmKyivOffsetMin(T - 180 * 60) = 180 then
      T := T - 180 * 60
    else
      T := T - 120 * 60;
  end;
  BaseUtc := T;
  BaseMs := WsmTicksToMs(Ticks);
  Known := True;
end;

function WsmTimeKnown: Boolean;
begin
  WsmTimeKnown := Known;
end;

function WsmTimeUtc(Ticks: QWord): Int64;
begin
  WsmTimeUtc := BaseUtc + Int64((WsmTicksToMs(Ticks) - BaseMs) div 1000);
end;

function WsmTimeLocal(Ticks: QWord; var C: TWsmCivil; var OffsetMin: LongInt): Boolean;
var
  Utc: Int64;
begin
  WsmTimeLocal := Known;
  if not Known then
  begin
    OffsetMin := 0;
    C.Year := 0; C.Month := 0; C.Day := 0; C.Hour := 0; C.Min := 0; C.Sec := 0;
    Exit;
  end;
  Utc := WsmTimeUtc(Ticks);
  OffsetMin := WsmZoneOffsetMin(Utc);
  WsmUnixToCivil(Utc + OffsetMin * 60, C);
end;

end.
