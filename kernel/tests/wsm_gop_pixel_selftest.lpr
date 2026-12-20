{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.gop_surface: запис п╕кселя у власний буфер.
  Малю╓ в масив у пам'ят╕, в╕деокарти не торка╓ться. }
program wsm_gop_pixel_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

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

  { 1. П╕ксель усередин╕ област╕ запису╓ться, ╕ саме туди, куди треба. }
  FillChar(Buf, SizeOf(Buf), 0);
  S := Surface;
  Check(WsmGopSurfacePutPixel(S, 2, 3, Red), 'п╕ксель (2,3) прийнято');
  Off := (3 * W + 2) * Bpp;
  Check((Buf[Off] = 255) and (Buf[Off + 1] = 0) and (Buf[Off + 2] = 0),
    'байти п╕кселя (2,3) = 255,0,0');

  { 2. Сус╕дн╕й п╕ксель не зачеплено. }
  Check((Buf[Off + Bpp] = 0) and (Buf[Off - Bpp] = 0), 'сус╕ди лишились нулями');

  { 3. Другий п╕ксель ляга╓ у сво╓ м╕сце. }
  Check(WsmGopSurfacePutPixel(S, 0, 0, Green), 'п╕ксель (0,0) прийнято');
  Check((Buf[0] = 0) and (Buf[1] = 255) and (Buf[2] = 0), 'байти п╕кселя (0,0) = 0,255,0');

  { 4. За межами област╕ - в╕дмова, буфер не зм╕ню╓ться. }
  FillChar(Buf, SizeOf(Buf), 0);
  S := Surface;
  Check(not WsmGopSurfacePutPixel(S, -1, 0, Red), 'X = -1 в╕дхилено');
  Check(not WsmGopSurfacePutPixel(S, W, 0, Red), 'X = ширина в╕дхилено');
  Check(not WsmGopSurfacePutPixel(S, 0, H, Red), 'Y = висота в╕дхилено');
  Off := 0;
  while Off < SizeOf(Buf) do
  begin
    if Buf[Off] <> 0 then
      Break;
    Inc(Off);
  end;
  Check(Off = SizeOf(Buf), 'буфер лишився порожн╕м');

  { 5. Звужена область теж д╕╓. }
  S := Surface;
  S.ClipLeft := 5;
  S.ClipRight := 8;
  Check(not WsmGopSurfacePutPixel(S, 4, 5, Red), 'X = 4 поза звуженою областю');
  Check(WsmGopSurfacePutPixel(S, 5, 5, Red), 'X = 5 у звужен╕й област╕');

  { 6. Неготовга поверхня - в╕дмова. }
  S := Surface;
  S.Ready := 0;
  Check(not WsmGopSurfacePutPixel(S, 1, 1, Red), 'неготовга поверхня в╕дмовля╓');

  WriteLn('wsm.gop_surface pixel selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
