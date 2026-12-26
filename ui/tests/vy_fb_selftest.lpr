{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_fb: упаковка кольору.

  Модуль кадрового буфера не мав перевірок. Тут - лише те, що
  рахується без заліза: PackRgb на синтетичному TFbInfo.

  FbBufferSize не покритий: вона відмовляє на TFbInfo, де
  заповнені лише Width/Height/Bpp/Stride, а точних вимог я не
  встановив - вигадувати їх не став.

  Запуск: vy_fb_selftest --selftest }

program vy_fb_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_fb;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string);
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
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_fb_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== FbBufferSize ==');

  { Бітові поля мусять бути коректні: FbBufferSize перевіряє, що
    зсуви й довжини каналів не перетинаються й влізають у Bpp.
    З нулями (FillChar) усі три канали збігаються на зсуві 0 -
    і функція слушно відмовляє. }
  FillChar(I, SizeOf(I), 0);
  I.Width := 10; I.Height := 4; I.Bpp := 32; I.Stride := 40;
  I.RedOff := 16; I.RedLen := 8;
  I.GreenOff := 8; I.GreenLen := 8;
  I.BlueOff := 0;  I.BlueLen := 8;
  Check('розмір = Stride * Height', FbBufferSize(I, Bytes), 'відмова');
  Check('40 * 4 = 160', Bytes = 160, Format('%d', [Bytes]));

  I.Height := 1;
  Check('один рядок = 40', FbBufferSize(I, Bytes) and (Bytes = 40),
    Format('%d', [Bytes]));

  { Канали перетинаються - мусить відмовити. }
  FillChar(I, SizeOf(I), 0);
  I.Width := 10; I.Height := 4; I.Bpp := 32; I.Stride := 40;
  I.RedOff := 0; I.RedLen := 8;
  I.GreenOff := 0; I.GreenLen := 8;
  I.BlueOff := 16; I.BlueLen := 8;
  Check('перетин каналів відхиляється', not FbBufferSize(I, Bytes), '');

  { Канал не влізає в Bpp. }
  FillChar(I, SizeOf(I), 0);
  I.Width := 10; I.Height := 4; I.Bpp := 16; I.Stride := 40;
  I.RedOff := 12; I.RedLen := 8;
  I.GreenOff := 4; I.GreenLen := 8;
  I.BlueOff := 0; I.BlueLen := 4;
  Check('канал поза Bpp відхиляється', not FbBufferSize(I, Bytes), '');

  WriteLn('== FbModeSupported ==');

  { Приймається рівно один режим: packed pixels, true color, без
    допоміжного типу й без прозорості. Кожна з чотирьох умов
    перевіряється окремо - щоб було видно, яка саме відхиляє. }
  Check('еталонний режим приймається',
    FbModeSupported(FbTypePackedPixels, 0, FbVisualTrueColor, 0), '');

  Check('інший тип відхиляється',
    not FbModeSupported(FbTypePackedPixels + 1, 0, FbVisualTrueColor, 0), '');
  Check('ненульовий ATypeAux відхиляється',
    not FbModeSupported(FbTypePackedPixels, 1, FbVisualTrueColor, 0), '');
  Check('інший visual відхиляється',
    not FbModeSupported(FbTypePackedPixels, 0, FbVisualTrueColor + 1, 0), '');
  Check('прозорість відхиляється',
    not FbModeSupported(FbTypePackedPixels, 0, FbVisualTrueColor, 1), '');

  Check('усе неправильно - відхиляється',
    not FbModeSupported(0, 1, 0, 1), '');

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
  Check('червоний не 0', Red <> 0, '');
  Check('зелений не 0', Green <> 0, '');
  Check('синій не 0', Blue <> 0, '');
  Check('три кольори різні', (Red <> Green) and (Green <> Blue) and (Red <> Blue), '');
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
