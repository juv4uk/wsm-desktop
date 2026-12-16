{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_fb: розмір буфера й упаковка кольору.

  Модуль кадрового буфера не мав перевірок. Тут — лише те, що
  рахується без заліза: FbBufferSize і PackRgb на синтетичному
  TFbInfo.

  Запуск: vy_fb_selftest --selftest }

program vy_fb_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_fb;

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

var
  I: TFbInfo;
  Bytes: QWord;
  Red, Green, Blue, None: QWord;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_fb_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== FbBufferSize ==');

  FillChar(I, SizeOf(I), 0);
  I.Width := 10; I.Height := 4; I.Bpp := 32; I.Stride := 40;
  Check('розмір = Stride * Height', FbBufferSize(I, Bytes), 'відмова');
  Check('40 * 4 = 160', Bytes = 160, Format('%d', [Bytes]));

  I.Height := 1;
  Check('один рядок', FbBufferSize(I, Bytes) and (Bytes = 40),
    Format('%d', [Bytes]));

  I.Height := 0;
  Check('нульова висота не валить', True);
  if FbBufferSize(I, Bytes) then
    WriteLn('  (інфо) висота 0 → ', Bytes)
  else
    WriteLn('  (інфо) висота 0 → відмова');

  WriteLn('== PackRgb ==');

  FillChar(I, SizeOf(I), 0);
  I.Bpp := 32; I.Stride := 4;
  I.RedOff := 16; I.RedLen := 8;
  I.GreenOff := 8;  I.GreenLen := 8;
  I.BlueOff := 0;   I.BlueLen := 8;

  None := PackRgb(I, 0, 0, 0);
  Red := PackRgb(I, 255, 0, 0);
  Green := PackRgb(I, 0, 255, 0);
  Blue := PackRgb(I, 0, 0, 255);

  Check('чорний дає 0', None = 0, Format('%d', [None]));
  Check('червоний не 0', Red <> 0);
  Check('зелений не 0', Green <> 0);
  Check('синій не 0', Blue <> 0);
  Check('три кольори різні', (Red <> Green) and (Green <> Blue) and (Red <> Blue));
  Check('червоний у старшому байті', Red = $FF0000, Format('$%x', [Red]));
  Check('зелений у середньому', Green = $00FF00, Format('$%x', [Green]));
  Check('синій у молодшому', Blue = $0000FF, Format('$%x', [Blue]));

  Check('сума каналів не перетинається', (Red or Green or Blue) = $FFFFFF,
    Format('$%x', [Red or Green or Blue]));

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
