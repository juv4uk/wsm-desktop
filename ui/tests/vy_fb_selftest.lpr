{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_fb: які режими кадру приймаються, пакування кольору, масштаб.

  Малювальник пише RGB-поля напряму: він не програмує CLUT і не
  заповнює альфу. Тому режим із прозорістю або палітрою мусить бути
  відхилений, а не намальований наполовину.

  Запуск: vy_fb_selftest --selftest }

program vy_fb_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_fb, vy_frame;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

procedure TestModeSupported;
begin
  Check('справжній колір приймається',
    FbModeSupported(FbTypePackedPixels, 0, FbVisualTrueColor, 0));
  { Кожна з чотирьох умов мусить бути обов'язковою. }
  Check('інший тип відхиляється',
    not FbModeSupported(1, 0, FbVisualTrueColor, 0));
  Check('ненульовий type_aux відхиляється',
    not FbModeSupported(FbTypePackedPixels, 1, FbVisualTrueColor, 0));
  Check('палітра відхиляється',
    not FbModeSupported(FbTypePackedPixels, 0, 3, 0));
  Check('прозорість відхиляється',
    not FbModeSupported(FbTypePackedPixels, 0, FbVisualTrueColor, 1));
end;

procedure TestPackRgb565;
var
  I: TFbInfo;
  P: QWord;
begin
  { Класичний 16-бітний формат: R у бітах 11..15, G 5..10, B 0..4. }
  FillChar(I, SizeOf(I), 0);
  I.RedOff := 11; I.RedLen := 5;
  I.GreenOff := 5; I.GreenLen := 6;
  I.BlueOff := 0; I.BlueLen := 5;

  P := PackRgb(I, 0, 0, 0);
  Check('чорний це нуль', P = 0, IntToStr(P));

  P := PackRgb(I, 255, 255, 255);
  Check('білий це всі одиниці', P = $FFFF, IntToStr(P));

  P := PackRgb(I, 255, 0, 0);
  Check('чистий червоний', P = $F800, IntToStr(P));

  P := PackRgb(I, 0, 255, 0);
  Check('чистий зелений', P = $07E0, IntToStr(P));

  P := PackRgb(I, 0, 0, 255);
  Check('чистий синій', P = $001F, IntToStr(P));
end;

procedure TestPackRgb24;
var
  I: TFbInfo;
begin
  { 24-бітний формат: канали не перекриваються. }
  FillChar(I, SizeOf(I), 0);
  I.RedOff := 16; I.RedLen := 8;
  I.GreenOff := 8; I.GreenLen := 8;
  I.BlueOff := 0; I.BlueLen := 8;

  Check('24-біт білий', PackRgb(I, 255, 255, 255) = $FFFFFF,
    IntToStr(PackRgb(I, 255, 255, 255)));
  Check('24-біт червоний', PackRgb(I, 255, 0, 0) = $FF0000,
    IntToStr(PackRgb(I, 255, 0, 0)));
end;

procedure TestScaleRejectsZero;
var
  I: TFbInfo;
  F: TFrame;
  S, OX, OY: LongInt;
begin
  { Нульові розміри не мають давати масштаб — інакше буде ділення на нуль. }
  FillChar(I, SizeOf(I), 0);
  FillChar(F, SizeOf(F), 0);
  Check('нульовий кадр відхиляється', not FbScale(I, F, S, OX, OY));

  I.Width := 800; I.Height := 600;
  Check('нульовий кадр при відомому екрані відхиляється',
    not FbScale(I, F, S, OX, OY));

  FillChar(I, SizeOf(I), 0);
  F.Width := 80; F.Height := 30;
  Check('нульовий екран відхиляється', not FbScale(I, F, S, OX, OY));
end;

var
  WantSelftest: Boolean;
  I: Integer;

begin
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_fb_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_fb: самотест');
  TestModeSupported;
  TestPackRgb565;
  TestPackRgb24;
  TestScaleRejectsZero;
  WriteLn;
  WriteLn(Format('Перевірок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('Є невдачі');
    Halt(1);
  end;
  WriteLn('усі перевірки пройдено');
  Halt(0);
end.
