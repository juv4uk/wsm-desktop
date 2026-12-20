{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.gop_surface: запис пікселя у власний буфер.
  Малює в масив у пам'яті, відеокарти не торкається. }
program wsm_gop_pixel_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, wsm.gop_surface;

const
  W = 10;
  H = 10;
  Bpp = 3;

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

function Green: TWsmGopColor;
begin
  Result.Red := 0;
  Result.Green := 255;
  Result.Blue := 0;
end;

var
  S: TWsmGopSurface;
  Off: LongInt;
  P: TWsmGopColor;
begin
  Failures := 0;

  { 1. Піксель усередині області записується, і саме туди, куди треба. }
  FillChar(Buf, SizeOf(Buf), 0);
  S := Surface;
  Check(WsmGopSurfacePutPixel(S, 2, 3, Red), 'піксель (2,3) прийнято');
  Off := (3 * W + 2) * Bpp;
  Check((Buf[Off] = 255) and (Buf[Off + 1] = 0) and (Buf[Off + 2] = 0),
    'байти пікселя (2,3) = 255,0,0');

  { 2. Сусідній піксель не зачеплено. }
  Check((Buf[Off + Bpp] = 0) and (Buf[Off - Bpp] = 0), 'сусіди лишились нулями');

  { 3. Другий піксель лягає у своє місце. }
  Check(WsmGopSurfacePutPixel(S, 0, 0, Green), 'піксель (0,0) прийнято');
  Check((Buf[0] = 0) and (Buf[1] = 255) and (Buf[2] = 0), 'байти пікселя (0,0) = 0,255,0');

  { 4. За межами області - відмова, буфер не змінюється. }
  FillChar(Buf, SizeOf(Buf), 0);
  S := Surface;
  Check(not WsmGopSurfacePutPixel(S, -1, 0, Red), 'X = -1 відхилено');
  Check(not WsmGopSurfacePutPixel(S, W, 0, Red), 'X = ширина відхилено');
  Check(not WsmGopSurfacePutPixel(S, 0, H, Red), 'Y = висота відхилено');
  Off := 0;
  while Off < SizeOf(Buf) do
  begin
    if Buf[Off] <> 0 then
      Break;
    Inc(Off);
  end;
  Check(Off = SizeOf(Buf), 'буфер лишився порожнім');

  { 5. Звужена область теж діє. }
  S := Surface;
  S.ClipLeft := 5;
  S.ClipRight := 8;
  Check(not WsmGopSurfacePutPixel(S, 4, 5, Red), 'X = 4 поза звуженою областю');
  Check(WsmGopSurfacePutPixel(S, 5, 5, Red), 'X = 5 у звуженій області');

  { 6. Неготовга поверхня - відмова. }
  S := Surface;
  S.Ready := 0;
  Check(not WsmGopSurfacePutPixel(S, 1, 1, Red), 'неготовга поверхня відмовляє');

  WriteLn('wsm.gop_surface pixel selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
