{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Геометричний контракт камери масштабованого простору.

  Це ЛИШЕ перетворення координат. Ні вікон, ні малювання, ні полотна -
  щоб контракт можна було перевірити селфтестом без інтерфейсу.

  Детермінованість: усе ціле. Масштаб - Q16.16 (65536 = 1.0). Жодної
  рухомої коми: результат мусить бути однаковий на host і в ядрі.

  Fail-closed: некоректний масштаб або переповнення відхиляються, і
  стан НЕ змінюється частково.
}
unit vy_space;
{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

const
  { Q16.16: 65536 = 1.0 }
  SpaceScaleOne = 65536;

  { Межі масштабу: 1/16 .. 16x. Поза ними - відмова, не обрізання:
    тихе обрізання сховало б помилку виклику. }
  SpaceScaleMin = 65536 div 16;
  SpaceScaleMax = 65536 * 16;

type
  TCamera = record
    CamX, CamY: LongInt;   { центр огляду у світі }
    Scale: LongInt;        { Q16.16 }
  end;

{ Чи припустимий масштаб. }
function SpaceScaleValid(Scale: LongInt): Boolean;

{ Створити камеру. False - якщо масштаб поза межами; тоді C не чіпаємо. }
function SpaceMake(CamX, CamY, Scale: LongInt; var C: TCamera): Boolean;

{ Світ -> екран. False - якщо результат не вміщається в LongInt. }
function SpaceWorldToScreen(const C: TCamera; WX, WY: LongInt;
  var SX, SY: LongInt): Boolean;

{ Екран -> світ. False - якщо результат не вміщається в LongInt. }
function SpaceScreenToWorld(const C: TCamera; SX, SY: LongInt;
  var WX, WY: LongInt): Boolean;

{ Змінити масштаб так, щоб точка світу під екраном (SX, SY) лишилась
  під ним самим. False - якщо масштаб некоректний або переповнення;
  тоді R = C, тобто жодної часткової зміни. }
function SpaceZoomAt(const C: TCamera; SX, SY, NewScale: LongInt;
  var R: TCamera): Boolean;

implementation

function SpaceScaleValid(Scale: LongInt): Boolean;
begin
  SpaceScaleValid := (Scale >= SpaceScaleMin) and (Scale <= SpaceScaleMax);
end;

function SpaceMake(CamX, CamY, Scale: LongInt; var C: TCamera): Boolean;
begin
  if not SpaceScaleValid(Scale) then
    begin SpaceMake := False; Exit; end;
  C.CamX := CamX;
  C.CamY := CamY;
  C.Scale := Scale;
  SpaceMake := True;
end;

function SpaceWorldToScreen(const C: TCamera; WX, WY: LongInt;
  var SX, SY: LongInt): Boolean;
var
  DX, DY: Int64;
begin
  DX := (Int64(WX) - Int64(C.CamX)) * Int64(C.Scale);
  DY := (Int64(WY) - Int64(C.CamY)) * Int64(C.Scale);
  { Округлення до найближчого: додаємо половину перед зсувом, щоб
    додатні й від'ємні значення округлювались однаково. }
  if DX >= 0 then DX := (DX + SpaceScaleOne div 2) div SpaceScaleOne
  else DX := -((-DX + SpaceScaleOne div 2) div SpaceScaleOne);
  if DY >= 0 then DY := (DY + SpaceScaleOne div 2) div SpaceScaleOne
  else DY := -((-DY + SpaceScaleOne div 2) div SpaceScaleOne);
  if (DX < Low(LongInt)) or (DX > High(LongInt)) or
     (DY < Low(LongInt)) or (DY > High(LongInt)) then
    begin SpaceWorldToScreen := False; Exit; end;
  SX := LongInt(DX);
  SY := LongInt(DY);
  SpaceWorldToScreen := True;
end;

function SpaceScreenToWorld(const C: TCamera; SX, SY: LongInt;
  var WX, WY: LongInt): Boolean;
var
  WX64, WY64: Int64;
begin
  WX64 := Int64(C.CamX) + (Int64(SX) * SpaceScaleOne) div Int64(C.Scale);
  WY64 := Int64(C.CamY) + (Int64(SY) * SpaceScaleOne) div Int64(C.Scale);
  if (WX64 < Low(LongInt)) or (WX64 > High(LongInt)) or
     (WY64 < Low(LongInt)) or (WY64 > High(LongInt)) then
    begin SpaceScreenToWorld := False; Exit; end;
  WX := LongInt(WX64);
  WY := LongInt(WY64);
  SpaceScreenToWorld := True;
end;

function SpaceZoomAt(const C: TCamera; SX, SY, NewScale: LongInt;
  var R: TCamera): Boolean;
var
  WX, WY: LongInt;
  CamX64, CamY64: Int64;
begin
  { Спершу - відмова без жодних змін. }
  R := C;
  if not SpaceScaleValid(NewScale) then
    begin SpaceZoomAt := False; Exit; end;
  if not SpaceScreenToWorld(C, SX, SY, WX, WY) then
    begin SpaceZoomAt := False; Exit; end;
  { Хочемо: (WX - CamX') * NewScale / One = SX }
  CamX64 := Int64(WX) - (Int64(SX) * SpaceScaleOne) div Int64(NewScale);
  CamY64 := Int64(WY) - (Int64(SY) * SpaceScaleOne) div Int64(NewScale);
  if (CamX64 < Low(LongInt)) or (CamX64 > High(LongInt)) or
     (CamY64 < Low(LongInt)) or (CamY64 > High(LongInt)) then
    begin SpaceZoomAt := False; Exit; end;
  R.CamX := LongInt(CamX64);
  R.CamY := LongInt(CamY64);
  R.Scale := NewScale;
  SpaceZoomAt := True;
end;

end.
