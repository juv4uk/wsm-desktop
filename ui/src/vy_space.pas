{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Просторова камера ZUI (issue #1942).

  Чистий геометричний контракт: жодних залежностей від UI, SysUtils,
  файлової системи чи апаратного бекенда. Той самий модуль придатний
  для host і kernel.

  Координати world/screen та обидва початки — LongInt. Масштаб — Q16.16
  у додатному обмеженому діапазоні 1/256 .. 256. Перетворення округлюють
  до найближчого цілого; рівно половинні значення — від нуля.

  Під час zoom змінюється ScreenOrigin, а WorldOrigin залишається
  незмінним. Це зберігає точку світу, визначену під курсором до zoom,
  точно під тим самим пікселем після нього. Всі операції будують
  тимчасовий результат і записують його лише після повної перевірки.
}
unit vy_space;

{$mode objfpc}{$H+}

interface

const
  SpaceScaleFractionBits = 16;
  SpaceScaleOne = 1 shl SpaceScaleFractionBits;
  SpaceScaleMin = SpaceScaleOne div 256;
  SpaceScaleMax = SpaceScaleOne * 256;

type
  TSpacePoint = record
    X, Y: LongInt;
  end;

  TSpaceCamera = record
    WorldOrigin: TSpacePoint;
    ScreenOrigin: TSpacePoint;
    ScaleQ16: LongInt;
  end;

function SpaceScaleValid(ScaleQ16: LongInt): Boolean;
function SpaceCameraValid(const Camera: TSpaceCamera): Boolean;

{ Успішне перетворення записує обидві координати. На відмові Screen
  залишається незмінним. }
function SpaceWorldToScreen(const Camera: TSpaceCamera;
  const World: TSpacePoint; var Screen: TSpacePoint): Boolean;

{ На відмові World залишається незмінним. }
function SpaceScreenToWorld(const Camera: TSpaceCamera;
  const Screen: TSpacePoint; var World: TSpacePoint): Boolean;

{ Змінює масштаб відносно пікселя AnchorScreen. Точка світу, яка була
  під ним до zoom, після успіху відображається в той самий піксель.
  Некоректний масштаб або переповнення не змінюють Camera. }
function SpaceCameraZoomAt(var Camera: TSpaceCamera;
  NewScaleQ16: LongInt; const AnchorScreen: TSpacePoint): Boolean;

{ Консервативна межа похибки для циклу screen -> world -> screen,
  у пікселях. -1 означає некоректний масштаб. }
function SpaceRoundTripErrorBound(ScaleQ16: LongInt): LongInt;
function SpaceWorldRoundTripErrorBound(ScaleQ16: LongInt): LongInt;

implementation

function SpaceScaleValid(ScaleQ16: LongInt): Boolean;
begin
  Result := (ScaleQ16 >= SpaceScaleMin) and
    (ScaleQ16 <= SpaceScaleMax);
end;

function SpaceCameraValid(const Camera: TSpaceCamera): Boolean;
begin
  Result := SpaceScaleValid(Camera.ScaleQ16);
end;

{ Denominator must be positive. All callers bound the numerator below
  2^63, so negating a negative numerator is safe. Ties go away from zero. }
function DivideRoundNearest(Numerator, Denominator: Int64): Int64;
var
  Half: Int64;
begin
  Half := Denominator div 2;
  if Numerator < 0 then
    Result := - ((-Numerator + Half) div Denominator)
  else
    Result := (Numerator + Half) div Denominator;
end;

function ToLongInt(Value: Int64; var Target: LongInt): Boolean;
begin
  if (Value < Low(LongInt)) or (Value > High(LongInt)) then
    Exit(False);
  Target := LongInt(Value);
  Result := True;
end;

function WorldAxisToScreen(World, WorldOrigin, ScreenOrigin,
  ScaleQ16: LongInt; var Screen: LongInt): Boolean;
var
  Delta, Scaled, PixelOffset, Value: Int64;
begin
  Delta := Int64(World) - Int64(WorldOrigin);
  { |Delta| <= 2^32-1 and ScaleQ16 <= 2^24; product fits Int64. }
  Scaled := Delta * Int64(ScaleQ16);
  PixelOffset := DivideRoundNearest(Scaled, SpaceScaleOne);
  Value := Int64(ScreenOrigin) + PixelOffset;
  Result := ToLongInt(Value, Screen);
end;

function ScreenAxisToWorld(Screen, ScreenOrigin, WorldOrigin,
  ScaleQ16: LongInt; var World: LongInt): Boolean;
var
  Delta, Scaled, WorldOffset, Value: Int64;
begin
  Delta := Int64(Screen) - Int64(ScreenOrigin);
  { |Delta| <= 2^32-1; multiplying by 2^16 fits Int64. }
  Scaled := Delta * SpaceScaleOne;
  WorldOffset := DivideRoundNearest(Scaled, Int64(ScaleQ16));
  Value := Int64(WorldOrigin) + WorldOffset;
  Result := ToLongInt(Value, World);
end;

function ScreenOriginForAnchor(AnchorWorld, WorldOrigin, AnchorScreen,
  ScaleQ16: LongInt; var ScreenOrigin: LongInt): Boolean;
var
  Delta, Scaled, PixelOffset, Value: Int64;
begin
  Delta := Int64(AnchorWorld) - Int64(WorldOrigin);
  Scaled := Delta * Int64(ScaleQ16);
  PixelOffset := DivideRoundNearest(Scaled, SpaceScaleOne);
  Value := Int64(AnchorScreen) - PixelOffset;
  Result := ToLongInt(Value, ScreenOrigin);
end;

function SpaceWorldToScreen(const Camera: TSpaceCamera;
  const World: TSpacePoint; var Screen: TSpacePoint): Boolean;
var
  Candidate: TSpacePoint;
begin
  if not SpaceCameraValid(Camera) then
    Exit(False);
  if not WorldAxisToScreen(World.X, Camera.WorldOrigin.X,
      Camera.ScreenOrigin.X, Camera.ScaleQ16, Candidate.X) then
    Exit(False);
  if not WorldAxisToScreen(World.Y, Camera.WorldOrigin.Y,
      Camera.ScreenOrigin.Y, Camera.ScaleQ16, Candidate.Y) then
    Exit(False);
  Screen := Candidate;
  Result := True;
end;

function SpaceScreenToWorld(const Camera: TSpaceCamera;
  const Screen: TSpacePoint; var World: TSpacePoint): Boolean;
var
  Candidate: TSpacePoint;
begin
  if not SpaceCameraValid(Camera) then
    Exit(False);
  if not ScreenAxisToWorld(Screen.X, Camera.ScreenOrigin.X,
      Camera.WorldOrigin.X, Camera.ScaleQ16, Candidate.X) then
    Exit(False);
  if not ScreenAxisToWorld(Screen.Y, Camera.ScreenOrigin.Y,
      Camera.WorldOrigin.Y, Camera.ScaleQ16, Candidate.Y) then
    Exit(False);
  World := Candidate;
  Result := True;
end;

function SpaceCameraZoomAt(var Camera: TSpaceCamera;
  NewScaleQ16: LongInt; const AnchorScreen: TSpacePoint): Boolean;
var
  AnchorWorld: TSpacePoint;
  Candidate: TSpaceCamera;
  CheckScreen: TSpacePoint;
begin
  if not SpaceCameraValid(Camera) or not SpaceScaleValid(NewScaleQ16) then
    Exit(False);
  if NewScaleQ16 = Camera.ScaleQ16 then
    Exit(True);
  if not SpaceScreenToWorld(Camera, AnchorScreen, AnchorWorld) then
    Exit(False);

  Candidate := Camera;
  Candidate.ScaleQ16 := NewScaleQ16;
  if not ScreenOriginForAnchor(AnchorWorld.X, Candidate.WorldOrigin.X,
      AnchorScreen.X, NewScaleQ16, Candidate.ScreenOrigin.X) then
    Exit(False);
  if not ScreenOriginForAnchor(AnchorWorld.Y, Candidate.WorldOrigin.Y,
      AnchorScreen.Y, NewScaleQ16, Candidate.ScreenOrigin.Y) then
    Exit(False);

  { Перевірка постумови до коміту стану: якір мусить повернутися
    в початковий піксель обома осями. }
  if not SpaceWorldToScreen(Candidate, AnchorWorld, CheckScreen) then
    Exit(False);
  if (CheckScreen.X <> AnchorScreen.X) or
     (CheckScreen.Y <> AnchorScreen.Y) then
    Exit(False);

  Camera := Candidate;
  Result := True;
end;

function SpaceRoundTripErrorBound(ScaleQ16: LongInt): LongInt;
begin
  if not SpaceScaleValid(ScaleQ16) then
    Exit(-1);
  { inverse rounds by <= 1/2 world unit, then forward scales that error
    and rounds by <= 1/2 pixel: floor(scale/2 + 1/2). }
  Result := LongInt((Int64(ScaleQ16) + SpaceScaleOne) div
    (2 * Int64(SpaceScaleOne)));
end;

function SpaceWorldRoundTripErrorBound(ScaleQ16: LongInt): LongInt;
begin
  if not SpaceScaleValid(ScaleQ16) then
    Exit(-1);
  { forward rounds by <= 1/2 pixel, then inverse scales that error
    and rounds by <= 1/2 world unit: floor(1/(2*scale) + 1/2). }
  Result := LongInt((Int64(SpaceScaleOne) + ScaleQ16) div
    (2 * Int64(ScaleQ16)));
end;

end.
