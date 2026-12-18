{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.gop_surface: обмеження област╕ малювання (clip).
  Чиста арифметика над записом, без в╕деокарти. }
program wsm_gop_clip_selftest;

{$mode objfpc}{$H+}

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
  Check((S.ClipLeft = 10) and (S.ClipTop = 5), #$CC#$A6#$D7#$C9#$CA' '#$A6' '#$D7#$C5#$D2#$C8#$CE#$A6#$CA' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF);
  Check((S.ClipRight = 60) and (S.ClipBottom = 30), #$D0#$D2#$C1#$D7#$C9#$CA' '#$A6' '#$CE#$C9#$D6#$CE#$A6#$CA' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF);

  { 2. В╕д'╓мн╕ значення п╕дн╕маються до нуля. }
  S := Surface(100, 50);
  WsmGopSurfaceSetClip(S, -20, -7, 60, 30);
  Check(S.ClipLeft = 0, #$D7#$A6#$C4''''''#$A4#$CD#$CE#$C9#$CA' '#$CC#$A6#$D7#$C9#$CA' '#$2D#$3E' 0');
  Check(S.ClipTop = 0, #$D7#$A6#$C4''''''#$A4#$CD#$CE#$C9#$CA' '#$D7#$C5#$D2#$C8#$CE#$A6#$CA' '#$2D#$3E' 0');

  { 3. Завелик╕ значення обр╕заються до розм╕ру поверхн╕. }
  S := Surface(100, 50);
  WsmGopSurfaceSetClip(S, 10, 5, 500, 400);
  Check(S.ClipRight = 100, #$D0#$D2#$C1#$D7#$C9#$CA' '#$D0#$CF#$CE#$C1#$C4' '#$DB#$C9#$D2#$C9#$CE#$D5' '#$2D#$3E' '#$DB#$C9#$D2#$C9#$CE#$C1);
  Check(S.ClipBottom = 50, #$CE#$C9#$D6#$CE#$A6#$CA' '#$D0#$CF#$CE#$C1#$C4' '#$D7#$C9#$D3#$CF#$D4#$D5' '#$2D#$3E' '#$D7#$C9#$D3#$CF#$D4#$C1);

  { 4. Уся поверхня. }
  S := Surface(100, 50);
  WsmGopSurfaceSetClipWhole(S);
  Check((S.ClipLeft = 0) and (S.ClipTop = 0), #$C3#$A6#$CC#$C1' '#$CF#$C2#$CC#$C1#$D3#$D4#$D8' '#$D0#$CF#$DE#$C9#$CE#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$CE#$D5#$CC#$D1);
  Check((S.ClipRight = 100) and (S.ClipBottom = 50), #$C3#$A6#$CC#$C1' '#$CF#$C2#$CC#$C1#$D3#$D4#$D8' '#$C4#$CF#$D2#$A6#$D7#$CE#$C0#$A4' '#$D2#$CF#$DA#$CD#$A6#$D2#$D5);

  { 5. Неготовга поверхня не зм╕ню╓ область. }
  S := Surface(100, 50);
  S.Ready := 0;
  S.ClipLeft := 7;
  S.ClipRight := 9;
  WsmGopSurfaceSetClip(S, 10, 5, 60, 30);
  Check((S.ClipLeft = 7) and (S.ClipRight = 9), #$CE#$C5#$C7#$CF#$D4#$CF#$D7#$C7#$C1' '#$D0#$CF#$D7#$C5#$D2#$C8#$CE#$D1' '#$CE#$C5' '#$DE#$A6#$D0#$C1#$A4#$D4#$D8#$D3#$D1);

  WriteLn('wsm.gop_surface clip selftest: ', Failures, ' '#$DA#$C2#$CF#$A7#$D7);
  if Failures = 0 then
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF);
  Halt(Failures);
end.
