{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ óÁÍÏÔÅÓÔ vy_frame: Ð¦ËÓÅÌ¦, ÍÅÖ¦ ËÁÄÒÕ, ËÌÏÎÕ×ÁÎÎÑ.

  íÏÄÕÌØ ËÁÄÒÕ ÎÅ ÍÁ× ÐÅÒÅ×¦ÒÏË. ðÏËÒÉÔÏ ÞÉÔÁÎÎÑ Ê ÚÁÐÉÓ Ð¦ËÓÅÌÑ,
  ×ÉÈÏÄÉ ÚÁ ÍÅÖ¦, ×¦Ä'¤ÍÎ¦ ËÏÏÒÄÉÎÁÔÉ, ÐÏÒÏÖÎ¦Ê ËÁÄÒ ¦ ÔÅ, ÝÏ
  ËÌÏÎ ÎÅ ÐÏÄ¦ÌÑ¤ ÐÁÍ'ÑÔØ Ú ÏÒÉÇ¦ÎÁÌÏÍ.

  úÁÐÕÓË: vy_frame_selftest --selftest }

program vy_frame_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_frame;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

procedure TestScaledPattern;
var
  F: TFrame;
  Scale, X, Y, DX, DY: LongInt;
  Expected, Ok: Boolean;
begin
  Ok := True;
  Scale := 2;
  while Scale <= 4 do
  begin
    FrameInitScaled(F, 8, 8, Scale);
    FillRect(F, 0, 0, 8, 8, PatGray50);
    for Y := 0 to 7 do
      for X := 0 to 7 do
      begin
        Expected := ((PatGray50[Y and 7] shr (7 - (X and 7))) and 1) <> 0;
        for DY := 0 to Scale - 1 do
          for DX := 0 to Scale - 1 do
            if FrameGetPhys(F, X * Scale + DX, Y * Scale + DY) <> Expected then
              Ok := False;
      end;
    Scale := Scale * 2;
  end;
  Check('scaled FillRect repeats logical pattern bits in physical blocks', Ok);
end;

var
  F, G: TFrame;
  B: Boolean;

begin
  { ÷ÎÕÔÒ¦ÛÎ¦Ê ÔÅËÓÔ - KOI8-U (Ì¦ÔÅÒÁÌÉ CP21866); ÌÏËÁÌØ ÒÁÎÅÒÁ ÄÁ¤ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('÷ÉËÏÒÉÓÔÁÎÎÑ: vy_frame_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== òÏÚÍ¦ÒÉ ==');

  FrameInit(F, 80, 30);
  Check('ÛÉÒÉÎÁ ÚÂÅÒÅÖÅÎÁ', FrameW(F) = 80, Format('%d', [FrameW(F)]));
  Check('×ÉÓÏÔÁ ÚÂÅÒÅÖÅÎÁ', FrameH(F) = 30, Format('%d', [FrameH(F)]));

  WriteLn('== ð¦ËÓÅÌ¦ ==');

  FrameInit(F, 80, 30);
  FrameSet(F, 5, 7, True);
  Check('ÚÁÐÉÓ ¦ ÞÉÔÁÎÎÑ ÚÂ¦ÇÁÀÔØÓÑ', FrameGet(F, 5, 7));
  FrameSet(F, 5, 7, False);
  Check('ÚÁÐÉÓ ÞÏÒÎÏÇÏ ÞÉÔÁ¤ÔØÓÑ ÑË ÞÏÒÎÅ', not FrameGet(F, 5, 7));

  WriteLn('== íÅÖ¦ ==');

  FrameInit(F, 80, 30);
  Check('X ÚÁ ÍÅÖÅÀ ×¦ÄÈÉÌÑ¤ÔØÓÑ', not FrameGet(F, 80, 0));
  Check('Y ÚÁ ÍÅÖÅÀ ×¦ÄÈÉÌÑ¤ÔØÓÑ', not FrameGet(F, 0, 30));
  Check('×¦Ä''¤ÍÎÉÊ X ×¦ÄÈÉÌÑ¤ÔØÓÑ', not FrameGet(F, -1, 0));
  Check('×¦Ä''¤ÍÎÉÊ Y ×¦ÄÈÉÌÑ¤ÔØÓÑ', not FrameGet(F, 0, -1));
  FrameSet(F, 79, 29, True);
  Check('ÏÓÔÁÎÎ¦Ê Ð¦ËÓÅÌØ ÄÏÓÔÕÐÎÉÊ', FrameGet(F, 79, 29));

  FrameSet(F, 80, 0, True);
  FrameSet(F, -1, 0, True);
  FrameSet(F, 0, 30, True);
  Check('ÚÁÐÉÓ ÚÁ ÍÅÖÅÀ ÎÅ ×ÁÌÉÔØ ÐÒÏÇÒÁÍÕ', True);

  WriteLn('== ðÏÒÏÖÎ¦Ê ËÁÄÒ ==');

  FrameInit(F, 0, 0);
  Check('ÎÕÌØÏ×ÉÊ ËÁÄÒ ÎÅ ×ÁÌÉÔØ ÐÒÏÇÒÁÍÕ', True);
  Check('ÞÉÔÁÎÎÑ Ú ÎÕÌØÏ×ÏÇÏ ËÁÄÒÕ ×¦ÄÈÉÌÑ¤ÔØÓÑ', not FrameGet(F, 0, 0));

  WriteLn('== ëÌÏÎ ==');

  FrameInit(F, 20, 10);
  FrameSet(F, 3, 3, True);
  FrameClone(F, G);
  Check('ËÌÏÎ ÍÁ¤ ÔÕ ÓÁÍÕ ÛÉÒÉÎÕ', FrameW(G) = 20);
  Check('ËÌÏÎ ÍÁ¤ ÔÕ ÓÁÍÕ ×ÉÓÏÔÕ', FrameH(G) = 10);
  Check('ËÌÏÎ ×¦ÄÔ×ÏÒÀ¤ Ð¦ËÓÅÌØ', FrameGet(G, 3, 3));

  FrameSet(G, 3, 3, False);
  Check('ÚÍ¦ÎÁ ËÌÏÎÁ ÎÅ ÚÁÞÅÐÉÌÁ ÏÒÉÇ¦ÎÁÌ', FrameGet(F, 3, 3),
    'ÏÒÉÇ¦ÎÁÌ ÚÍ¦ÎÉ×ÓÑ ÒÁÚÏÍ Ú ËÌÏÎÏÍ');

  WriteLn;
  TestScaledPattern;
  WriteLn(Format('ðÅÒÅ×¦ÒÏË: %d, ÐÒÏ×ÁÌ¦×: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('òåúõìøôáô: FAIL');
    Halt(1);
  end;
  WriteLn('òåúõìøôáô: OK');
end.
