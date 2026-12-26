{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Простій: коли гасити екран і коли ховати вказівник. Чистий модуль без
  малювання: спільний для ядра й хоста, перевіряється самотестом.
  Це не замок: згаслий екран повертає будь-яка дія, без запиту. }
unit vy_idle;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

interface

const
  IdleChoiceCount = 4;
  IdleChoices: array[0..IdleChoiceCount - 1] of LongInt = (0, 5, 10, 30);   { хвилини; 0 ніколи }

var
  IdleMinutes: LongInt = 10;

type
  TIdle = record
    LastUs: Int64;
    Blank: Boolean;            { екран згашено }
    PointerHidden: Boolean;    { людина друкує }
  end;

procedure IdleStart(out S: TIdle; NowUs: Int64);
{ Дія людини. True: вона лише розбудила екран і далі йти не повинна. }
function IdleEvent(var S: TIdle; Kind: LongInt; NowUs: Int64): Boolean;
{ True рівно один раз: пора гасити. }
function IdleTick(var S: TIdle; NowUs: Int64): Boolean;

implementation

uses
  vy_events;

procedure IdleStart(out S: TIdle; NowUs: Int64);
begin
  S.LastUs := NowUs;
  S.Blank := False;
  S.PointerHidden := False;
end;

function IdleEvent(var S: TIdle; Kind: LongInt; NowUs: Int64): Boolean;
begin
  Result := False;
  if Kind < 0 then
    Exit;
  S.LastUs := NowUs;
  S.PointerHidden := (Kind = evKey) and not S.Blank;
  Result := S.Blank;
  S.Blank := False;
end;

function IdleTick(var S: TIdle; NowUs: Int64): Boolean;
begin
  Result := (IdleMinutes > 0) and not S.Blank and
    (NowUs - S.LastUs >= Int64(IdleMinutes) * 60000000);
  if Result then
    S.Blank := True;
end;

end.
