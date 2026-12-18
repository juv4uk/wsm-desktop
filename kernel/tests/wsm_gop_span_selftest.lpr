{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.gop_surface: заповнення в╕др╕зка рядка.
  Малю╓ в масив у пам'ят╕, в╕деокарти не торка╓ться. }
program wsm_gop_span_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, wsm.gop_surface;

const
  W = 10;
  H = 4;
  Bpp = 4;

var
  Failures: LongInt;
  Buf: array[0..W * H * Bpp - 1] of Byte;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

function Surface: TWsmGopSurface;
begin
  FillChar(Result, SizeOf(Result), 0);
  Result.Base := @Buf[0];
  Result.ByteLength := SizeOf(Buf);
  Result.Width := W;
  Result.Height := H;
  Result.Stride := W;
  Result.BytesPerPixel := Bpp;
  Result.PixelFormat := WSM_GOP_PIXEL_RGB;
  Result.ClipLeft := 0;
  Result.ClipTop := 0;
  Result.ClipRight := W;
  Result.ClipBottom := H;
  Result.Ready := 1;
end;

function Red: TWsmGopColor;
begin
  Result.Red := 255;
  Result.Green := 0;
  Result.Blue := 0;
end;

function At(X, Y: LongInt): LongInt;
begin
  Result := (Y * W + X) * Bpp;
end;

var
  S: TWsmGopSurface;
  N: QWord;
begin
  Failures := 0;

  { 1. В╕др╕зок [2,6) на рядку 1 - це 4 п╕ксел╕. }
  FillChar(Buf, SizeOf(Buf), 0);
  S := Surface;
  N := WsmGopSurfaceFillSpan(S, 2, 6, 1, Red);
  Check(N = 4, #$DA#$C1#$D0#$CF#$D7#$CE#$C5#$CE#$CF' 4 '#$D0#$A6#$CB#$D3#$C5#$CC#$A6);
  Check(Buf[At(2, 1)] = 255, #$D0#$C5#$D2#$DB#$C9#$CA' '#$D0#$A6#$CB#$D3#$C5#$CC#$D8' '#$D7#$A6#$C4#$D2#$A6#$DA#$CB#$C1' '#$DA#$C1#$D0#$CF#$D7#$CE#$C5#$CE#$CF);
  Check(Buf[At(5, 1)] = 255, #$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$D0#$A6#$CB#$D3#$C5#$CC#$D8' '#$D7#$A6#$C4#$D2#$A6#$DA#$CB#$C1' '#$DA#$C1#$D0#$CF#$D7#$CE#$C5#$CE#$CF);

  { 2. Меж╕ в╕др╕зка не зачеплено: [2,6) не включа╓ 1 ╕ 6. }
  Check(Buf[At(1, 1)] = 0, #$D0#$A6#$CB#$D3#$C5#$CC#$D8' '#$D0#$C5#$D2#$C5#$C4' '#$D7#$A6#$C4#$D2#$A6#$DA#$CB#$CF#$CD' '#$CE#$C5' '#$DA#$C1#$DE#$C5#$D0#$CC#$C5#$CE#$CF);
  Check(Buf[At(6, 1)] = 0, #$D0#$A6#$CB#$D3#$C5#$CC#$D8' '#$D0#$A6#$D3#$CC#$D1' '#$D7#$A6#$C4#$D2#$A6#$DA#$CB#$C1' '#$CE#$C5' '#$DA#$C1#$DE#$C5#$D0#$CC#$C5#$CE#$CF);

  { 3. Сус╕дн╕ рядки не зачеплено. }
  Check(Buf[At(2, 0)] = 0, #$D2#$D1#$C4#$CF#$CB' '#$D7#$C9#$DD#$C5' '#$CE#$C5' '#$DA#$C1#$DE#$C5#$D0#$CC#$C5#$CE#$CF);
  Check(Buf[At(2, 2)] = 0, #$D2#$D1#$C4#$CF#$CB' '#$CE#$C9#$D6#$DE#$C5' '#$CE#$C5' '#$DA#$C1#$DE#$C5#$D0#$CC#$C5#$CE#$CF);

  { 4. Л╕вий край обр╕за╓ться до област╕. }
  FillChar(Buf, SizeOf(Buf), 0);
  S := Surface;
  N := WsmGopSurfaceFillSpan(S, -3, 2, 0, Red);
  Check(N = 2, #$CF#$C2#$D2#$A6#$DA#$C1#$CE#$C9#$CA' '#$CC#$A6#$D7#$C9#$CA' '#$CB#$D2#$C1#$CA' '#$C4#$C1#$A4' 2 '#$D0#$A6#$CB#$D3#$C5#$CC#$A6);
  Check(Buf[At(0, 0)] = 255, #$DA#$C1#$D0#$CF#$D7#$CE#$C5#$CE#$CE#$D1' '#$D0#$CF#$DE#$C9#$CE#$C1#$A4#$D4#$D8#$D3#$D1' '#$DA' '#$CE#$D5#$CC#$D1);

  { 5. Правий край обр╕за╓ться до ширини. }
  FillChar(Buf, SizeOf(Buf), 0);
  S := Surface;
  N := WsmGopSurfaceFillSpan(S, 8, 99, 0, Red);
  Check(N = 2, #$CF#$C2#$D2#$A6#$DA#$C1#$CE#$C9#$CA' '#$D0#$D2#$C1#$D7#$C9#$CA' '#$CB#$D2#$C1#$CA' '#$C4#$C1#$A4' 2 '#$D0#$A6#$CB#$D3#$C5#$CC#$A6);
  Check(Buf[At(9, 0)] = 255, #$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$D0#$A6#$CB#$D3#$C5#$CC#$D8' '#$D2#$D1#$C4#$CB#$C1' '#$DA#$C1#$D0#$CF#$D7#$CE#$C5#$CE#$CF);

  { 6. Порожн╕й або перевернутий в╕др╕зок - н╕чого. }
  S := Surface;
  Check(WsmGopSurfaceFillSpan(S, 5, 5, 0, Red) = 0, #$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D7#$A6#$C4#$D2#$A6#$DA#$CF#$CB' '#$2D#$3E' 0');
  Check(WsmGopSurfaceFillSpan(S, 6, 5, 0, Red) = 0, #$D0#$C5#$D2#$C5#$D7#$C5#$D2#$CE#$D5#$D4#$C9#$CA' '#$D7#$A6#$C4#$D2#$A6#$DA#$CF#$CB' '#$2D#$3E' 0');

  { 7. Рядок поза областю - н╕чого. }
  FillChar(Buf, SizeOf(Buf), 0);
  S := Surface;
  Check(WsmGopSurfaceFillSpan(S, 0, W, -1, Red) = 0, #$D2#$D1#$C4#$CF#$CB' -1 '#$2D#$3E' 0');
  Check(WsmGopSurfaceFillSpan(S, 0, W, H, Red) = 0, #$D2#$D1#$C4#$CF#$CB' '#$DA#$C1' '#$D7#$C9#$D3#$CF#$D4#$CF#$C0' '#$2D#$3E' 0');
  Check(Buf[0] = 0, #$C2#$D5#$C6#$C5#$D2' '#$CE#$C5' '#$DA#$CD#$A6#$CE#$C9#$D7#$D3#$D1);

  { 8. Неготовга поверхня - н╕чого. }
  S := Surface;
  S.Ready := 0;
  Check(WsmGopSurfaceFillSpan(S, 0, W, 0, Red) = 0, #$CE#$C5#$C7#$CF#$D4#$CF#$D7#$C7#$C1' '#$D0#$CF#$D7#$C5#$D2#$C8#$CE#$D1' '#$2D#$3E' 0');

  WriteLn('wsm.gop_surface span selftest: ', Failures, ' '#$DA#$C2#$CF#$A7#$D7);
  if Failures = 0 then
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF);
  Halt(Failures);
end.
