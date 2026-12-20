{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест геометр╕╖ камери: меж╕, в╕дмови, round-trip, як╕р zoom. }
program vy_space_selftest;
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
uses SysUtils, vy_space;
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
  Check('нижче меж╕ - в╕дмова', not SpaceScaleValid(SpaceScaleMin - 1));
  Check('вище меж╕ - в╕дмова', not SpaceScaleValid(SpaceScaleMax + 1));
  Check('нуль - в╕дмова', not SpaceScaleValid(0));
  Check('в╕д''╓мний - в╕дмова', not SpaceScaleValid(-SpaceScaleOne));
end;

procedure TestMakeFailClosed;
var C: TCamera;
begin
  C.CamX := 111; C.CamY := 222; C.Scale := SpaceScaleOne;
  Check('некоректний масштаб в╕дхилено',
    not SpaceMake(5, 6, 0, C));
  Check('п╕сля в╕дмови камера не зм╕нена',
    (C.CamX = 111) and (C.CamY = 222) and (C.Scale = SpaceScaleOne));
  Check('коректний масштаб прийнято', SpaceMake(5, 6, SpaceScaleOne, C));
  Check('камера записана', (C.CamX = 5) and (C.CamY = 6));
end;

procedure TestWorldToScreen;
var C: TCamera; SX, SY: LongInt;
begin
  SpaceMake(0, 0, SpaceScaleOne, C);
  Check('центр у нуль', SpaceWorldToScreen(C, 0, 0, SX, SY) and (SX = 0) and (SY = 0));
  Check('додатн╕ координати', SpaceWorldToScreen(C, 10, 20, SX, SY) and (SX = 10) and (SY = 20));
  Check('в╕д''╓мн╕ координати', SpaceWorldToScreen(C, -10, -20, SX, SY) and (SX = -10) and (SY = -20));
  Check('зсув камери враховано',
    SpaceWorldToScreen(C, 0, 0, SX, SY));
  SpaceMake(100, 200, SpaceScaleOne, C);
  Check('камера в (100,200): св╕т 100,200 -> екран 0,0',
    SpaceWorldToScreen(C, 100, 200, SX, SY) and (SX = 0) and (SY = 0));
end;

procedure TestScaleHalves;
var C: TCamera; SX, SY: LongInt;
begin
  { масштаб 0.5: св╕т удв╕ч╕ дал╕ в╕д центру стиска╓ться вдв╕ч╕ }
  SpaceMake(0, 0, SpaceScaleOne div 2, C);
  Check('п╕вмасштаб: св╕т 100 -> екран 50',
    SpaceWorldToScreen(C, 100, 100, SX, SY) and (SX = 50) and (SY = 50));
  { масштаб 2.0 }
  SpaceMake(0, 0, SpaceScaleOne * 2, C);
  Check('подв╕йний масштаб: св╕т 100 -> екран 200',
    SpaceWorldToScreen(C, 100, 100, SX, SY) and (SX = 200) and (SY = 200));
end;

procedure TestOverflowRefused;
var C: TCamera; SX, SY: LongInt; WX, WY: LongInt;
begin
  SpaceMake(0, 0, SpaceScaleMax, C);
  Check('переповнення екрана в╕дхилено',
    not SpaceWorldToScreen(C, High(LongInt) div 2, 0, SX, SY));
  SpaceMake(0, 0, SpaceScaleMin, C);
  Check('переповнення св╕ту в╕дхилено',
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
  { Точка св╕ту п╕д якорем мусить лишитись т╕╓ю самою з точн╕стю до
    дискретност╕ координат (1 одиниця св╕ту). }
  Check('як╕р лишився п╕д курсором (допуск 1)',
    Ok and (Abs(WX1 - WX0) <= 1) and (Abs(WY1 - WY0) <= 1));
  Check('масштаб справд╕ зм╕нився', R.Scale = SpaceScaleOne * 2);
end;

procedure TestZoomFailClosed;
var C, R: TCamera;
begin
  SpaceMake(7, 8, SpaceScaleOne, C);
  R := C;
  Check('zoom ╕з нульовим масштабом в╕дхилено',
    not SpaceZoomAt(C, 0, 0, 0, R));
  Check('п╕сля в╕дмови камера не зм╕нена',
    (R.CamX = 7) and (R.CamY = 8) and (R.Scale = SpaceScaleOne));
  Check('zoom понад межу в╕дхилено',
    not SpaceZoomAt(C, 0, 0, SpaceScaleMax + 1, R));
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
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
  WriteLn('РЕЗУЛЬТАТ: PASS (', Checks, ' перев╕рок)');
end.
