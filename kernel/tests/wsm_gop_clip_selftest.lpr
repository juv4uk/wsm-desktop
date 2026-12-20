{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.gop_surface: обмеження області малювання (clip).
  Чиста арифметика над записом, без відеокарти. }
program wsm_gop_clip_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, wsm.gop_surface;

var
  Failures: LongInt;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

function Surface(AW, AH: QWord): TWsmGopSurface;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Width := AW;
  Result.Height := AH;
  Result.Ready := 1;
end;

var
  S: TWsmGopSurface;
begin
  Failures := 0;

  { 1. Нормальна область зберігається як є. }
  S := Surface(100, 50);
  WsmGopSurfaceSetClip(S, 10, 5, 60, 30);
  Check((S.ClipLeft = 10) and (S.ClipTop = 5), 'лівий і верхній збережено');
  Check((S.ClipRight = 60) and (S.ClipBottom = 30), 'правий і нижній збережено');

  { 2. ÷ід'ємні значення піднімаються до нуля. }
  S := Surface(100, 50);
  WsmGopSurfaceSetClip(S, -20, -7, 60, 30);
  Check(S.ClipLeft = 0, 'від''ємний лівий -> 0');
  Check(S.ClipTop = 0, 'від''ємний верхній -> 0');

  { 3. Завеликі значення обрізаються до розміру поверхні. }
  S := Surface(100, 50);
  WsmGopSurfaceSetClip(S, 10, 5, 500, 400);
  Check(S.ClipRight = 100, 'правий понад ширину -> ширина');
  Check(S.ClipBottom = 50, 'нижній понад висоту -> висота');

  { 4. Уся поверхня. }
  S := Surface(100, 50);
  WsmGopSurfaceSetClipWhole(S);
  Check((S.ClipLeft = 0) and (S.ClipTop = 0), 'ціла область починається з нуля');
  Check((S.ClipRight = 100) and (S.ClipBottom = 50), 'ціла область дорівнює розміру');

  { 5. Неготовга поверхня не змінює область. }
  S := Surface(100, 50);
  S.Ready := 0;
  S.ClipLeft := 7;
  S.ClipRight := 9;
  WsmGopSurfaceSetClip(S, 10, 5, 60, 30);
  Check((S.ClipLeft = 7) and (S.ClipRight = 9), 'неготовга поверхня не чіпається');

  WriteLn('wsm.gop_surface clip selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
