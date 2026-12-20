{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.gop_surface: заповнення в╕др╕зка рядка.
  Малю╓ в масив у пам'ят╕, в╕деокарти не торка╓ться. }
program wsm_gop_span_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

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
  Check(N = 4, 'заповнено 4 п╕ксел╕');
  Check(Buf[At(2, 1)] = 255, 'перший п╕ксель в╕др╕зка заповнено');
  Check(Buf[At(5, 1)] = 255, 'останн╕й п╕ксель в╕др╕зка заповнено');

  { 2. Меж╕ в╕др╕зка не зачеплено: [2,6) не включа╓ 1 ╕ 6. }
  Check(Buf[At(1, 1)] = 0, 'п╕ксель перед в╕др╕зком не зачеплено');
  Check(Buf[At(6, 1)] = 0, 'п╕ксель п╕сля в╕др╕зка не зачеплено');

  { 3. Сус╕дн╕ рядки не зачеплено. }
  Check(Buf[At(2, 0)] = 0, 'рядок вище не зачеплено');
  Check(Buf[At(2, 2)] = 0, 'рядок нижче не зачеплено');

  { 4. Л╕вий край обр╕за╓ться до област╕. }
  FillChar(Buf, SizeOf(Buf), 0);
  S := Surface;
  N := WsmGopSurfaceFillSpan(S, -3, 2, 0, Red);
  Check(N = 2, 'обр╕заний л╕вий край да╓ 2 п╕ксел╕');
  Check(Buf[At(0, 0)] = 255, 'заповнення почина╓ться з нуля');

  { 5. Правий край обр╕за╓ться до ширини. }
  FillChar(Buf, SizeOf(Buf), 0);
  S := Surface;
  N := WsmGopSurfaceFillSpan(S, 8, 99, 0, Red);
  Check(N = 2, 'обр╕заний правий край да╓ 2 п╕ксел╕');
  Check(Buf[At(9, 0)] = 255, 'останн╕й п╕ксель рядка заповнено');

  { 6. Порожн╕й або перевернутий в╕др╕зок - н╕чого. }
  S := Surface;
  Check(WsmGopSurfaceFillSpan(S, 5, 5, 0, Red) = 0, 'порожн╕й в╕др╕зок -> 0');
  Check(WsmGopSurfaceFillSpan(S, 6, 5, 0, Red) = 0, 'перевернутий в╕др╕зок -> 0');

  { 7. Рядок поза областю - н╕чого. }
  FillChar(Buf, SizeOf(Buf), 0);
  S := Surface;
  Check(WsmGopSurfaceFillSpan(S, 0, W, -1, Red) = 0, 'рядок -1 -> 0');
  Check(WsmGopSurfaceFillSpan(S, 0, W, H, Red) = 0, 'рядок за висотою -> 0');
  Check(Buf[0] = 0, 'буфер не зм╕нився');

  { 8. Неготовга поверхня - н╕чого. }
  S := Surface;
  S.Ready := 0;
  Check(WsmGopSurfaceFillSpan(S, 0, W, 0, Red) = 0, 'неготовга поверхня -> 0');

  WriteLn('wsm.gop_surface span selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
