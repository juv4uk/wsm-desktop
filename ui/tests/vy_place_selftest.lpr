{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест просторового розм╕щення: меж╕, влучання, перекриття. }
program vy_place_selftest;
{$mode objfpc}{$H+}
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
  Check(#$CE#$D5#$CC#$D8#$CF#$D7#$C1' '#$DB#$C9#$D2#$C9#$CE#$C1' - '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'', not PlaceMake(0, 0, 0, 10, R));
  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C1' '#$D7#$C9#$D3#$CF#$D4#$C1' - '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'', not PlaceMake(0, 0, 10, -1, R));
  Check(#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C9#$CA' '#$D0#$D2#$D1#$CD#$CF#$CB#$D5#$D4#$CE#$C9#$CB' '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF'', PlaceMake(5, 6, 10, 20, R));
  Check(#$D0#$CF#$CC#$D1' '#$DA#$C1#$D0#$C9#$D3#$C1#$CE#$A6'', (R.X = 5) and (R.Y = 6) and (R.W = 10) and (R.H = 20));
end;

procedure TestContains;
var R: TPlaceRect;
begin
  PlaceMake(10, 20, 30, 40, R);
  Check(#$CC#$A6#$D7#$C1' '#$D7#$C5#$D2#$C8#$CE#$D1' '#$CD#$C5#$D6#$C1' '#$D7#$C8#$CF#$C4#$C9#$D4#$D8'', PlaceContains(R, 10, 20));
  Check(#$C3#$C5#$CE#$D4#$D2' '#$D7#$C8#$CF#$C4#$C9#$D4#$D8'', PlaceContains(R, 25, 40));
  Check(#$D0#$D2#$C1#$D7#$C1' '#$CD#$C5#$D6#$C1' '#$EE#$E5' '#$D7#$C8#$CF#$C4#$C9#$D4#$D8'', not PlaceContains(R, 40, 40));
  Check(#$CE#$C9#$D6#$CE#$D1' '#$CD#$C5#$D6#$C1' '#$EE#$E5' '#$D7#$C8#$CF#$C4#$C9#$D4#$D8'', not PlaceContains(R, 25, 60));
  Check(#$D0#$CF#$DA#$C1' '#$CD#$C5#$D6#$C1#$CD#$C9' - '#$CE#$A6'', not PlaceContains(R, 9, 20));
  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$A6' '#$CB#$CF#$CF#$D2#$C4#$C9#$CE#$C1#$D4#$C9' '#$D0#$D2#$C1#$C3#$C0#$C0#$D4#$D8'',
    PlaceMake(-50, -50, 20, 20, R) and PlaceContains(R, -45, -45));
end;

procedure TestMoveAndClamp;
var R, B, M: TPlaceRect;
begin
  PlaceMake(0, 0, 10, 10, R);
  M := PlaceMoveTo(R, 100, 200);
  Check(#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$CE#$D1' '#$DA#$CD#$A6#$CE#$C0#$A4' '#$D0#$CF#$DA#$C9#$C3#$A6#$C0'', (M.X = 100) and (M.Y = 200));
  Check(#$D0#$C5#$D2#$C5#$CE#$C5#$D3#$C5#$CE#$CE#$D1' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C0#$A4' '#$D2#$CF#$DA#$CD#$A6#$D2'', (M.W = 10) and (M.H = 10));

  PlaceMake(0, 0, 100, 100, B);
  PlaceMake(95, 95, 20, 20, R);
  M := PlaceClamp(R, B);
  Check(#$D7#$D0#$C9#$D3#$C1#$CE#$CF' '#$D3#$D0#$D2#$C1#$D7#$C1'', M.X = 80);
  Check(#$D7#$D0#$C9#$D3#$C1#$CE#$CF' '#$DA#$CE#$C9#$DA#$D5'', M.Y = 80);
  Check(#$D2#$CF#$DA#$CD#$A6#$D2' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C9#$D7#$D3#$D1'', (M.W = 20) and (M.H = 20));

  PlaceMake(-30, -30, 10, 10, R);
  M := PlaceClamp(R, B);
  Check(#$D7#$D0#$C9#$D3#$C1#$CE#$CF' '#$DA#$CC#$A6#$D7#$C1'', M.X = 0);
  Check(#$D7#$D0#$C9#$D3#$C1#$CE#$CF' '#$DA#$D7#$C5#$D2#$C8#$D5'', M.Y = 0);

  { об'╓кт б╕льший за меж╕ - притиска╓мо, не розтягу╓мо }
  PlaceMake(0, 0, 200, 200, R);
  M := PlaceClamp(R, B);
  Check(#$C2#$A6#$CC#$D8#$DB#$C9#$CA' '#$DA#$C1' '#$CD#$C5#$D6#$A6' '#$D0#$D2#$C9#$D4#$C9#$D3#$CE#$D5#$D4#$CF' '#$C4#$CF' '#$CB#$D2#$C1#$C0'', (M.X = 0) and (M.Y = 0));
  Check(#$D2#$CF#$DA#$CD#$A6#$D2' '#$C2#$A6#$CC#$D8#$DB#$CF#$C7#$CF' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C5#$CE#$CF'', (M.W = 200) and (M.H = 200));
end;

procedure TestOverlaps;
var A, B: TPlaceRect;
begin
  PlaceMake(0, 0, 10, 10, A);
  PlaceMake(5, 5, 10, 10, B);
  Check(#$D0#$C5#$D2#$C5#$CB#$D2#$C9#$D4#$D4#$D1' '#$A4'', PlaceOverlaps(A, B));
  Check(#$D0#$C5#$D2#$C5#$CB#$D2#$C9#$D4#$D4#$D1' '#$D3#$C9#$CD#$C5#$D4#$D2#$C9#$DE#$CE#$C5'', PlaceOverlaps(B, A));

  PlaceMake(10, 0, 10, 10, B);
  Check(#$C4#$CF#$D4#$C9#$CB' '#$CB#$D2#$C1#$D1#$CD#$C9' - '#$CE#$C5' '#$D0#$C5#$D2#$C5#$CB#$D2#$C9#$D4#$D4#$D1'', not PlaceOverlaps(A, B));

  PlaceMake(100, 100, 10, 10, B);
  Check(#$C4#$C1#$CC#$C5#$CB#$CF' - '#$CE#$C5' '#$D0#$C5#$D2#$C5#$CB#$D2#$C9#$D4#$D4#$D1'', not PlaceOverlaps(A, B));
end;

procedure TestHitScreen;
var C: TCamera; R: array[0..2] of TPlaceRect; Idx: LongInt;
begin
  SpaceMake(0, 0, SpaceScaleOne, C);
  PlaceMake(0, 0, 10, 10, R[0]);
  PlaceMake(5, 5, 10, 10, R[1]);
  PlaceMake(100, 100, 10, 10, R[2]);

  Check(#$D7#$CC#$D5#$DE#$C1#$CE#$CE#$D1' '#$D7' '#$D0#$C5#$D2#$DB#$C9#$CA'', PlaceHitScreen(C, @R[0], Length(R), 2, 2, Idx) and (Idx = 0));
  { точка 7,7 належить ╕ R[0], ╕ R[1]; верхн╕й - п╕зн╕ший }
  Check(#$D7#$C5#$D2#$C8#$CE#$A6#$CA' '#$CF#$C2''''#$A4#$CB#$D4' '#$D0#$C5#$D2#$C5#$CD#$C1#$C7#$C1#$A4'', PlaceHitScreen(C, @R[0], Length(R), 7, 7, Idx) and (Idx = 1));
  Check(#$D7#$CC#$D5#$DE#$C1#$CE#$CE#$D1' '#$D7' '#$D4#$D2#$C5#$D4#$A6#$CA'', PlaceHitScreen(C, @R[0], Length(R), 105, 105, Idx) and (Idx = 2));
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A4' '#$CD#$A6#$D3#$C3#$C5' - '#$CE#$C5' '#$D7#$CC#$D5#$DE#$C5#$CE#$CF'', not PlaceHitScreen(C, @R[0], Length(R), 50, 50, Idx));
  Check(#$D0#$A6#$D3#$CC#$D1' '#$D0#$D2#$CF#$CD#$C1#$C8#$D5' Index = -1', Idx = -1);
end;

procedure TestHitRespectsZoom;
var C: TCamera; R: array[0..0] of TPlaceRect; Idx: LongInt;
begin
  { масштаб 2.0: св╕това точка 20,20 видна на екран╕ 40,40 }
  SpaceMake(0, 0, SpaceScaleOne * 2, C);
  PlaceMake(10, 10, 20, 20, R[0]);
  Check(#$D7#$CC#$D5#$DE#$C1#$CE#$CE#$D1' '#$DA' '#$D5#$D2#$C1#$C8#$D5#$D7#$C1#$CE#$CE#$D1#$CD' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2#$D5'',
    PlaceHitScreen(C, @R[0], Length(R), 40, 40, Idx) and (Idx = 0));
  Check(#$D0#$CF#$DA#$C1' '#$CF#$C2''''#$A4#$CB#$D4#$CF#$CD' '#$CE#$C1' '#$D4#$CF#$CD#$D5' '#$D6' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2#$A6'',
    not PlaceHitScreen(C, @R[0], Length(R), 100, 100, Idx));
end;

begin
  Fails := 0; Checks := 0;
  TestMake;
  TestContains;
  TestMoveAndClamp;
  TestOverlaps;
  TestHitScreen;
  TestHitRespectsZoom;
  WriteLn;
  if Fails > 0 then begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL (', Fails, ' '#$DA' ', Checks, ')');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': PASS (', Checks, ' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB')');
end.
