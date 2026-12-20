{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.gop_surface: заповнення відрізка рядка.
  Малює в масив у пам'яті, відеокарти не торкається. }
program wsm_gop_span_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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

  { 1. ÷ідрізок [2,6) на рядку 1 - це 4 пікселі. }
  FillChar(Buf, SizeOf(Buf), 0);
  S := Surface;
  N := WsmGopSurfaceFillSpan(S, 2, 6, 1, Red);
  Check(N = 4, 'заповнено 4 пікселі');
  Check(Buf[At(2, 1)] = 255, 'перший піксель відрізка заповнено');
  Check(Buf[At(5, 1)] = 255, 'останній піксель відрізка заповнено');

  { 2. Межі відрізка не зачеплено: [2,6) не включає 1 і 6. }
  Check(Buf[At(1, 1)] = 0, 'піксель перед відрізком не зачеплено');
  Check(Buf[At(6, 1)] = 0, 'піксель після відрізка не зачеплено');

  { 3. Сусідні рядки не зачеплено. }
  Check(Buf[At(2, 0)] = 0, 'рядок вище не зачеплено');
  Check(Buf[At(2, 2)] = 0, 'рядок нижче не зачеплено');

  { 4. Лівий край обрізається до області. }
  FillChar(Buf, SizeOf(Buf), 0);
  S := Surface;
  N := WsmGopSurfaceFillSpan(S, -3, 2, 0, Red);
  Check(N = 2, 'обрізаний лівий край дає 2 пікселі');
  Check(Buf[At(0, 0)] = 255, 'заповнення починається з нуля');

  { 5. Правий край обрізається до ширини. }
  FillChar(Buf, SizeOf(Buf), 0);
  S := Surface;
  N := WsmGopSurfaceFillSpan(S, 8, 99, 0, Red);
  Check(N = 2, 'обрізаний правий край дає 2 пікселі');
  Check(Buf[At(9, 0)] = 255, 'останній піксель рядка заповнено');

  { 6. Порожній або перевернутий відрізок - нічого. }
  S := Surface;
  Check(WsmGopSurfaceFillSpan(S, 5, 5, 0, Red) = 0, 'порожній відрізок -> 0');
  Check(WsmGopSurfaceFillSpan(S, 6, 5, 0, Red) = 0, 'перевернутий відрізок -> 0');

  { 7. Рядок поза областю - нічого. }
  FillChar(Buf, SizeOf(Buf), 0);
  S := Surface;
  Check(WsmGopSurfaceFillSpan(S, 0, W, -1, Red) = 0, 'рядок -1 -> 0');
  Check(WsmGopSurfaceFillSpan(S, 0, W, H, Red) = 0, 'рядок за висотою -> 0');
  Check(Buf[0] = 0, 'буфер не змінився');

  { 8. Неготовга поверхня - нічого. }
  S := Surface;
  S.Ready := 0;
  Check(WsmGopSurfaceFillSpan(S, 0, W, 0, Red) = 0, 'неготовга поверхня -> 0');

  WriteLn('wsm.gop_surface span selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
