{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест геометр╕╖ камери: меж╕, в╕дмови, round-trip, як╕р zoom. }
program vy_space_selftest;
{$mode objfpc}{$H+}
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
  Check(#$CD#$C1#$D3#$DB#$D4#$C1#$C2' 1.0 '#$D0#$D2#$C9#$D0#$D5#$D3#$D4#$C9#$CD#$C9#$CA'', SpaceScaleValid(SpaceScaleOne));
  Check(#$CE#$C9#$D6#$CE#$D1' '#$CD#$C5#$D6#$C1' '#$D0#$D2#$C9#$D0#$D5#$D3#$D4#$C9#$CD#$C1'', SpaceScaleValid(SpaceScaleMin));
  Check(#$D7#$C5#$D2#$C8#$CE#$D1' '#$CD#$C5#$D6#$C1' '#$D0#$D2#$C9#$D0#$D5#$D3#$D4#$C9#$CD#$C1'', SpaceScaleValid(SpaceScaleMax));
  Check(#$CE#$C9#$D6#$DE#$C5' '#$CD#$C5#$D6#$A6' - '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'', not SpaceScaleValid(SpaceScaleMin - 1));
  Check(#$D7#$C9#$DD#$C5' '#$CD#$C5#$D6#$A6' - '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'', not SpaceScaleValid(SpaceScaleMax + 1));
  Check(#$CE#$D5#$CC#$D8' - '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'', not SpaceScaleValid(0));
  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C9#$CA' - '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'', not SpaceScaleValid(-SpaceScaleOne));
end;

procedure TestMakeFailClosed;
var C: TCamera;
begin
  C.CamX := 111; C.CamY := 222; C.Scale := SpaceScaleOne;
  Check(#$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C9#$CA' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'',
    not SpaceMake(5, 6, 0, C));
  Check(#$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C9' '#$CB#$C1#$CD#$C5#$D2#$C1' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C5#$CE#$C1'',
    (C.CamX = 111) and (C.CamY = 222) and (C.Scale = SpaceScaleOne));
  Check(#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C9#$CA' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2' '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF'', SpaceMake(5, 6, SpaceScaleOne, C));
  Check(#$CB#$C1#$CD#$C5#$D2#$C1' '#$DA#$C1#$D0#$C9#$D3#$C1#$CE#$C1'', (C.CamX = 5) and (C.CamY = 6));
end;

procedure TestWorldToScreen;
var C: TCamera; SX, SY: LongInt;
begin
  SpaceMake(0, 0, SpaceScaleOne, C);
  Check(#$C3#$C5#$CE#$D4#$D2' '#$D5' '#$CE#$D5#$CC#$D8'', SpaceWorldToScreen(C, 0, 0, SX, SY) and (SX = 0) and (SY = 0));
  Check(#$C4#$CF#$C4#$C1#$D4#$CE#$A6' '#$CB#$CF#$CF#$D2#$C4#$C9#$CE#$C1#$D4#$C9'', SpaceWorldToScreen(C, 10, 20, SX, SY) and (SX = 10) and (SY = 20));
  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$A6' '#$CB#$CF#$CF#$D2#$C4#$C9#$CE#$C1#$D4#$C9'', SpaceWorldToScreen(C, -10, -20, SX, SY) and (SX = -10) and (SY = -20));
  Check(#$DA#$D3#$D5#$D7' '#$CB#$C1#$CD#$C5#$D2#$C9' '#$D7#$D2#$C1#$C8#$CF#$D7#$C1#$CE#$CF'',
    SpaceWorldToScreen(C, 0, 0, SX, SY));
  SpaceMake(100, 200, SpaceScaleOne, C);
  Check(#$CB#$C1#$CD#$C5#$D2#$C1' '#$D7' (100,200): '#$D3#$D7#$A6#$D4' 100,200 -> '#$C5#$CB#$D2#$C1#$CE' 0,0',
    SpaceWorldToScreen(C, 100, 200, SX, SY) and (SX = 0) and (SY = 0));
end;

procedure TestScaleHalves;
var C: TCamera; SX, SY: LongInt;
begin
  { масштаб 0.5: св╕т удв╕ч╕ дал╕ в╕д центру стиска╓ться вдв╕ч╕ }
  SpaceMake(0, 0, SpaceScaleOne div 2, C);
  Check(#$D0#$A6#$D7#$CD#$C1#$D3#$DB#$D4#$C1#$C2': '#$D3#$D7#$A6#$D4' 100 -> '#$C5#$CB#$D2#$C1#$CE' 50',
    SpaceWorldToScreen(C, 100, 100, SX, SY) and (SX = 50) and (SY = 50));
  { масштаб 2.0 }
  SpaceMake(0, 0, SpaceScaleOne * 2, C);
  Check(#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$C9#$CA' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2': '#$D3#$D7#$A6#$D4' 100 -> '#$C5#$CB#$D2#$C1#$CE' 200',
    SpaceWorldToScreen(C, 100, 100, SX, SY) and (SX = 200) and (SY = 200));
end;

procedure TestOverflowRefused;
var C: TCamera; SX, SY: LongInt; WX, WY: LongInt;
begin
  SpaceMake(0, 0, SpaceScaleMax, C);
  Check(#$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C5#$CE#$CE#$D1' '#$C5#$CB#$D2#$C1#$CE#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'',
    not SpaceWorldToScreen(C, High(LongInt) div 2, 0, SX, SY));
  SpaceMake(0, 0, SpaceScaleMin, C);
  Check(#$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C5#$CE#$CE#$D1' '#$D3#$D7#$A6#$D4#$D5' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'',
    not SpaceScreenToWorld(C, High(LongInt) div 2, 0, WX, WY));
end;

procedure TestRoundTrip;
var C: TCamera; SX, SY, WX, WY: LongInt; Ok: Boolean;
begin
  SpaceMake(-37, 91, SpaceScaleOne, C);
  Ok := SpaceWorldToScreen(C, 1234, -567, SX, SY) and
        SpaceScreenToWorld(C, SX, SY, WX, WY);
  Check('round-trip 1.0 '#$D4#$CF#$DE#$CE#$C9#$CA'', Ok and (WX = 1234) and (WY = -567));

  SpaceMake(10, 20, SpaceScaleOne * 2, C);
  Ok := SpaceWorldToScreen(C, 310, 420, SX, SY) and
        SpaceScreenToWorld(C, SX, SY, WX, WY);
  Check('round-trip 2.0 '#$D4#$CF#$DE#$CE#$C9#$CA'', Ok and (WX = 310) and (WY = 420));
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
  Check(#$D1#$CB#$A6#$D2' '#$CC#$C9#$DB#$C9#$D7#$D3#$D1' '#$D0#$A6#$C4' '#$CB#$D5#$D2#$D3#$CF#$D2#$CF#$CD' ('#$C4#$CF#$D0#$D5#$D3#$CB' 1)',
    Ok and (Abs(WX1 - WX0) <= 1) and (Abs(WY1 - WY0) <= 1));
  Check(#$CD#$C1#$D3#$DB#$D4#$C1#$C2' '#$D3#$D0#$D2#$C1#$D7#$C4#$A6' '#$DA#$CD#$A6#$CE#$C9#$D7#$D3#$D1'', R.Scale = SpaceScaleOne * 2);
end;

procedure TestZoomFailClosed;
var C, R: TCamera;
begin
  SpaceMake(7, 8, SpaceScaleOne, C);
  R := C;
  Check('zoom '#$A6#$DA' '#$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CD' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2#$CF#$CD' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'',
    not SpaceZoomAt(C, 0, 0, 0, R));
  Check(#$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4#$CD#$CF#$D7#$C9' '#$CB#$C1#$CD#$C5#$D2#$C1' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C5#$CE#$C1'',
    (R.CamX = 7) and (R.CamY = 8) and (R.Scale = SpaceScaleOne));
  Check('zoom '#$D0#$CF#$CE#$C1#$C4' '#$CD#$C5#$D6#$D5' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'',
    not SpaceZoomAt(C, 0, 0, SpaceScaleMax + 1, R));
end;

begin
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
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL (', Fails, ' '#$DA' ', Checks, ')');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': PASS (', Checks, ' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB')');
end.
