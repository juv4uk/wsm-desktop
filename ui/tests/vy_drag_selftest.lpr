{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест перетягування: захоплення без стрибка, рух, меж╕, скасування. }
program vy_drag_selftest;
{$mode objfpc}{$H+}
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
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D3#$D4#$C1#$CE' - dsIdle', D.State = dsIdle);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D3#$D4#$C1#$CE' - Index -1', D.Index = -1);
  Check(#$D2#$D5#$C8' '#$D5' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$CD#$D5' '#$D3#$D4#$C1#$CE#$A6' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'', not DragMoveTo(C, D, 0, 0, M));
end;

procedure TestBeginMiss;
var C: TCamera; D, R: TDrag; Rs: array[0..0] of TPlaceRect;
begin
  SpaceMake(0, 0, SpaceScaleOne, C);
  PlaceMake(100, 100, 10, 10, Rs[0]);
  D := DragNone;
  Check(#$DA#$C1#$C8#$CF#$D0#$CC#$C5#$CE#$CE#$D1' '#$D7' '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$CD#$D5' '#$CD#$A6#$D3#$C3#$A6' - '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'',
    not DragBegin(C, D, @Rs[0], Length(Rs), 5, 5, R));
  Check(#$D3#$D4#$C1#$CE' '#$CC#$C9#$DB#$C9#$D7#$D3#$D1' dsIdle', R.State = dsIdle);
end;

procedure TestNoJump;
var C: TCamera; D, R: TDrag; Rs: array[0..0] of TPlaceRect; M: TPlaceRect;
begin
  SpaceMake(0, 0, SpaceScaleOne, C);
  PlaceMake(10, 10, 100, 100, Rs[0]);
  D := DragNone;
  { хапа╓мо НЕ за кут, а за середину }
  Check(#$DA#$C1#$C8#$CF#$D0#$CC#$C5#$CE#$CE#$D1' '#$DA#$C1' '#$D3#$C5#$D2#$C5#$C4#$C9#$CE#$D5'', DragBegin(C, D, @Rs[0], Length(Rs), 60, 60, R));
  Check(#$D3#$D4#$C1#$CE' - dsDragging', R.State = dsDragging);
  Check(#$A6#$CE#$C4#$C5#$CB#$D3' '#$CF#$C2''''#$A4#$CB#$D4#$C1'', R.Index = 0);
  Check(#$DA#$D3#$D5#$D7' '#$DA#$C1#$C8#$CF#$D0#$CC#$C5#$CE#$CE#$D1' DX', R.GrabDX = 50);
  Check(#$DA#$D3#$D5#$D7' '#$DA#$C1#$C8#$CF#$D0#$CC#$C5#$CE#$CE#$D1' DY', R.GrabDY = 50);
  { курсор не рухався - об'╓кт мусить лишитись на м╕сц╕ }
  Check(#$C2#$C5#$DA' '#$D2#$D5#$C8#$D5' '#$CB#$D5#$D2#$D3#$CF#$D2#$C1' '#$CF#$C2''''#$A4#$CB#$D4' '#$CE#$C5' '#$D3#$D4#$D2#$C9#$C2#$C1#$A4'',
    DragMoveTo(C, R, 60, 60, M) and (M.X = 10) and (M.Y = 10));
  { курсор на +40 - об'╓кт теж на +40 }
  Check(#$D2#$D5#$C8' '#$D0#$C5#$D2#$C5#$CE#$CF#$D3#$C9#$D4#$D8' '#$CF#$C2''''#$A4#$CB#$D4' '#$CE#$C1' '#$D4#$CF#$CA' '#$D3#$C1#$CD#$C9#$CA' '#$DA#$D3#$D5#$D7'',
    DragMoveTo(C, R, 100, 100, M) and (M.X = 50) and (M.Y = 50));
  Check(#$D2#$CF#$DA#$CD#$A6#$D2' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4#$D4#$D8#$D3#$D1'', (M.W = 100) and (M.H = 100));
end;

procedure TestDragWithZoom;
var C: TCamera; D, R: TDrag; Rs: array[0..0] of TPlaceRect; M: TPlaceRect;
begin
  { масштаб 2.0: 20 п╕ксел╕в екрана = 10 одиниць св╕ту }
  SpaceMake(0, 0, SpaceScaleOne * 2, C);
  PlaceMake(0, 0, 100, 100, Rs[0]);
  D := DragNone;
  Check(#$DA#$C1#$C8#$CF#$D0#$CC#$C5#$CE#$CE#$D1' '#$D0#$D2#$C9' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2#$A6' 2.0', DragBegin(C, D, @Rs[0], Length(Rs), 20, 20, R));
  Check(#$DA#$D3#$D5#$D7' '#$D5' '#$F3#$F7#$B6#$F4#$EF#$F7#$E9#$E8' '#$CF#$C4#$C9#$CE#$C9#$C3#$D1#$C8', '#$CE#$C5' '#$C5#$CB#$D2#$C1#$CE#$CE#$C9#$C8'', (R.GrabDX = 10) and (R.GrabDY = 10));
  Check(#$D2#$D5#$C8' '#$CE#$C1' 20 '#$C5#$CB#$D2#$C1#$CE#$CE#$C9#$C8' = 10 '#$D3#$D7#$A6#$D4#$CF#$D7#$C9#$C8'',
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
  Check(#$D5#$D4#$D2#$C9#$CD#$C1#$CE#$CE#$D1' '#$D7' '#$CD#$C5#$D6#$C1#$C8' '#$D3#$D0#$D2#$C1#$D7#$C1'',
    DragMoveClamped(C, R, B, 100, 5, M) and (M.X = 40));
  Check(#$D5#$D4#$D2#$C9#$CD#$C1#$CE#$CE#$D1' '#$D7' '#$CD#$C5#$D6#$C1#$C8' '#$DA#$CE#$C9#$DA#$D5'',
    DragMoveClamped(C, R, B, 5, 100, M) and (M.Y = 40));
  Check(#$D5#$D3#$C5#$D2#$C5#$C4#$C9#$CE#$A6' '#$CD#$C5#$D6' '#$CE#$C5' '#$DA#$D3#$D5#$D7#$C1#$A4'',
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
  Check(#$DA#$C1#$D7#$C5#$D2#$DB#$C5#$CE#$CE#$D1' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$CB#$A6#$CE#$C3#$C5#$D7#$C9#$CA' '#$D0#$D2#$D1#$CD#$CF#$CB#$D5#$D4#$CE#$C9#$CB'', (Fin.X = 195) and (Fin.Y = 195));
  Check(#$D0#$A6#$D3#$CC#$D1' '#$DA#$C1#$D7#$C5#$D2#$DB#$C5#$CE#$CE#$D1' '#$D3#$D4#$C1#$CE' '#$D3#$CB#$C9#$CE#$D5#$D4#$CF'', After.State = dsIdle);

  D := DragNone;
  DragBegin(C, D, @Rs[0], Length(Rs), 15, 15, R);
  DragMoveTo(C, R, 200, 200, M);
  Fin := DragCancel(R, After);
  Check(#$D3#$CB#$C1#$D3#$D5#$D7#$C1#$CE#$CE#$D1' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4' '#$F0#$EF#$FE#$E1#$F4#$EB#$EF#$F7#$E9#$EA' '#$D0#$D2#$D1#$CD#$CF#$CB#$D5#$D4#$CE#$C9#$CB'',
    (Fin.X = 10) and (Fin.Y = 10));
  Check(#$D3#$CB#$C1#$D3#$D5#$D7#$C1#$CE#$CE#$D1' '#$CE#$C5' '#$CC#$C9#$DB#$C1#$A4' '#$DA#$D3#$D5#$D7#$D5'', Fin.X <> M.X);
  Check(#$D0#$A6#$D3#$CC#$D1' '#$D3#$CB#$C1#$D3#$D5#$D7#$C1#$CE#$CE#$D1' '#$D3#$D4#$C1#$CE' '#$D3#$CB#$C9#$CE#$D5#$D4#$CF'', After.State = dsIdle);
end;

begin
  Fails := 0; Checks := 0;
  TestIdle;
  TestBeginMiss;
  TestNoJump;
  TestDragWithZoom;
  TestClamp;
  TestEndAndCancel;
  WriteLn;
  if Fails > 0 then begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL (', Fails, ' '#$DA' ', Checks, ')');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': PASS (', Checks, ' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB')');
end.
