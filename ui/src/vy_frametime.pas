{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Л╕чильник часу кадру (ADR 0023). Кадр це малювання пошкоджено╖ област╕ й виведення на екран.
  Оболонка м╕ря╓ його монотонним годинником у м╕кросекундах ╕ допису╓ сюди; стор╕нка
  "Налаштування -> Кадр" показу╓ останн╕й, середн╕й ╕ найг╕рший час за останн╕ FtRing кадр╕в
  ╕ ск╕льки з них не вклалися в бюджет (16,7 мс, тобто 60 кадр╕в на секунду). Н╕чого не
  надсила╓ться й не збер╕га╓ться: л╕чильник живе, поки працю╓ система.
}
unit vy_frametime;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

const
  FtRing = 120;              { ск╕льки останн╕х кадр╕в пам'ята╓мо }
  FtBudgetUs = 16667;        { бюджет кадра, м╕кросекунд }

{ Монотонний час у м╕кросекундах; нуль у дов╕льний момент. }
function FtNowUs: Int64;
procedure FtReset;
procedure FtRecord(Us: Int64);
function FtCount: LongInt;       { ск╕льки кадр╕в у в╕кн╕ (до FtRing) }
function FtTotal: Int64;         { ск╕льки кадр╕в вим╕ряно в╕д скидання }
function FtLast: Int64;
function FtAvg: Int64;
function FtMax: Int64;
function FtOver: LongInt;        { у в╕кн╕ кадр╕в понад бюджет }
{ М╕кросекунди як "2,3 мс". }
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
  RingPos: LongInt = 0;        { куди писати дал╕ }
  Total: Int64 = 0;
  LastUs: Int64 = 0;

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
  { Не UNIX. Дал╕ вкладений IFDEF, а не ELSEIF: FPC 3.2.2 на
    ELSEIF з DEFINED(...) в╕дпов╕да╓ "ENDIF without IF(N)DEF" ╕ валить
    розб╕р усього юн╕та. Вкладений вар╕ант працю╓ скр╕зь.

    Увага: у коментар╕ тут навмисно нема╓ долара з дужкою - FPC
    розп╕зна╓ директиви нав╕ть усередин╕ ф╕гурних дужок, ╕ такий
    коментар зламав би розб╕р так само. }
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
  { Н╕ UNIX, н╕ Windows - це ядро (-Tembedded). Годинника тут ще нема╓:
    в╕н прийде з K1 (#1324), PIT. Поверта╓мо 0, а не вигаду╓мо число,
    ╕ не тягнемо Windows API, якого в ядр╕ нема╓. }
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
  T := (Us + 50) div 100;                 { десят╕ частки м╕л╕секунди }
  Result := OsIntToStr(T div 10) + ',' + OsIntToStr(T mod 10) + ' мс';
end;

end.
