{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.gop_surface: обмеження област╕ малювання (clip).
  Чиста арифметика над записом, без в╕деокарти. }
program wsm_gop_clip_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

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

  { 1. Нормальна область збер╕га╓ться як ╓. }
  S := Surface(100, 50);
  WsmGopSurfaceSetClip(S, 10, 5, 60, 30);
  Check((S.ClipLeft = 10) and (S.ClipTop = 5), 'л╕вий ╕ верхн╕й збережено');
  Check((S.ClipRight = 60) and (S.ClipBottom = 30), 'правий ╕ нижн╕й збережено');

  { 2. В╕д'╓мн╕ значення п╕дн╕маються до нуля. }
  S := Surface(100, 50);
  WsmGopSurfaceSetClip(S, -20, -7, 60, 30);
  Check(S.ClipLeft = 0, 'в╕д''╓мний л╕вий -> 0');
  Check(S.ClipTop = 0, 'в╕д''╓мний верхн╕й -> 0');

  { 3. Завелик╕ значення обр╕заються до розм╕ру поверхн╕. }
  S := Surface(100, 50);
  WsmGopSurfaceSetClip(S, 10, 5, 500, 400);
  Check(S.ClipRight = 100, 'правий понад ширину -> ширина');
  Check(S.ClipBottom = 50, 'нижн╕й понад висоту -> висота');

  { 4. Уся поверхня. }
  S := Surface(100, 50);
  WsmGopSurfaceSetClipWhole(S);
  Check((S.ClipLeft = 0) and (S.ClipTop = 0), 'ц╕ла область почина╓ться з нуля');
  Check((S.ClipRight = 100) and (S.ClipBottom = 50), 'ц╕ла область дор╕вню╓ розм╕ру');

  { 5. Неготовга поверхня не зм╕ню╓ область. }
  S := Surface(100, 50);
  S.Ready := 0;
  S.ClipLeft := 7;
  S.ClipRight := 9;
  WsmGopSurfaceSetClip(S, 10, 5, 60, 30);
  Check((S.ClipLeft = 7) and (S.ClipRight = 9), 'неготовга поверхня не ч╕па╓ться');

  WriteLn('wsm.gop_surface clip selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
