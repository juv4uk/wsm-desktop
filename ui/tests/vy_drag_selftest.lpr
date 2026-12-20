{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест перетягування: захоплення без стрибка, рух, меж╕, скасування. }
program vy_drag_selftest;
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
uses SysUtils, vy_space, vy_place, vy_drag;
var Fails, Checks: LongInt;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

procedure TestIdle;
var D: TDrag; M: TPlaceRect; C: TCamera;
begin
  D := DragNone;
  SpaceMake(0, 0, SpaceScaleOne, C);
  Check('порожн╕й стан - dsIdle', D.State = dsIdle);
  Check('порожн╕й стан - Index -1', D.Index = -1);
  Check('рух у порожньому стан╕ в╕дхилено', not DragMoveTo(C, D, 0, 0, M));
end;

procedure TestBeginMiss;
var C: TCamera; D, R: TDrag; Rs: array[0..0] of TPlaceRect;
begin
  SpaceMake(0, 0, SpaceScaleOne, C);
  PlaceMake(100, 100, 10, 10, Rs[0]);
  D := DragNone;
  Check('захоплення в порожньому м╕сц╕ - в╕дмова',
    not DragBegin(C, D, @Rs[0], Length(Rs), 5, 5, R));
  Check('стан лишився dsIdle', R.State = dsIdle);
end;

procedure TestNoJump;
var C: TCamera; D, R: TDrag; Rs: array[0..0] of TPlaceRect; M: TPlaceRect;
begin
  SpaceMake(0, 0, SpaceScaleOne, C);
  PlaceMake(10, 10, 100, 100, Rs[0]);
  D := DragNone;
  { хапа╓мо НЕ за кут, а за середину }
  Check('захоплення за середину', DragBegin(C, D, @Rs[0], Length(Rs), 60, 60, R));
  Check('стан - dsDragging', R.State = dsDragging);
  Check('╕ндекс об''╓кта', R.Index = 0);
  Check('зсув захоплення DX', R.GrabDX = 50);
  Check('зсув захоплення DY', R.GrabDY = 50);
  { курсор не рухався - об'╓кт мусить лишитись на м╕сц╕ }
  Check('без руху курсора об''╓кт не стриба╓',
    DragMoveTo(C, R, 60, 60, M) and (M.X = 10) and (M.Y = 10));
  { курсор на +40 - об'╓кт теж на +40 }
  Check('рух переносить об''╓кт на той самий зсув',
    DragMoveTo(C, R, 100, 100, M) and (M.X = 50) and (M.Y = 50));
  Check('розм╕р не зм╕ню╓ться', (M.W = 100) and (M.H = 100));
end;

procedure TestDragWithZoom;
var C: TCamera; D, R: TDrag; Rs: array[0..0] of TPlaceRect; M: TPlaceRect;
begin
  { масштаб 2.0: 20 п╕ксел╕в екрана = 10 одиниць св╕ту }
  SpaceMake(0, 0, SpaceScaleOne * 2, C);
  PlaceMake(0, 0, 100, 100, Rs[0]);
  D := DragNone;
  Check('захоплення при масштаб╕ 2.0', DragBegin(C, D, @Rs[0], Length(Rs), 20, 20, R));
  Check('зсув у СВ╤ТОВИХ одиницях, не екранних', (R.GrabDX = 10) and (R.GrabDY = 10));
  Check('рух на 20 екранних = 10 св╕тових',
    DragMoveTo(C, R, 40, 40, M) and (M.X = 10) and (M.Y = 10));
end;

procedure TestClamp;
var C: TCamera; D, R: TDrag; Rs: array[0..0] of TPlaceRect; M: TPlaceRect;
  B: TPlaceRect;
begin
  SpaceMake(0, 0, SpaceScaleOne, C);
  PlaceMake(0, 0, 10, 10, Rs[0]);
  PlaceMake(0, 0, 50, 50, B);
  D := DragNone;
  DragBegin(C, D, @Rs[0], Length(Rs), 5, 5, R);
  Check('утримання в межах справа',
    DragMoveClamped(C, R, B, 100, 5, M) and (M.X = 40));
  Check('утримання в межах знизу',
    DragMoveClamped(C, R, B, 5, 100, M) and (M.Y = 40));
  Check('усередин╕ меж не зсува╓',
    DragMoveClamped(C, R, B, 20, 20, M) and (M.X = 15) and (M.Y = 15));
end;

procedure TestEndAndCancel;
var C: TCamera; D, R, After: TDrag; Rs: array[0..0] of TPlaceRect; M, Fin: TPlaceRect;
begin
  SpaceMake(0, 0, SpaceScaleOne, C);
  PlaceMake(10, 10, 20, 20, Rs[0]);
  D := DragNone;
  DragBegin(C, D, @Rs[0], Length(Rs), 15, 15, R);
  DragMoveTo(C, R, 200, 200, M);
  Fin := DragEnd(R, M, After);
  Check('завершення поверта╓ к╕нцевий прямокутник', (Fin.X = 195) and (Fin.Y = 195));
  Check('п╕сля завершення стан скинуто', After.State = dsIdle);

  D := DragNone;
  DragBegin(C, D, @Rs[0], Length(Rs), 15, 15, R);
  DragMoveTo(C, R, 200, 200, M);
  Fin := DragCancel(R, After);
  Check('скасування поверта╓ ПОЧАТКОВИЙ прямокутник',
    (Fin.X = 10) and (Fin.Y = 10));
  Check('скасування не лиша╓ зсуву', Fin.X <> M.X);
  Check('п╕сля скасування стан скинуто', After.State = dsIdle);
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Fails := 0; Checks := 0;
  TestIdle;
  TestBeginMiss;
  TestNoJump;
  TestDragWithZoom;
  TestClamp;
  TestEndAndCancel;
  WriteLn;
  if Fails > 0 then begin
    WriteLn('РЕЗУЛЬТАТ: FAIL (', Fails, ' з ', Checks, ')');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: PASS (', Checks, ' перев╕рок)');
end.
