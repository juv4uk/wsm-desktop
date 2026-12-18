{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперев╕рка геометр╕╖ лог╕чного полотна й таймера п╕дтвердження екрана.
  Перев╕ря╓ чист╕ функц╕╖ vy_screen без доступу до екрана, файл╕в або обладнання.
}
program vy_screen_selftest;

{$mode objfpc}{$H+}{$codepage UTF8}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, vy_screen;

var
  Checks: LongInt = 0;
  Failures: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('  FAIL  ', Name);
  end;
end;

procedure CheckInt(const Name: string; Actual, Expected: LongInt);
begin
  Check(Name + ' ('#$CF#$D4#$D2#$C9#$CD#$C1#$CE#$CF' ' + IntToStr(Actual) +
    ', '#$CF#$DE#$A6#$CB#$D5#$D7#$C1#$CC#$CF#$D3#$D1' ' + IntToStr(Expected) + ')', Actual = Expected);
end;

procedure CheckText(const Name, Actual, Expected: string);
begin
  Check(Name + ' ('#$CF#$D4#$D2#$C9#$CD#$C1#$CE#$CF' "' + Actual +
    '", '#$CF#$DE#$A6#$CB#$D5#$D7#$C1#$CC#$CF#$D3#$D1' "' + Expected + '")', Actual = Expected);
end;

procedure CheckCanvasBoundaries(Canvas: LongInt);
var
  W, H: LongInt;
begin
  W := CanvasWidths[Canvas];
  H := CanvasHeights[Canvas];

  CheckInt(#$D0#$CF#$CC#$CF#$D4#$CE#$CF' ' + IntToStr(Canvas) + ': '#$D4#$CF#$DE#$CE#$C9#$CA' '#$D2#$CF#$DA#$CD#$A6#$D2' '#$C4#$C1#$A4' x1',
    ScreenFitScale(Canvas, W, H), 1);
  CheckInt(#$D0#$CF#$CC#$CF#$D4#$CE#$CF' ' + IntToStr(Canvas) + ': '#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$C9#$CA' '#$D2#$CF#$DA#$CD#$A6#$D2' '#$C4#$C1#$A4' x2',
    ScreenFitScale(Canvas, W * 2, H * 2), 2);
  CheckInt(#$D0#$CF#$CC#$CF#$D4#$CE#$CF' ' + IntToStr(Canvas) + ': '#$DE#$CF#$D4#$C9#$D2#$C9#$D2#$C1#$DA#$CF#$D7#$C9#$CA' '#$D2#$CF#$DA#$CD#$A6#$D2' '#$C4#$C1#$A4' x4',
    ScreenFitScale(Canvas, W * ScaleMax, H * ScaleMax), ScaleMax);

  CheckInt(#$D0#$CF#$CC#$CF#$D4#$CE#$CF' ' + IntToStr(Canvas) + ': '#$DB#$C9#$D2#$C9#$CE#$C1' '#$CE#$C1' '#$D0#$A6#$CB#$D3#$C5#$CC#$D8' '#$CD#$C5#$CE#$DB#$C1' '#$DA#$C1' x1',
    ScreenFitScale(Canvas, W - 1, H), 0);
  CheckInt(#$D0#$CF#$CC#$CF#$D4#$CE#$CF' ' + IntToStr(Canvas) + ': '#$D7#$C9#$D3#$CF#$D4#$C1' '#$CE#$C1' '#$D0#$A6#$CB#$D3#$C5#$CC#$D8' '#$CD#$C5#$CE#$DB#$C1' '#$DA#$C1' x1',
    ScreenFitScale(Canvas, W, H - 1), 0);
  CheckInt(#$D0#$CF#$CC#$CF#$D4#$CE#$CF' ' + IntToStr(Canvas) + ': '#$DB#$C9#$D2#$C9#$CE#$C1' '#$CE#$C1' '#$D0#$A6#$CB#$D3#$C5#$CC#$D8' '#$CD#$C5#$CE#$DB#$C1' '#$DA#$C1' x2',
    ScreenFitScale(Canvas, W * 2 - 1, H * 2), 1);
  CheckInt(#$D0#$CF#$CC#$CF#$D4#$CE#$CF' ' + IntToStr(Canvas) + ': '#$D7#$C9#$D3#$CF#$D4#$C1' '#$CE#$C1' '#$D0#$A6#$CB#$D3#$C5#$CC#$D8' '#$CD#$C5#$CE#$DB#$C1' '#$DA#$C1' x2',
    ScreenFitScale(Canvas, W * 2, H * 2 - 1), 1);
  CheckInt(#$D0#$CF#$CC#$CF#$D4#$CE#$CF' ' + IntToStr(Canvas) + ': '#$CF#$C4#$C9#$CE' '#$D0#$A6#$CB#$D3#$C5#$CC#$D8' '#$DA#$C1#$D0#$C1#$D3#$D5' '#$CE#$C1#$C4' x2',
    ScreenFitScale(Canvas, W * 2 + 1, H * 2 + 1), 2);
end;

var
  Cfg: TScreenCfg;
  I, DefaultCanvas: LongInt;
begin
  WriteLn('== '#$F4#$C9#$D0#$CF#$D7#$C1' '#$CB#$CF#$CE#$C6#$A6#$C7#$D5#$D2#$C1#$C3#$A6#$D1' ==');
  DefaultCanvas := ScreenDefaultCanvas;
  Check(#$D4#$C9#$D0#$CF#$D7#$C5' '#$D0#$CF#$CC#$CF#$D4#$CE#$CF' '#$D7' '#$CD#$C5#$D6#$C1#$C8' CanvasCount',
    (DefaultCanvas >= 0) and (DefaultCanvas < CanvasCount));
  ScreenCfgDefault(Cfg);
  CheckInt('ScreenCfgDefault '#$DA#$C1#$C4#$C1#$A4' '#$D0#$CF#$CC#$CF#$D4#$CE#$CF' '#$DA#$C2#$A6#$D2#$CB#$C9'',
    Cfg.Canvas, DefaultCanvas);
  CheckInt('ScreenCfgDefault '#$DA#$C1#$C4#$C1#$A4' '#$C1#$D7#$D4#$CF#$CD#$C1#$D4#$C9#$DE#$CE#$C9#$CA' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2'',
    Cfg.ScaleSel, ScaleAuto);
  CheckInt(#$C7#$CC#$CF#$C2#$C1#$CC#$D8#$CE#$C1' '#$CB#$CF#$CE#$C6#$A6#$C7#$D5#$D2#$C1#$C3#$A6#$D1' '#$CD#$C1#$A4' '#$D4#$C9#$D0#$CF#$D7#$C5' '#$D0#$CF#$CC#$CF#$D4#$CE#$CF'',
    ScreenCfg.Canvas, DefaultCanvas);
  CheckInt(#$C7#$CC#$CF#$C2#$C1#$CC#$D8#$CE#$C1' '#$CB#$CF#$CE#$C6#$A6#$C7#$D5#$D2#$C1#$C3#$A6#$D1' '#$CD#$C1#$A4' '#$C1#$D7#$D4#$CF#$CD#$C1#$D4#$C9#$DE#$CE#$C9#$CA' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2'',
    ScreenCfg.ScaleSel, ScaleAuto);

  WriteLn('== '#$E7#$C5#$CF#$CD#$C5#$D4#$D2#$A6#$D1' '#$CB#$CF#$D6#$CE#$CF#$C7#$CF' '#$D0#$CF#$CC#$CF#$D4#$CE#$C1' ==');
  for I := 0 to CanvasCount - 1 do
    CheckCanvasBoundaries(I);

  WriteLn('== '#$E8#$C9#$C2#$CE#$C1' '#$CA' '#$CE#$C5#$C4#$CF#$D3#$D4#$C1#$D4#$CE#$D1' '#$C7#$C5#$CF#$CD#$C5#$D4#$D2#$A6#$D1' ==');
  CheckInt(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C9#$CA' '#$A6#$CE#$C4#$C5#$CB#$D3' '#$D0#$CF#$CC#$CF#$D4#$CE#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    ScreenFitScale(-1, 1920, 1080), 0);
  CheckInt(#$A6#$CE#$C4#$C5#$CB#$D3' '#$D0#$A6#$D3#$CC#$D1' '#$CF#$D3#$D4#$C1#$CE#$CE#$D8#$CF#$C7#$CF' '#$D0#$CF#$CC#$CF#$D4#$CE#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    ScreenFitScale(CanvasCount, 1920, 1080), 0);
  CheckInt(#$CE#$D5#$CC#$D8#$CF#$D7#$C1' '#$DB#$C9#$D2#$C9#$CE#$C1' '#$CE#$C5' '#$D7#$CD#$A6#$DD#$D5#$A4' '#$D0#$CF#$CC#$CF#$D4#$CE#$CF'',
    ScreenFitScale(0, 0, 1080), 0);
  CheckInt(#$CE#$D5#$CC#$D8#$CF#$D7#$C1' '#$D7#$C9#$D3#$CF#$D4#$C1' '#$CE#$C5' '#$D7#$CD#$A6#$DD#$D5#$A4' '#$D0#$CF#$CC#$CF#$D4#$CE#$CF'',
    ScreenFitScale(0, 1920, 0), 0);
  CheckInt(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C1' '#$DB#$C9#$D2#$C9#$CE#$C1' '#$CE#$C5' '#$D7#$CD#$A6#$DD#$D5#$A4' '#$D0#$CF#$CC#$CF#$D4#$CE#$CF'',
    ScreenFitScale(0, -1, 1080), 0);
  CheckInt(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C1' '#$D7#$C9#$D3#$CF#$D4#$C1' '#$CE#$C5' '#$D7#$CD#$A6#$DD#$D5#$A4' '#$D0#$CF#$CC#$CF#$D4#$CE#$CF'',
    ScreenFitScale(0, 1920, -1), 0);
  CheckInt(#$D7#$D5#$DA#$D8#$CB#$C9#$CA' '#$C5#$CB#$D2#$C1#$CE' '#$CF#$C2#$CD#$C5#$D6#$D5#$A4' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2' '#$DA#$C1' '#$DB#$C9#$D2#$C9#$CE#$CF#$C0'',
    ScreenFitScale(0, 960, 540), 2);
  CheckInt(#$CE#$C9#$DA#$D8#$CB#$C9#$CA' '#$C5#$CB#$D2#$C1#$CE' '#$CF#$C2#$CD#$C5#$D6#$D5#$A4' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2' '#$DA#$C1' '#$D7#$C9#$D3#$CF#$D4#$CF#$C0'',
    ScreenFitScale(0, 1920, 270), 1);
  CheckInt(#$C4#$D5#$D6#$C5' '#$D7#$C5#$CC#$C9#$CB#$C9#$CA' '#$C5#$CB#$D2#$C1#$CE' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C0#$A4' '#$D0#$D2#$CF#$CD#$A6#$D6#$CE#$C5' '#$C4#$A6#$CC#$C5#$CE#$CE#$D1'',
    ScreenFitScale(0, High(LongInt), High(LongInt)),
    High(LongInt) div CanvasWidths[0]);

  WriteLn('== '#$F7#$C9#$C2#$A6#$D2' '#$C6#$C1#$CB#$D4#$C9#$DE#$CE#$CF#$C7#$CF' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2#$D5' ==');
  Cfg.Canvas := 0;
  Cfg.ScaleSel := ScaleAuto;
  CheckInt(#$C1#$D7#$D4#$CF#$CD#$C1#$D4#$C9#$DE#$CE#$C9#$CA' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2' '#$C2#$C5#$D2#$C5' '#$CE#$C1#$CA#$C2#$A6#$CC#$D8#$DB#$C9#$CA' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CA'',
    ScreenEffectiveScale(Cfg, 1920, 1080), 4);
  Cfg.ScaleSel := 1;
  CheckInt(#$D0#$D2#$C9#$CD#$D5#$D3#$CF#$D7#$C9#$CA' x1 '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1'',
    ScreenEffectiveScale(Cfg, 1920, 1080), 1);
  Cfg.ScaleSel := 2;
  CheckInt(#$D0#$D2#$C9#$CD#$D5#$D3#$CF#$D7#$C9#$CA' x2 '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1'',
    ScreenEffectiveScale(Cfg, 1920, 1080), 2);
  Cfg.ScaleSel := 4;
  CheckInt(#$D0#$D2#$C9#$CD#$D5#$D3#$CF#$D7#$C9#$CA' x4 '#$DA#$C2#$C5#$D2#$A6#$C7#$C1#$A4#$D4#$D8#$D3#$D1'',
    ScreenEffectiveScale(Cfg, 1920, 1080), 4);
  Cfg.ScaleSel := 3;
  CheckInt(#$D0#$D2#$C9#$CD#$D5#$D3#$CF#$D7#$C9#$CA' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2' '#$DA#$CD#$C5#$CE#$DB#$D5#$A4#$D4#$D8#$D3#$D1' '#$C4#$CF' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$CF#$C7#$CF'',
    ScreenEffectiveScale(Cfg, 960, 540), 2);
  Cfg.ScaleSel := -1;
  CheckInt(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C9#$CA' '#$D7#$C9#$C2#$A6#$D2' '#$D0#$CF#$D7#$C5#$D2#$D4#$C1#$A4#$D4#$D8#$D3#$D1' '#$C4#$CF' '#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$CF#$C7#$CF' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2#$D5'',
    ScreenEffectiveScale(Cfg, 960, 540), 2);
  Cfg.ScaleSel := ScaleAuto;
  CheckInt(#$CE#$C5#$C4#$CF#$D3#$D4#$C1#$D4#$CE#$A6#$CA' '#$C5#$CB#$D2#$C1#$CE' '#$C4#$C1#$A4' '#$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CA' '#$C6#$C1#$CB#$D4#$C9#$DE#$CE#$C9#$CA' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2'',
    ScreenEffectiveScale(Cfg, 479, 270), 0);
  Cfg.Canvas := CanvasCount;
  Cfg.ScaleSel := 1;
  CheckInt(#$C8#$C9#$C2#$CE#$C9#$CA' '#$A6#$CE#$C4#$C5#$CB#$D3' '#$D0#$CF#$CC#$CF#$D4#$CE#$C1' '#$C4#$C1#$A4' '#$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CA' '#$C6#$C1#$CB#$D4#$C9#$DE#$CE#$C9#$CA' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2'',
    ScreenEffectiveScale(Cfg, 1920, 1080), 0);

  WriteLn('== '#$FA#$D7#$CF#$D2#$CF#$D4#$CE#$C9#$CA' '#$D7#$A6#$C4#$CC#$A6#$CB' '#$D0#$A6#$C4#$D4#$D7#$C5#$D2#$C4#$D6#$C5#$CE#$CE#$D1' ==');
  CheckInt(#$D2#$A6#$D7#$CE#$CF' '#$CE#$C1' '#$C4#$C5#$C4#$CC#$C1#$CA#$CE#$A6' - '#$DE#$C1#$D3' '#$D7#$C9#$DE#$C5#$D2#$D0#$C1#$CE#$CF'',
    ScreenRevertSeconds(1000, 1000), 0);
  CheckInt(#$D0#$A6#$D3#$CC#$D1' '#$C4#$C5#$C4#$CC#$C1#$CA#$CE#$D5' - '#$DE#$C1#$D3' '#$D7#$C9#$DE#$C5#$D2#$D0#$C1#$CE#$CF'',
    ScreenRevertSeconds(1001, 1000), 0);
  CheckInt(#$CF#$C4#$CE#$C1' '#$CD#$A6#$CC#$A6#$D3#$C5#$CB#$D5#$CE#$C4#$C1' '#$DA#$C1#$CC#$C9#$DB#$CB#$D5' '#$CF#$CB#$D2#$D5#$C7#$CC#$C0#$A4#$D4#$D8#$D3#$D1' '#$D7#$C7#$CF#$D2#$D5'',
    ScreenRevertSeconds(1000, 1001), 1);
  CheckInt('999 '#$CD#$A6#$CC#$A6#$D3#$C5#$CB#$D5#$CE#$C4' '#$DA#$C1#$CC#$C9#$DB#$CB#$D5' - '#$CF#$C4#$CE#$C1' '#$D3#$C5#$CB#$D5#$CE#$C4#$C1'',
    ScreenRevertSeconds(1000, 1999), 1);
  CheckInt(#$D2#$A6#$D7#$CE#$CF' 1000 '#$CD#$A6#$CC#$A6#$D3#$C5#$CB#$D5#$CE#$C4' - '#$CF#$C4#$CE#$C1' '#$D3#$C5#$CB#$D5#$CE#$C4#$C1'',
    ScreenRevertSeconds(1000, 2000), 1);
  CheckInt('1001 '#$CD#$A6#$CC#$A6#$D3#$C5#$CB#$D5#$CE#$C4#$C1' - '#$C4#$D7#$A6' '#$D3#$C5#$CB#$D5#$CE#$C4#$C9'',
    ScreenRevertSeconds(1000, 2001), 2);
  CheckInt(#$D2#$A6#$D7#$CE#$CF' '#$C4#$D7#$A6' '#$D3#$C5#$CB#$D5#$CE#$C4#$C9' - '#$C4#$D7#$A6' '#$D3#$C5#$CB#$D5#$CE#$C4#$C9'',
    ScreenRevertSeconds(1000, 3000), 2);
  CheckInt(#$D0#$CF#$CE#$C1#$C4' '#$C4#$D7#$A6' '#$D3#$C5#$CB#$D5#$CE#$C4#$C9' '#$CF#$CB#$D2#$D5#$C7#$CC#$C0#$A4#$D4#$D8#$D3#$D1' '#$D7#$C7#$CF#$D2#$D5'',
    ScreenRevertSeconds(1000, 3001), 3);
  CheckInt(#$D7#$A6#$C4#$CC#$A6#$CB' '#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C9#$CA' '#$C4#$CC#$D1' '#$D7#$A6#$C4''''#$A4#$CD#$CE#$C9#$C8' '#$DE#$C1#$D3#$CF#$D7#$C9#$C8' '#$CD#$A6#$D4#$CF#$CB'',
    ScreenRevertSeconds(-1000, 0), 1);
  CheckInt(#$D7#$A6#$C4#$CC#$A6#$CB' '#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C9#$CA' '#$C2#$A6#$CC#$D1' '#$CE#$C9#$D6#$CE#$D8#$CF#$A7' '#$CD#$C5#$D6#$A6' Int64',
    ScreenRevertSeconds(Low(Int64), Low(Int64) + 1000), 1);
  CheckInt(#$D7#$A6#$C4#$CC#$A6#$CB' '#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C9#$CA' '#$C2#$A6#$CC#$D1' '#$D7#$C5#$D2#$C8#$CE#$D8#$CF#$A7' '#$CD#$C5#$D6#$A6' Int64',
    ScreenRevertSeconds(High(Int64) - 1000, High(Int64)), 1);

  WriteLn('== '#$EE#$C1#$DA#$D7#$C9' '#$D7#$C9#$C2#$CF#$D2#$D5' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2#$D5' ==');
  CheckText(#$C1#$D7#$D4#$CF#$CD#$C1#$D4#$C9#$DE#$CE#$C9#$CA' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2' '#$CD#$C1#$A4' '#$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$D5' '#$CE#$C1#$DA#$D7#$D5'',
    ScaleSelName(ScaleAuto), #$E1#$D7#$D4#$CF'');
  for I := 1 to ScaleMax do
    CheckText(#$CE#$C1#$DA#$D7#$C1' '#$D0#$D2#$C9#$CD#$D5#$D3#$CF#$D7#$CF#$C7#$CF' '#$CD#$C1#$D3#$DB#$D4#$C1#$C2#$D5' x' + IntToStr(I),
      ScaleSelName(I), 'x' + IntToStr(I));

  WriteLn(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': ', Checks, '; '#$D0#$CF#$CD#$C9#$CC#$CF#$CB': ', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('VY_SCREEN_SELFTEST_OK');
end.
