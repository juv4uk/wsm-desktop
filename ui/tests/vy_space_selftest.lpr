{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест детермінованої геометрії просторової камери (#1942). }
program vy_space_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_space;

var
  Checks: LongInt;
  Failures: LongInt;

function Point(AX, AY: LongInt): TSpacePoint;
begin
  Result.X := AX;
  Result.Y := AY;
end;

function SamePoint(const A, B: TSpacePoint): Boolean;
begin
  Result := (A.X = B.X) and (A.Y = B.Y);
end;

function SameCamera(const A, B: TSpaceCamera): Boolean;
begin
  Result := SamePoint(A.WorldOrigin, B.WorldOrigin) and
    SamePoint(A.ScreenOrigin, B.ScreenOrigin) and
    (A.ScaleQ16 = B.ScaleQ16);
end;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('PASS ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

procedure TestRoundTripAtScale(ScaleQ16: LongInt; const Name: string);
var
  Camera: TSpaceCamera;
  Screen, World, Back: TSpacePoint;
  I: LongInt;
  Bound, ErrorX, ErrorY: Int64;
  Ok: Boolean;
begin
  Camera.WorldOrigin := Point(-33, 27);
  Camera.ScreenOrigin := Point(120, -80);
  Camera.ScaleQ16 := ScaleQ16;
  Bound := SpaceRoundTripErrorBound(ScaleQ16);
  Ok := Bound >= 0;

  for I := -250 to 250 do
  begin
    Screen := Point(I, -I - 17);
    if not SpaceScreenToWorld(Camera, Screen, World) then
      Ok := False
    else if not SpaceWorldToScreen(Camera, World, Back) then
      Ok := False
    else
    begin
      ErrorX := Abs(Int64(Back.X) - Screen.X);
      ErrorY := Abs(Int64(Back.Y) - Screen.Y);
      if (ErrorX > Bound) or (ErrorY > Bound) then
        Ok := False;
    end;
  end;

  Check(Name + ': screen/world round-trip у визначеній межі', Ok);
end;

procedure TestWorldRoundTripAtScale(ScaleQ16: LongInt; const Name: string);
var
  Camera: TSpaceCamera;
  World, Screen, Back: TSpacePoint;
  I: LongInt;
  Bound, ErrorX, ErrorY: Int64;
  Ok: Boolean;
begin
  Camera.WorldOrigin := Point(-33, 27);
  Camera.ScreenOrigin := Point(120, -80);
  Camera.ScaleQ16 := ScaleQ16;
  Bound := SpaceWorldRoundTripErrorBound(ScaleQ16);
  Ok := Bound >= 0;

  for I := -250 to 250 do
  begin
    World := Point(I, -I - 17);
    if not SpaceWorldToScreen(Camera, World, Screen) then
      Ok := False
    else if not SpaceScreenToWorld(Camera, Screen, Back) then
      Ok := False
    else
    begin
      ErrorX := Abs(Int64(Back.X) - World.X);
      ErrorY := Abs(Int64(Back.Y) - World.Y);
      if (ErrorX > Bound) or (ErrorY > Bound) then
        Ok := False;
    end;
  end;

  Check(Name + ': world/screen round-trip у визначеній межі', Ok);
end;

var
  Camera, Original: TSpaceCamera;
  World, Screen, Back: TSpacePoint;
  AnchorWorld: TSpacePoint;
  AnchorScreen: TSpacePoint;
  OverflowCamera: TSpaceCamera;

begin
  if (ParamCount <> 1) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_space_selftest --selftest');
    Halt(2);
  end;

  Checks := 0;
  Failures := 0;

  WriteLn('== Межі масштабу ==');
  Check('мінімальний масштаб дозволений', SpaceScaleValid(SpaceScaleMin));
  Check('максимальний масштаб дозволений', SpaceScaleValid(SpaceScaleMax));
  Check('масштаб нижче мінімуму відхиляється',
    not SpaceScaleValid(SpaceScaleMin - 1));
  Check('масштаб вище максимуму відхиляється',
    not SpaceScaleValid(SpaceScaleMax + 1));
  Check('нульовий масштаб відхиляється', not SpaceScaleValid(0));
  Check('від’ємний масштаб відхиляється', not SpaceScaleValid(-1));
  Check('межа похибки некоректного масштабу = -1',
    SpaceRoundTripErrorBound(0) = -1);

  WriteLn('== Двосторонні координати ==');
  Camera.WorldOrigin := Point(-50, 40);
  Camera.ScreenOrigin := Point(10, -20);
  Camera.ScaleQ16 := SpaceScaleOne;
  World := Point(-51, 42);
  Check('world → screen приймає від’ємні координати',
    SpaceWorldToScreen(Camera, World, Screen));
  Check('цілочислове відображення від’ємних координат',
    SamePoint(Screen, Point(9, -18)));
  Check('screen → world повертає ту саму точку',
    SpaceScreenToWorld(Camera, Screen, Back) and SamePoint(Back, World));

  WriteLn('== Round-trip та похибка ==');
  TestRoundTripAtScale(SpaceScaleMin, '1/256x');
  TestRoundTripAtScale(SpaceScaleOne div 2, '1/2x');
  TestRoundTripAtScale(SpaceScaleOne, '1x');
  TestRoundTripAtScale(SpaceScaleOne * 4, '4x');
  TestRoundTripAtScale(SpaceScaleMax, '256x');
  TestWorldRoundTripAtScale(SpaceScaleMin, '1/256x');
  TestWorldRoundTripAtScale(SpaceScaleOne div 2, '1/2x');
  TestWorldRoundTripAtScale(SpaceScaleOne, '1x');
  TestWorldRoundTripAtScale(SpaceScaleOne * 4, '4x');
  TestWorldRoundTripAtScale(SpaceScaleMax, '256x');

  WriteLn('== Відмова без часткового результату ==');
  Camera.ScaleQ16 := SpaceScaleMin - 1;
  Screen := Point(111, 222);
  Check('world → screen відхиляє некоректну камеру',
    not SpaceWorldToScreen(Camera, Point(1, 2), Screen));
  Check('world → screen не змінює результат на відмові',
    SamePoint(Screen, Point(111, 222)));

  Camera.ScaleQ16 := SpaceScaleMin;
  Camera.WorldOrigin := Point(0, 0);
  Camera.ScreenOrigin := Point(0, 0);
  World := Point(333, 444);
  Check('screen → world відхиляє переповнення координати',
    not SpaceScreenToWorld(Camera, Point(High(LongInt), 0), World));
  Check('screen → world не змінює результат на відмові',
    SamePoint(World, Point(333, 444)));

  Camera.ScaleQ16 := SpaceScaleMax;
  Camera.WorldOrigin := Point(Low(LongInt), 0);
  Camera.ScreenOrigin := Point(0, 0);
  Screen := Point(333, 444);
  Check('world → screen відхиляє переповнення координати',
    not SpaceWorldToScreen(Camera, Point(High(LongInt), 0), Screen));
  Check('world → screen не змінює результат на відмові',
    SamePoint(Screen, Point(333, 444)));

  { X успішний, Y переповнюється: вихідний запис все одно атомарний. }
  Camera.ScaleQ16 := SpaceScaleOne;
  Camera.WorldOrigin := Point(0, 0);
  Camera.ScreenOrigin := Point(0, High(LongInt));
  Screen := Point(111, 222);
  Check('world → screen ловить переповнення другої осі',
    not SpaceWorldToScreen(Camera, Point(1, 1), Screen));
  Check('переповнення другої осі не записує успішний X',
    SamePoint(Screen, Point(111, 222)));

  Camera.ScaleQ16 := SpaceScaleMin;
  Camera.WorldOrigin := Point(0, 0);
  Camera.ScreenOrigin := Point(0, 0);
  World := Point(333, 444);
  Check('screen → world ловить переповнення другої осі',
    not SpaceScreenToWorld(Camera, Point(0, High(LongInt)), World));
  Check('переповнення другої осі не записує успішний X',
    SamePoint(World, Point(333, 444)));

  WriteLn('== Zoom навколо якоря ==');
  Camera.WorldOrigin := Point(17, -23);
  Camera.ScreenOrigin := Point(100, 80);
  Camera.ScaleQ16 := SpaceScaleOne;
  AnchorScreen := Point(125, 70);
  Check('точка під курсором визначається до zoom',
    SpaceScreenToWorld(Camera, AnchorScreen, AnchorWorld));
  Check('zoom зберігає точку-якір у тому самому пікселі',
    SpaceCameraZoomAt(Camera, SpaceScaleOne * 4, AnchorScreen) and
      SpaceWorldToScreen(Camera, AnchorWorld, Back) and
      SamePoint(Back, AnchorScreen));
  Check('масштаб після zoom оновлений',
    Camera.ScaleQ16 = SpaceScaleOne * 4);

  Original := Camera;
  Check('некоректний новий масштаб відхиляється',
    not SpaceCameraZoomAt(Camera, 0, AnchorScreen));
  Check('невдалий zoom не змінює камеру',
    SameCamera(Camera, Original));

  WriteLn('== Переповнення zoom ==');
  OverflowCamera.WorldOrigin := Point(-2000000000, 0);
  OverflowCamera.ScreenOrigin := Point(Low(LongInt), 0);
  OverflowCamera.ScaleQ16 := SpaceScaleOne;
  Original := OverflowCamera;
  AnchorScreen := Point(-147483648, 0);
  Check('zoom відхиляє переповнення нового початку екрана',
    not SpaceCameraZoomAt(OverflowCamera, SpaceScaleMax, AnchorScreen));
  Check('переповнений zoom лишає камеру незмінною',
    SameCamera(OverflowCamera, Original));

  { X-вісь zoom проходить, Y-вісь переповнюється; камера не змінюється. }
  OverflowCamera.WorldOrigin := Point(0, -2000000000);
  OverflowCamera.ScreenOrigin := Point(0, Low(LongInt));
  OverflowCamera.ScaleQ16 := SpaceScaleOne;
  Original := OverflowCamera;
  AnchorScreen := Point(0, -147483648);
  Check('zoom ловить переповнення другої осі',
    not SpaceCameraZoomAt(OverflowCamera, SpaceScaleMax, AnchorScreen));
  Check('переповнення другої осі лишає камеру незмінною',
    SameCamera(OverflowCamera, Original));

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
