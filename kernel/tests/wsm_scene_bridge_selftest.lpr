{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперев╕рка м╕стка ~ст╕л В╕шн╕ -> поверхня GOP~.

  Перев╕ря╓ться на хост╕, без екрана й без ядра, бо м╕сток - це лише
  переклад двох опис╕в. Якщо переклад неправильний, в╕н неправильний
  ╕ на зал╕з╕; р╕зниця лише в тому, що там це видно, а тут - н╕.

  Головне, що тут ловиться:

    - Stride у GOP це П╤КСЕЛ╤, а не байти. Помилка да╓ косу картинку,
      яка при мал╕й ширин╕ вигляда╓ майже правильно;
    - порядок канал╕в: PixelFormat 1 = BGR, 0 = RGB;
    - справжн╕й ст╕л буду╓ться й да╓ непорожн╕й кадр.

  Вив╕д латиницею: консоль CI не KOI8-U.
}

program wsm_scene_bridge_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, wsm.gop_surface, vy_frame, vy_blit, wsm.scene_bridge;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('ok   ', Name)
  else
  begin
    WriteLn('FAIL ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

function B2H(B: Byte): string;
begin
  Result := IntToHex(B, 2);
end;

procedure TestStride;
var
  S: TWsmGopSurface;
begin
  FillChar(S, SizeOf(S), 0);

  S.Stride := 100;          { п╕ксел╕в на рядок }
  S.BytesPerPixel := 4;
  Check('stride pixels to bytes', WsmSurfaceStrideBytes(S) = 400,
    IntToStr(WsmSurfaceStrideBytes(S)));

  { Оце та сама пастка: якби Stride узяли за байти, вийшло б 100, ╕
    кожен рядок по╖хав би на 300 байт╕в. }
  Check('stride is not bytes', WsmSurfaceStrideBytes(S) <> 100);

  S.Stride := 1024;
  S.BytesPerPixel := 4;
  Check('wide stride', WsmSurfaceStrideBytes(S) = 4096,
    IntToStr(WsmSurfaceStrideBytes(S)));

  S.Stride := 80;
  S.BytesPerPixel := 3;
  Check('3bpp stride', WsmSurfaceStrideBytes(S) = 240,
    IntToStr(WsmSurfaceStrideBytes(S)));
end;

procedure TestColorOrder;
var
  S: TWsmGopSurface;
  C: TWsmGopColor;
  P: LongInt;
begin
  FillChar(S, SizeOf(S), 0);
  C.Red := $11; C.Green := $22; C.Blue := $33;

  S.PixelFormat := 0;      { RGB }
  P := WsmPackColor(S, C);
  Check('RGB packs R first',
    (B2H(Byte(P and $FF)) = '11') and (B2H(Byte((P shr 8) and $FF)) = '22') and
    (B2H(Byte((P shr 16) and $FF)) = '33'),
    B2H(Byte(P and $FF)) + B2H(Byte((P shr 8) and $FF)) + B2H(Byte((P shr 16) and $FF)));

  S.PixelFormat := 1;      { BGR }
  P := WsmPackColor(S, C);
  Check('BGR packs B first',
    (B2H(Byte(P and $FF)) = '33') and (B2H(Byte((P shr 8) and $FF)) = '22') and
    (B2H(Byte((P shr 16) and $FF)) = '11'),
    B2H(Byte(P and $FF)) + B2H(Byte((P shr 8) and $FF)) + B2H(Byte((P shr 16) and $FF)));
end;

procedure TestDesktopScene;
var
  F: TFrame;
begin
  WsmBuildDesktopFrame(F);
  Check('desktop frame has width', FrameW(F) > 0, IntToStr(FrameW(F)));
  Check('desktop frame has height', FrameH(F) > 0, IntToStr(FrameH(F)));
  Check('desktop frame has bits', Length(F.Bits) > 0, IntToStr(Length(F.Bits)));
end;

procedure TestNotReady;
var
  S: TWsmGopSurface;
  C: TWsmGopColor;
begin
  FillChar(S, SizeOf(S), 0);
  C.Red := 0; C.Green := 0; C.Blue := 0;

  { Base = nil }
  Check('null buffer gives 0', WsmDrawDesktop(S, C, C) = 0);

  { Ready = 0 }
  S.Base := Pointer($1000);
  S.Width := 10; S.Height := 10; S.Stride := 10; S.BytesPerPixel := 4;
  S.Ready := 0;
  Check('not ready gives 0', WsmDrawDesktop(S, C, C) = 0);

  { BytesPerPixel = 0 }
  S.Ready := 1;
  S.BytesPerPixel := 0;
  Check('zero bpp gives 0', WsmDrawDesktop(S, C, C) = 0);
end;

begin
  WriteLn('wsm.scene_bridge selftest');
  TestStride;
  TestColorOrder;
  TestDesktopScene;
  TestNotReady;
  WriteLn;
  WriteLn(Format('checks: %d, failures: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('FAILURES');
    Halt(1);
  end;
  WriteLn('WSM_SCENE_BRIDGE_SELFTEST_OK');
  Halt(0);
end.
°ТNL