{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Геометричний контракт камери масштабованого простору.

  Це ЛИШЕ перетворення координат. Н╕ в╕кон, н╕ малювання, н╕ полотна -
  щоб контракт можна було перев╕рити селфтестом без ╕нтерфейсу.

  Детерм╕нован╕сть: усе ц╕ле. Масштаб - Q16.16 (65536 = 1.0). Жодно╖
  рухомо╖ коми: результат мусить бути однаковий на host ╕ в ядр╕.

  Fail-closed: некоректний масштаб або переповнення в╕дхиляються, ╕
  стан НЕ зм╕ню╓ться частково.
}
unit vy_space;
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

const
  { Q16.16: 65536 = 1.0 }
  SpaceScaleOne = 65536;

  { Меж╕ масштабу: 1/16 .. 16x. Поза ними - в╕дмова, не обр╕зання:
    тихе обр╕зання сховало б помилку виклику. }
  SpaceScaleMin = 65536 div 16;
  SpaceScaleMax = 65536 * 16;

type
  TCamera = record
    CamX, CamY: LongInt;   { центр огляду у св╕т╕ }
    Scale: LongInt;        { Q16.16 }
  end;

{ Чи припустимий масштаб. }
function SpaceScaleValid(Scale: LongInt): Boolean;

{ Створити камеру. False - якщо масштаб поза межами; тод╕ C не ч╕па╓мо. }
function SpaceMake(CamX, CamY, Scale: LongInt; out C: TCamera): Boolean;

{ Св╕т -> екран. False - якщо результат не вм╕ща╓ться в LongInt. }
function SpaceWorldToScreen(const C: TCamera; WX, WY: LongInt;
  out SX, SY: LongInt): Boolean;

{ Екран -> св╕т. False - якщо результат не вм╕ща╓ться в LongInt. }
function SpaceScreenToWorld(const C: TCamera; SX, SY: LongInt;
  out WX, WY: LongInt): Boolean;

{ Зм╕нити масштаб так, щоб точка св╕ту п╕д екраном (SX, SY) лишилась
  п╕д ним самим. False - якщо масштаб некоректний або переповнення;
  тод╕ R = C, тобто жодно╖ частково╖ зм╕ни. }
function SpaceZoomAt(const C: TCamera; SX, SY, NewScale: LongInt;
  out R: TCamera): Boolean;

implementation

function SpaceScaleValid(Scale: LongInt): Boolean;
begin
  Result := (Scale >= SpaceScaleMin) and (Scale <= SpaceScaleMax);
end;

function SpaceMake(CamX, CamY, Scale: LongInt; out C: TCamera): Boolean;
begin
  if not SpaceScaleValid(Scale) then
    Exit(False);
  C.CamX := CamX;
  C.CamY := CamY;
  C.Scale := Scale;
  Result := True;
end;

function SpaceWorldToScreen(const C: TCamera; WX, WY: LongInt;
  out SX, SY: LongInt): Boolean;
var
  DX, DY: Int64;
begin
  DX := (Int64(WX) - Int64(C.CamX)) * Int64(C.Scale);
  DY := (Int64(WY) - Int64(C.CamY)) * Int64(C.Scale);
  { Округлення до найближчого: дода╓мо половину перед зсувом, щоб
    додатн╕ й в╕д'╓мн╕ значення округлювались однаково. }
  if DX >= 0 then DX := (DX + SpaceScaleOne div 2) div SpaceScaleOne
  else DX := -((-DX + SpaceScaleOne div 2) div SpaceScaleOne);
  if DY >= 0 then DY := (DY + SpaceScaleOne div 2) div SpaceScaleOne
  else DY := -((-DY + SpaceScaleOne div 2) div SpaceScaleOne);
  if (DX < Low(LongInt)) or (DX > High(LongInt)) or
     (DY < Low(LongInt)) or (DY > High(LongInt)) then
    Exit(False);
  SX := LongInt(DX);
  SY := LongInt(DY);
  Result := True;
end;

function SpaceScreenToWorld(const C: TCamera; SX, SY: LongInt;
  out WX, WY: LongInt): Boolean;
var
  WX64, WY64: Int64;
begin
  WX64 := Int64(C.CamX) + (Int64(SX) * SpaceScaleOne) div Int64(C.Scale);
  WY64 := Int64(C.CamY) + (Int64(SY) * SpaceScaleOne) div Int64(C.Scale);
  if (WX64 < Low(LongInt)) or (WX64 > High(LongInt)) or
     (WY64 < Low(LongInt)) or (WY64 > High(LongInt)) then
    Exit(False);
  WX := LongInt(WX64);
  WY := LongInt(WY64);
  Result := True;
end;

function SpaceZoomAt(const C: TCamera; SX, SY, NewScale: LongInt;
  out R: TCamera): Boolean;
var
  WX, WY: LongInt;
  CamX64, CamY64: Int64;
begin
  { Спершу - в╕дмова без жодних зм╕н. }
  R := C;
  if not SpaceScaleValid(NewScale) then
    Exit(False);
  if not SpaceScreenToWorld(C, SX, SY, WX, WY) then
    Exit(False);
  { Хочемо: (WX - CamX') * NewScale / One = SX }
  CamX64 := Int64(WX) - (Int64(SX) * SpaceScaleOne) div Int64(NewScale);
  CamY64 := Int64(WY) - (Int64(SY) * SpaceScaleOne) div Int64(NewScale);
  if (CamX64 < Low(LongInt)) or (CamX64 > High(LongInt)) or
     (CamY64 < Low(LongInt)) or (CamY64 > High(LongInt)) then
    Exit(False);
  R.CamX := LongInt(CamX64);
  R.CamY := LongInt(CamY64);
  R.Scale := NewScale;
  Result := True;
end;

end.
