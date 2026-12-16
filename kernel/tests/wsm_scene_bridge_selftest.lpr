{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперевірка містка «стіл Вішні → поверхня GOP».

  Перевіряється на хості, без екрана й без ядра, бо місток — це лише
  переклад двох описів. Якщо переклад неправильний, він неправильний
  і на залізі; різниця лише в тому, що там це видно, а тут — ні.

  Головне, що тут ловиться:

    - Stride у GOP це ПІКСЕЛІ, а не байти. Помилка дає косу картинку,
      яка при малій ширині виглядає майже правильно;
    - порядок каналів: PixelFormat 1 = BGR, 0 = RGB;
    - справжній стіл будується й дає непорожній кадр.

  Вивід латиницею: консоль CI не UTF-8.
}

program wsm_scene_bridge_selftest;

{$mode objfpc}{$H+}{$codepage UTF8}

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

  S.Stride := 100;          { пікселів на рядок }
  S.BytesPerPixel := 4;
  Check('stride pixels to bytes', WsmSurfaceStrideBytes(S) = 400,
    IntToStr(WsmSurfaceStrideBytes(S)));

  { Оце та сама пастка: якби Stride узяли за байти, вийшло б 100, і
    кожен рядок поїхав би на 300 байтів. }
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

{ Вхід через BootInfo: головне — що на поганому BootInfo він каже
  свою помилку, а не малює в нікуди й не падає. }
procedure TestBootInfoRejects;
var
  C: TWsmGopColor;
begin
  C.Red := 0; C.Green := 0; C.Blue := 0;
  Check('nil bootinfo gives 1', WsmDrawDesktopFromBootInfo(nil, C, C) = 1,
    IntToStr(WsmDrawDesktopFromBootInfo(nil, C, C)));
end;

begin
  WriteLn('wsm.scene_bridge selftest');
  TestStride;
  TestColorOrder;
  TestDesktopScene;
  TestNotReady;
  TestBootInfoRejects;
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
