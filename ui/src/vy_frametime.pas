{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Лічильник часу кадру (ADR 0023). Кадр це малювання пошкодженої області й виведення на екран.
  Оболонка міряє його монотонним годинником у мікросекундах і дописує сюди; сторінка
  "Налаштування -> Кадр" показує останній, середній і найгірший час за останні FtRing кадрів
  і скільки з них не вклалися в бюджет (16,7 мс, тобто 60 кадрів на секунду). Нічого не
  надсилається й не зберігається: лічильник живе, поки працює система.
}
unit vy_frametime;

{$mode fpc}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

interface

const
  FtRing = 120;              { скільки останніх кадрів пам'ятаємо }
  FtBudgetUs = 16667;        { бюджет кадра, мікросекунд }

{ Монотонний час у мікросекундах; нуль у довільний момент. }
function FtNowUs: Int64;

type
  TFtClockUs = function: Int64;

{ Де системного годинника нема (ядро), його дає той, хто має таймер. }
procedure FtSetClock(Clock: TFtClockUs);
procedure FtReset;
procedure FtRecord(Us: Int64);
function FtCount: LongInt;       { скільки кадрів у вікні (до FtRing) }
function FtTotal: Int64;         { скільки кадрів виміряно від скидання }
function FtLast: Int64;
function FtAvg: Int64;
function FtMax: Int64;
function FtOver: LongInt;        { у вікні кадрів понад бюджет }
{ Мікросекунди як "2,3 мс". }
function FtMs(Us: Int64): string;

implementation

uses
  vy_os
  {$IFDEF WINDOWS}, Windows{$ENDIF};

{$IFDEF UNIX}
type
  TFtSpec = record
    Sec: Int64;
    NSec: Int64;
  end;

function clock_gettime(Clk: LongInt; var Ts: TFtSpec): LongInt; cdecl; external 'c' name 'clock_gettime';
{$ENDIF}

var
  Ring: array[0..FtRing - 1] of Int64;
  RingN: LongInt = 0;          { заповнено }
  RingPos: LongInt = 0;        { куди писати далі }
  Total: Int64 = 0;
  LastUs: Int64 = 0;
  HostClock: TFtClockUs = nil;

procedure FtSetClock(Clock: TFtClockUs);
begin
  HostClock := Clock;
end;

function FtNowUs: Int64;
{$IFDEF UNIX}
var
  Ts: TFtSpec;
begin
  Result := 0;
  if clock_gettime(1, Ts) = 0 then      { CLOCK_MONOTONIC }
    Result := Ts.Sec * 1000000 + Ts.NSec div 1000;
end;
{$ELSE}
  { Не UNIX. Далі вкладений IFDEF, а не ELSEIF: FPC 3.2.2 на
    ELSEIF з DEFINED(...) відповідає "ENDIF without IF(N)DEF" і валить
    розбір усього юніта. Вкладений варіант працює скрізь.

    Увага: у коментарі тут навмисно немає долара з дужкою - FPC
    розпізнає директиви навіть усередині фігурних дужок, і такий
    коментар зламав би розбір так само. }
  {$IFDEF WINDOWS}
var
  C, Fq: Int64;
begin
  QueryPerformanceFrequency(Fq);
  QueryPerformanceCounter(C);
  if Fq <= 0 then
    Exit(0);
  Result := (C div Fq) * 1000000 + ((C mod Fq) * 1000000) div Fq;
end;
  {$ELSE}
begin
  { Ні UNIX, ні Windows - це ядро (-Tembedded): годинник дає FtSetClock.
    Без нього повертаємо 0, а не вигадуємо число, і не тягнемо Windows API. }
  if Assigned(HostClock) then
    Result := HostClock()
  else
    Result := 0;
end;
  {$ENDIF}
{$ENDIF}

procedure FtReset;
begin
  RingN := 0;
  RingPos := 0;
  Total := 0;
  LastUs := 0;
end;

procedure FtRecord(Us: Int64);
begin
  if Us < 0 then
    Us := 0;
  Ring[RingPos] := Us;
  RingPos := (RingPos + 1) mod FtRing;
  if RingN < FtRing then
    Inc(RingN);
  Inc(Total);
  LastUs := Us;
end;

function FtCount: LongInt;
begin
  Result := RingN;
end;

function FtTotal: Int64;
begin
  Result := Total;
end;

function FtLast: Int64;
begin
  Result := LastUs;
end;

function FtAvg: Int64;
var
  I: LongInt;
  S: Int64;
begin
  if RingN = 0 then
    Exit(0);
  S := 0;
  for I := 0 to RingN - 1 do
    S := S + Ring[I];
  Result := S div RingN;
end;

function FtMax: Int64;
var
  I: LongInt;
begin
  Result := 0;
  for I := 0 to RingN - 1 do
    if Ring[I] > Result then
      Result := Ring[I];
end;

function FtOver: LongInt;
var
  I: LongInt;
begin
  Result := 0;
  for I := 0 to RingN - 1 do
    if Ring[I] > FtBudgetUs then
      Inc(Result);
end;

function FtMs(Us: Int64): string;
var
  T: Int64;
begin
  T := (Us + 50) div 100;                 { десяті частки мілісекунди }
  Result := OsIntToStr(T div 10) + ',' + OsIntToStr(T mod 10) + ' мс';
end;

end.
