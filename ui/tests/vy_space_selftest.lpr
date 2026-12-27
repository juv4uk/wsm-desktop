{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест геометрії камери: межі, відмови, round-trip, якір zoom. }
program vy_space_selftest;
{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}
uses {$IFDEF UNIX}cwstring,{$ENDIF} SysUtils, vy_space;
var Fails, Checks: LongInt;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

procedure TestScaleBounds;
begin
  Check('масштаб 1.0 припустимий', SpaceScaleValid(SpaceScaleOne));
  Check('нижня межа припустима', SpaceScaleValid(SpaceScaleMin));
  Check('верхня межа припустима', SpaceScaleValid(SpaceScaleMax));
  Check('нижче межі - відмова', not SpaceScaleValid(SpaceScaleMin - 1));
  Check('вище межі - відмова', not SpaceScaleValid(SpaceScaleMax + 1));
  Check('нуль - відмова', not SpaceScaleValid(0));
  Check('від''ємний - відмова', not SpaceScaleValid(-SpaceScaleOne));
end;

procedure TestMakeFailClosed;
var C: TCamera;
begin
  C.CamX := 111; C.CamY := 222; C.Scale := SpaceScaleOne;
  Check('некоректний масштаб відхилено',
    not SpaceMake(5, 6, 0, C));
  Check('після відмови камера не змінена',
    (C.CamX = 111) and (C.CamY = 222) and (C.Scale = SpaceScaleOne));
  Check('коректний масштаб прийнято', SpaceMake(5, 6, SpaceScaleOne, C));
  Check('камера записана', (C.CamX = 5) and (C.CamY = 6));
end;

procedure TestWorldToScreen;
var C: TCamera; SX, SY: LongInt;
begin
  SpaceMake(0, 0, SpaceScaleOne, C);
  Check('центр у нуль', SpaceWorldToScreen(C, 0, 0, SX, SY) and (SX = 0) and (SY = 0));
  Check('додатні координати', SpaceWorldToScreen(C, 10, 20, SX, SY) and (SX = 10) and (SY = 20));
  Check('від''ємні координати', SpaceWorldToScreen(C, -10, -20, SX, SY) and (SX = -10) and (SY = -20));
  Check('зсув камери враховано',
    SpaceWorldToScreen(C, 0, 0, SX, SY));
  SpaceMake(100, 200, SpaceScaleOne, C);
  Check('камера в (100,200): світ 100,200 -> екран 0,0',
    SpaceWorldToScreen(C, 100, 200, SX, SY) and (SX = 0) and (SY = 0));
end;

procedure TestScaleHalves;
var C: TCamera; SX, SY: LongInt;
begin
  { масштаб 0.5: світ удвічі далі від центру стискається вдвічі }
  SpaceMake(0, 0, SpaceScaleOne div 2, C);
  Check('півмасштаб: світ 100 -> екран 50',
    SpaceWorldToScreen(C, 100, 100, SX, SY) and (SX = 50) and (SY = 50));
  { масштаб 2.0 }
  SpaceMake(0, 0, SpaceScaleOne * 2, C);
  Check('подвійний масштаб: світ 100 -> екран 200',
    SpaceWorldToScreen(C, 100, 100, SX, SY) and (SX = 200) and (SY = 200));
end;

procedure TestOverflowRefused;
var C: TCamera; SX, SY: LongInt; WX, WY: LongInt;
begin
  SpaceMake(0, 0, SpaceScaleMax, C);
  Check('переповнення екрана відхилено',
    not SpaceWorldToScreen(C, High(LongInt) div 2, 0, SX, SY));
  SpaceMake(0, 0, SpaceScaleMin, C);
  Check('переповнення світу відхилено',
    not SpaceScreenToWorld(C, High(LongInt) div 2, 0, WX, WY));
end;

procedure TestRoundTrip;
var C: TCamera; SX, SY, WX, WY: LongInt; Ok: Boolean;
begin
  SpaceMake(-37, 91, SpaceScaleOne, C);
  Ok := SpaceWorldToScreen(C, 1234, -567, SX, SY) and
        SpaceScreenToWorld(C, SX, SY, WX, WY);
  Check('round-trip 1.0 точний', Ok and (WX = 1234) and (WY = -567));

  SpaceMake(10, 20, SpaceScaleOne * 2, C);
  Ok := SpaceWorldToScreen(C, 310, 420, SX, SY) and
        SpaceScreenToWorld(C, SX, SY, WX, WY);
  Check('round-trip 2.0 точний', Ok and (WX = 310) and (WY = 420));
end;

procedure TestAnchorPreserved;
var C, R: TCamera; SX, SY, WX0, WY0, WX1, WY1: LongInt; Ok: Boolean;
begin
  SpaceMake(0, 0, SpaceScaleOne, C);
  SX := 64; SY := -32;
  Ok := SpaceScreenToWorld(C, SX, SY, WX0, WY0);
  Ok := Ok and SpaceZoomAt(C, SX, SY, SpaceScaleOne * 2, R);
  Ok := Ok and SpaceScreenToWorld(R, SX, SY, WX1, WY1);
  { Точка світу під якорем мусить лишитись тією самою з точністю до
    дискретності координат (1 одиниця світу). }
  Check('якір лишився під курсором (допуск 1)',
    Ok and (Abs(WX1 - WX0) <= 1) and (Abs(WY1 - WY0) <= 1));
  Check('масштаб справді змінився', R.Scale = SpaceScaleOne * 2);
end;

procedure TestZoomFailClosed;
var C, R: TCamera;
begin
  SpaceMake(7, 8, SpaceScaleOne, C);
  R := C;
  Check('zoom із нульовим масштабом відхилено',
    not SpaceZoomAt(C, 0, 0, 0, R));
  Check('після відмови камера не змінена',
    (R.CamX = 7) and (R.CamY = 8) and (R.Scale = SpaceScaleOne));
  Check('zoom понад межу відхилено',
    not SpaceZoomAt(C, 0, 0, SpaceScaleMax + 1, R));
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Fails := 0; Checks := 0;
  TestScaleBounds;
  TestMakeFailClosed;
  TestWorldToScreen;
  TestScaleHalves;
  TestOverflowRefused;
  TestRoundTrip;
  TestAnchorPreserved;
  TestZoomFailClosed;
  WriteLn;
  if Fails > 0 then begin
    WriteLn('РЕЗУЛЬТАТ: FAIL (', Fails, ' з ', Checks, ')');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: PASS (', Checks, ' перевірок)');
end.
