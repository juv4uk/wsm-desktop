{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Просторова камера для предметного світу «Вишні».

  Координати OriginX/OriginY — світова точка у верхньому лівому куті
  екрана. На рівні Zoom один екранний піксель відповідає 2^Zoom
  світовим одиницям. Модуль не знає про вікна, framebuffer або ОС.

  Усі перетворення цілочисельні. Негативне ділення округлюється до
  мінус нескінченності, щоб сусідні світові комірки не стрибали через
  нуль. Операції, які переповнюють Int64 або порушують межі масштабу,
  відхиляються без часткового запису.
}
unit vy_space;

{$mode objfpc}{$H+}

interface

const
  SpaceZoomMin = 0;
  SpaceZoomMax = 21;

type
  TSpaceCamera = record
    OriginX, OriginY: Int64;
    Zoom: LongInt;
  end;

function SpaceCameraInit(var Camera: TSpaceCamera;
  OriginX, OriginY: Int64; Zoom: LongInt): Boolean;
function SpaceCameraValid(const Camera: TSpaceCamera): Boolean;

{ Екранна точка -> світова точка. (0,0) це верхній лівий кут. }
function SpaceScreenToWorld(const Camera: TSpaceCamera;
  ScreenX, ScreenY: LongInt; out WorldX, WorldY: Int64): Boolean;

{ Світова точка -> екранна; координати поза LongInt відхиляються. }
function SpaceWorldToScreen(const Camera: TSpaceCamera;
  WorldX, WorldY: Int64; out ScreenX, ScreenY: LongInt): Boolean;

{ Перетягування порожнього полотна рухає світ разом із вказівником. }
function SpacePanByScreen(var Camera: TSpaceCamera;
  DeltaX, DeltaY: LongInt): Boolean;

{ Зміна масштабу зберігає світову точку під екранним вказівником. }
function SpaceZoomAt(var Camera: TSpaceCamera;
  ScreenX, ScreenY, NewZoom: LongInt): Boolean;

implementation

function ScaleForZoom(Zoom: LongInt): Int64;
begin
  Result := Int64(1) shl Zoom;
end;

function SafeAdd(const A, B: Int64; out Value: Int64): Boolean;
begin
  Result := False;
  if (B > 0) and (A > High(Int64) - B) then
    Exit;
  if (B < 0) and (A < Low(Int64) - B) then
    Exit;
  Value := A + B;
  Result := True;
end;

function SafeSub(const A, B: Int64; out Value: Int64): Boolean;
begin
  Result := False;
  if (B > 0) and (A < Low(Int64) + B) then
    Exit;
  if (B < 0) and (A > High(Int64) + B) then
    Exit;
  Value := A - B;
  Result := True;
end;

function FloorDiv(const Value, Divisor: Int64): Int64;
begin
  Result := Value div Divisor;
  if (Value mod Divisor) < 0 then
    Dec(Result);
end;

function SpaceCameraValid(const Camera: TSpaceCamera): Boolean;
begin
  Result := (Camera.Zoom >= SpaceZoomMin) and
    (Camera.Zoom <= SpaceZoomMax);
end;

function SpaceCameraInit(var Camera: TSpaceCamera;
  OriginX, OriginY: Int64; Zoom: LongInt): Boolean;
var
  Next: TSpaceCamera;
begin
  Result := False;
  if (Zoom < SpaceZoomMin) or (Zoom > SpaceZoomMax) then
    Exit;
  Next.OriginX := OriginX;
  Next.OriginY := OriginY;
  Next.Zoom := Zoom;
  Camera := Next;
  Result := True;
end;

function SpaceScreenToWorld(const Camera: TSpaceCamera;
  ScreenX, ScreenY: LongInt; out WorldX, WorldY: Int64): Boolean;
var
  Scale, OffsetX, OffsetY, NextX, NextY: Int64;
begin
  WorldX := 0;
  WorldY := 0;
  Result := False;
  if not SpaceCameraValid(Camera) then
    Exit;

  Scale := ScaleForZoom(Camera.Zoom);
  OffsetX := Int64(ScreenX) * Scale;
  OffsetY := Int64(ScreenY) * Scale;
  if not SafeAdd(Camera.OriginX, OffsetX, NextX) then
    Exit;
  if not SafeAdd(Camera.OriginY, OffsetY, NextY) then
    Exit;

  WorldX := NextX;
  WorldY := NextY;
  Result := True;
end;

function SpaceWorldToScreen(const Camera: TSpaceCamera;
  WorldX, WorldY: Int64; out ScreenX, ScreenY: LongInt): Boolean;
var
  Scale, DeltaX, DeltaY, NextX, NextY: Int64;
begin
  ScreenX := 0;
  ScreenY := 0;
  Result := False;
  if not SpaceCameraValid(Camera) then
    Exit;
  if not SafeSub(WorldX, Camera.OriginX, DeltaX) then
    Exit;
  if not SafeSub(WorldY, Camera.OriginY, DeltaY) then
    Exit;

  Scale := ScaleForZoom(Camera.Zoom);
  NextX := FloorDiv(DeltaX, Scale);
  NextY := FloorDiv(DeltaY, Scale);
  if (NextX < Low(LongInt)) or (NextX > High(LongInt)) then
    Exit;
  if (NextY < Low(LongInt)) or (NextY > High(LongInt)) then
    Exit;

  ScreenX := LongInt(NextX);
  ScreenY := LongInt(NextY);
  Result := True;
end;

function SpacePanByScreen(var Camera: TSpaceCamera;
  DeltaX, DeltaY: LongInt): Boolean;
var
  Scale, OffsetX, OffsetY, NextX, NextY: Int64;
  Next: TSpaceCamera;
begin
  Result := False;
  if not SpaceCameraValid(Camera) then
    Exit;

  Scale := ScaleForZoom(Camera.Zoom);
  OffsetX := Int64(DeltaX) * Scale;
  OffsetY := Int64(DeltaY) * Scale;
  if not SafeSub(Camera.OriginX, OffsetX, NextX) then
    Exit;
  if not SafeSub(Camera.OriginY, OffsetY, NextY) then
    Exit;

  Next := Camera;
  Next.OriginX := NextX;
  Next.OriginY := NextY;
  Camera := Next;
  Result := True;
end;

function SpaceZoomAt(var Camera: TSpaceCamera;
  ScreenX, ScreenY, NewZoom: LongInt): Boolean;
var
  AnchorX, AnchorY, Scale, OffsetX, OffsetY: Int64;
  NextX, NextY: Int64;
  Next: TSpaceCamera;
begin
  Result := False;
  if not SpaceCameraValid(Camera) then
    Exit;
  if (NewZoom < SpaceZoomMin) or (NewZoom > SpaceZoomMax) then
    Exit;
  if NewZoom = Camera.Zoom then
  begin
    Result := True;
    Exit;
  end;

  if not SpaceScreenToWorld(Camera, ScreenX, ScreenY, AnchorX, AnchorY) then
    Exit;

  Scale := ScaleForZoom(NewZoom);
  OffsetX := Int64(ScreenX) * Scale;
  OffsetY := Int64(ScreenY) * Scale;
  if not SafeSub(AnchorX, OffsetX, NextX) then
    Exit;
  if not SafeSub(AnchorY, OffsetY, NextY) then
    Exit;

  Next := Camera;
  Next.OriginX := NextX;
  Next.OriginY := NextY;
  Next.Zoom := NewZoom;
  Camera := Next;
  Result := True;
end;

end.
