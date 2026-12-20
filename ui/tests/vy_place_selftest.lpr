{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест просторового розм╕щення: меж╕, влучання, перекриття. }
program vy_place_selftest;
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}
uses SysUtils, vy_space, vy_place;
var Fails, Checks: LongInt;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

procedure TestMake;
var R: TPlaceRect;
begin
  Check('нульова ширина - в╕дмова', not PlaceMake(0, 0, 0, 10, R));
  Check('в╕д''╓мна висота - в╕дмова', not PlaceMake(0, 0, 10, -1, R));
  Check('коректний прямокутник прийнято', PlaceMake(5, 6, 10, 20, R));
  Check('поля записан╕', (R.X = 5) and (R.Y = 6) and (R.W = 10) and (R.H = 20));
end;

procedure TestContains;
var R: TPlaceRect;
begin
  PlaceMake(10, 20, 30, 40, R);
  Check('л╕ва верхня межа входить', PlaceContains(R, 10, 20));
  Check('центр входить', PlaceContains(R, 25, 40));
  Check('права межа НЕ входить', not PlaceContains(R, 40, 40));
  Check('нижня межа НЕ входить', not PlaceContains(R, 25, 60));
  Check('поза межами - н╕', not PlaceContains(R, 9, 20));
  Check('в╕д''╓мн╕ координати працюють',
    PlaceMake(-50, -50, 20, 20, R) and PlaceContains(R, -45, -45));
end;

procedure TestMoveAndClamp;
var R, B, M: TPlaceRect;
begin
  PlaceMake(0, 0, 10, 10, R);
  M := PlaceMoveTo(R, 100, 200);
  Check('перенесення зм╕ню╓ позиц╕ю', (M.X = 100) and (M.Y = 200));
  Check('перенесення не зм╕ню╓ розм╕р', (M.W = 10) and (M.H = 10));

  PlaceMake(0, 0, 100, 100, B);
  PlaceMake(95, 95, 20, 20, R);
  M := PlaceClamp(R, B);
  Check('вписано справа', M.X = 80);
  Check('вписано знизу', M.Y = 80);
  Check('розм╕р не зм╕нився', (M.W = 20) and (M.H = 20));

  PlaceMake(-30, -30, 10, 10, R);
  M := PlaceClamp(R, B);
  Check('вписано зл╕ва', M.X = 0);
  Check('вписано зверху', M.Y = 0);

  { об'╓кт б╕льший за меж╕ - притиска╓мо, не розтягу╓мо }
  PlaceMake(0, 0, 200, 200, R);
  M := PlaceClamp(R, B);
  Check('б╕льший за меж╕ притиснуто до краю', (M.X = 0) and (M.Y = 0));
  Check('розм╕р б╕льшого не зм╕нено', (M.W = 200) and (M.H = 200));
end;

procedure TestOverlaps;
var A, B: TPlaceRect;
begin
  PlaceMake(0, 0, 10, 10, A);
  PlaceMake(5, 5, 10, 10, B);
  Check('перекриття ╓', PlaceOverlaps(A, B));
  Check('перекриття симетричне', PlaceOverlaps(B, A));

  PlaceMake(10, 0, 10, 10, B);
  Check('дотик краями - не перекриття', not PlaceOverlaps(A, B));

  PlaceMake(100, 100, 10, 10, B);
  Check('далеко - не перекриття', not PlaceOverlaps(A, B));
end;

procedure TestHitScreen;
var C: TCamera; R: array[0..2] of TPlaceRect; Idx: LongInt;
begin
  SpaceMake(0, 0, SpaceScaleOne, C);
  PlaceMake(0, 0, 10, 10, R[0]);
  PlaceMake(5, 5, 10, 10, R[1]);
  PlaceMake(100, 100, 10, 10, R[2]);

  Check('влучання в перший', PlaceHitScreen(C, @R[0], Length(R), 2, 2, Idx) and (Idx = 0));
  { точка 7,7 належить ╕ R[0], ╕ R[1]; верхн╕й - п╕зн╕ший }
  Check('верхн╕й об''╓кт перемага╓', PlaceHitScreen(C, @R[0], Length(R), 7, 7, Idx) and (Idx = 1));
  Check('влучання в трет╕й', PlaceHitScreen(C, @R[0], Length(R), 105, 105, Idx) and (Idx = 2));
  Check('порожн╓ м╕сце - не влучено', not PlaceHitScreen(C, @R[0], Length(R), 50, 50, Idx));
  Check('п╕сля промаху Index = -1', Idx = -1);
end;

procedure TestHitRespectsZoom;
var C: TCamera; R: array[0..0] of TPlaceRect; Idx: LongInt;
begin
  { масштаб 2.0: св╕това точка 20,20 видна на екран╕ 40,40 }
  SpaceMake(0, 0, SpaceScaleOne * 2, C);
  PlaceMake(10, 10, 20, 20, R[0]);
  Check('влучання з урахуванням масштабу',
    PlaceHitScreen(C, @R[0], Length(R), 40, 40, Idx) and (Idx = 0));
  Check('поза об''╓ктом на тому ж масштаб╕',
    not PlaceHitScreen(C, @R[0], Length(R), 100, 100, Idx));
end;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Fails := 0; Checks := 0;
  TestMake;
  TestContains;
  TestMoveAndClamp;
  TestOverlaps;
  TestHitScreen;
  TestHitRespectsZoom;
  WriteLn;
  if Fails > 0 then begin
    WriteLn('РЕЗУЛЬТАТ: FAIL (', Fails, ' з ', Checks, ')');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: PASS (', Checks, ' перев╕рок)');
end.
