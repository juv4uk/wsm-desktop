{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест wsm.gop_surface: запис п╕кселя у власний буфер.
  Малю╓ в масив у пам'ят╕, в╕деокарти не торка╓ться. }
program wsm_gop_pixel_selftest;

{$mode objfpc}{$H+}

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
  Check(WsmGopSurfacePutPixel(S, 2, 3, Red), #$D0#$A6#$CB#$D3#$C5#$CC#$D8' (2,3) '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF'');
  Off := (3 * W + 2) * Bpp;
  Check((Buf[Off] = 255) and (Buf[Off + 1] = 0) and (Buf[Off + 2] = 0),
    #$C2#$C1#$CA#$D4#$C9' '#$D0#$A6#$CB#$D3#$C5#$CC#$D1' (2,3) = 255,0,0');

  { 2. Сус╕дн╕й п╕ксель не зачеплено. }
  Check((Buf[Off + Bpp] = 0) and (Buf[Off - Bpp] = 0), #$D3#$D5#$D3#$A6#$C4#$C9' '#$CC#$C9#$DB#$C9#$CC#$C9#$D3#$D8' '#$CE#$D5#$CC#$D1#$CD#$C9'');

  { 3. Другий п╕ксель ляга╓ у сво╓ м╕сце. }
  Check(WsmGopSurfacePutPixel(S, 0, 0, Green), #$D0#$A6#$CB#$D3#$C5#$CC#$D8' (0,0) '#$D0#$D2#$C9#$CA#$CE#$D1#$D4#$CF'');
  Check((Buf[0] = 0) and (Buf[1] = 255) and (Buf[2] = 0), #$C2#$C1#$CA#$D4#$C9' '#$D0#$A6#$CB#$D3#$C5#$CC#$D1' (0,0) = 0,255,0');

  { 4. За межами област╕ - в╕дмова, буфер не зм╕ню╓ться. }
  FillChar(Buf, SizeOf(Buf), 0);
  S := Surface;
  Check(not WsmGopSurfacePutPixel(S, -1, 0, Red), 'X = -1 '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'');
  Check(not WsmGopSurfacePutPixel(S, W, 0, Red), 'X = '#$DB#$C9#$D2#$C9#$CE#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'');
  Check(not WsmGopSurfacePutPixel(S, 0, H, Red), 'Y = '#$D7#$C9#$D3#$CF#$D4#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$C5#$CE#$CF'');
  Off := 0;
  while Off < SizeOf(Buf) do
  begin
    if Buf[Off] <> 0 then
      Break;
    Inc(Off);
  end;
  Check(Off = SizeOf(Buf), #$C2#$D5#$C6#$C5#$D2' '#$CC#$C9#$DB#$C9#$D7#$D3#$D1' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CD'');

  { 5. Звужена область теж д╕╓. }
  S := Surface;
  S.ClipLeft := 5;
  S.ClipRight := 8;
  Check(not WsmGopSurfacePutPixel(S, 4, 5, Red), 'X = 4 '#$D0#$CF#$DA#$C1' '#$DA#$D7#$D5#$D6#$C5#$CE#$CF#$C0' '#$CF#$C2#$CC#$C1#$D3#$D4#$C0'');
  Check(WsmGopSurfacePutPixel(S, 5, 5, Red), 'X = 5 '#$D5' '#$DA#$D7#$D5#$D6#$C5#$CE#$A6#$CA' '#$CF#$C2#$CC#$C1#$D3#$D4#$A6'');

  { 6. Неготовга поверхня - в╕дмова. }
  S := Surface;
  S.Ready := 0;
  Check(not WsmGopSurfacePutPixel(S, 1, 1, Red), #$CE#$C5#$C7#$CF#$D4#$CF#$D7#$C7#$C1' '#$D0#$CF#$D7#$C5#$D2#$C8#$CE#$D1' '#$D7#$A6#$C4#$CD#$CF#$D7#$CC#$D1#$A4'');

  WriteLn('wsm.gop_surface pixel selftest: ', Failures, ' '#$DA#$C2#$CF#$A7#$D7'');
  if Failures = 0 then
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
  Halt(Failures);
end.
