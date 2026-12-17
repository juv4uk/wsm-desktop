{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Контракт камери масштабованого простору (#1942).

  Лише геометрія. Жодного вікна, жодного обʼєкта, жодного стану
  програм: світ ↔ екран і масштаб навколо якоря.

  Числа цілі. Масштаб — Q16.16: 65536 = 1.0. Рухомої коми немає
  ніде, бо цей модуль спільний для хоста й ядра, а поведінка має
  бути однакова на обох.

  Fail-closed: некоректний масштаб або переповнення відхиляються
  БЕЗ часткової зміни стану. Камера або змінилась повністю, або
  лишилась як була. }

unit vy_space;

{$mode objfpc}{$H+}

interface

const
  { Q16.16: одна одиниця світу в одиницях екрана. }
  SpaceOne = 65536;

  { Межі масштабу: 1/8 … 32. Поза ними — відмова, а не обрізання. }
  SpaceScaleMin = SpaceOne div 8;
  SpaceScaleMax = SpaceOne * 32;

type
  TCamera = record
    Scale: LongInt;      { Q16.16 }
    OriginX, OriginY: LongInt;  { точка світу, що лежить в екранному (0,0) }
  end;

{ Створює камеру. False — якщо масштаб поза межами. }
function SpaceInit(out C: TCamera; Scale: LongInt): Boolean;

{ Світ -> екран. False — якщо переповнення. }
function SpaceWorldToScreen(const C: TCamera; WX, WY: LongInt;
  out SX, SY: LongInt): Boolean;

{ Екран -> світ. False — якщо переповнення. }
function SpaceScreenToWorld(const C: TCamera; SX, SY: LongInt;
  out WX, WY: LongInt): Boolean;

{ Змінює масштаб так, щоб точка світу під екраном (SX,SY) лишилась
  під ним. False — і камера НЕ змінена. }
function SpaceZoomAt(var C: TCamera; NewScale, SX, SY: LongInt): Boolean;

{ Чи масштаб у межах. }
function SpaceScaleValid(Scale: LongInt): Boolean;

implementation

const
  LongMin = Low(LongInt);
  LongMax = High(LongInt);

function SpaceScaleValid(Scale: LongInt): Boolean;
begin
  Result := (Scale >= SpaceScaleMin) and (Scale <= SpaceScaleMax);
end;

function SpaceInit(out C: TCamera; Scale: LongInt): Boolean;
begin
  Result := SpaceScaleValid(Scale);
  if not Result then Exit;
  C.Scale := Scale;
  C.OriginX := 0;
  C.OriginY := 0;
end;

function SpaceWorldToScreen(const C: TCamera; WX, WY: LongInt;
  out SX, SY: LongInt): Boolean;
var
  DX, DY, VX, VY: Int64;
begin
  Result := False;
  SX := 0;
  SY := 0;
  if not SpaceScaleValid(C.Scale) then Exit;

  DX := Int64(WX) - Int64(C.OriginX);
  DY := Int64(WY) - Int64(C.OriginY);
  VX := (DX * SpaceOne) div C.Scale;
  VY := (DY * SpaceOne) div C.Scale;

  if (VX < LongMin) or (VX > LongMax) or
     (VY < LongMin) or (VY > LongMax) then Exit;

  SX := LongInt(VX);
  SY := LongInt(VY);
  Result := True;
end;

function SpaceScreenToWorld(const C: TCamera; SX, SY: LongInt;
  out WX, WY: LongInt): Boolean;
var
  VX, VY: Int64;
begin
  Result := False;
  WX := 0;
  WY := 0;
  if not SpaceScaleValid(C.Scale) then Exit;

  VX := Int64(C.OriginX) + (Int64(SX) * C.Scale) div SpaceOne;
  VY := Int64(C.OriginY) + (Int64(SY) * C.Scale) div SpaceOne;

  if (VX < LongMin) or (VX > LongMax) or
     (VY < LongMin) or (VY > LongMax) then Exit;

  WX := LongInt(VX);
  WY := LongInt(VY);
  Result := True;
end;

function SpaceZoomAt(var C: TCamera; NewScale, SX, SY: LongInt): Boolean;
var
  WX, WY: LongInt;
  NX, NY, OX, OY: Int64;
  Tmp: TCamera;
begin
  Result := False;
  if not SpaceScaleValid(NewScale) then Exit;
  if not SpaceScaleValid(C.Scale) then Exit;
  { Світ під курсором ДО зміни. }
  if not SpaceScreenToWorld(C, SX, SY, WX, WY) then Exit;

  { Новий початок: та сама точка світу має лягти під той самий екран. }
  OX := Int64(WX) - (Int64(SX) * NewScale) div SpaceOne;
  OY := Int64(WY) - (Int64(SY) * NewScale) div SpaceOne;
  if (OX < LongMin) or (OX > LongMax) or
     (OY < LongMin) or (OY > LongMax) then Exit;

  { Пишемо в тимчасову і лише потім — усе або нічого. }
  Tmp.Scale := NewScale;
  Tmp.OriginX := LongInt(OX);
  Tmp.OriginY := LongInt(OY);
  C := Tmp;
  Result := True;
end;

end.
