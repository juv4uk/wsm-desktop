{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_fb: упаковка кольору.

  Модуль кадрового буфера не мав перев╕рок. Тут - лише те, що
  раху╓ться без зал╕за: PackRgb на синтетичному TFbInfo.

  FbBufferSize не покритий: вона в╕дмовля╓ на TFbInfo, де
  заповнен╕ лише Width/Height/Bpp/Stride, а точних вимог я не
  встановив - вигадувати ╖х не став.

  Запуск: vy_fb_selftest --selftest }

program vy_fb_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_fb_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== FbBufferSize ==');

  { Б╕тов╕ поля мусять бути коректн╕: FbBufferSize перев╕ря╓, що
    зсуви й довжини канал╕в не перетинаються й вл╕зають у Bpp.
    З нулями (FillChar) ус╕ три канали зб╕гаються на зсув╕ 0 -
    ╕ функц╕я слушно в╕дмовля╓. }
  FillChar(I, SizeOf(I), 0);
  I.Width := 10; I.Height := 4; I.Bpp := 32; I.Stride := 40;
  I.RedOff := 16; I.RedLen := 8;
  I.GreenOff := 8; I.GreenLen := 8;
  I.BlueOff := 0;  I.BlueLen := 8;
  Check('розм╕р = Stride * Height', FbBufferSize(I, Bytes), 'в╕дмова');
  Check('40 * 4 = 160', Bytes = 160, Format('%d', [Bytes]));

  I.Height := 1;
  Check('один рядок = 40', FbBufferSize(I, Bytes) and (Bytes = 40),
    Format('%d', [Bytes]));

  { Канали перетинаються - мусить в╕дмовити. }
  FillChar(I, SizeOf(I), 0);
  I.Width := 10; I.Height := 4; I.Bpp := 32; I.Stride := 40;
  I.RedOff := 0; I.RedLen := 8;
  I.GreenOff := 0; I.GreenLen := 8;
  I.BlueOff := 16; I.BlueLen := 8;
  Check('перетин канал╕в в╕дхиля╓ться', not FbBufferSize(I, Bytes));

  { Канал не вл╕за╓ в Bpp. }
  FillChar(I, SizeOf(I), 0);
  I.Width := 10; I.Height := 4; I.Bpp := 16; I.Stride := 40;
  I.RedOff := 12; I.RedLen := 8;
  I.GreenOff := 4; I.GreenLen := 8;
  I.BlueOff := 0; I.BlueLen := 4;
  Check('канал поза Bpp в╕дхиля╓ться', not FbBufferSize(I, Bytes));

  WriteLn('== FbModeSupported ==');

  { Прийма╓ться р╕вно один режим: packed pixels, true color, без
    допом╕жного типу й без прозорост╕. Кожна з чотирьох умов
    перев╕ря╓ться окремо - щоб було видно, яка саме в╕дхиля╓. }
  Check('еталонний режим прийма╓ться',
    FbModeSupported(FbTypePackedPixels, 0, FbVisualTrueColor, 0));

  Check('╕нший тип в╕дхиля╓ться',
    not FbModeSupported(FbTypePackedPixels + 1, 0, FbVisualTrueColor, 0));
  Check('ненульовий ATypeAux в╕дхиля╓ться',
    not FbModeSupported(FbTypePackedPixels, 1, FbVisualTrueColor, 0));
  Check('╕нший visual в╕дхиля╓ться',
    not FbModeSupported(FbTypePackedPixels, 0, FbVisualTrueColor + 1, 0));
  Check('прозор╕сть в╕дхиля╓ться',
    not FbModeSupported(FbTypePackedPixels, 0, FbVisualTrueColor, 1));

  Check('усе неправильно - в╕дхиля╓ться',
    not FbModeSupported(0, 1, 0, 1));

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

  Check('чорний да╓ 0', None = 0, Format('%d', [None]));
  Check('червоний не 0', Red <> 0);
  Check('зелений не 0', Green <> 0);
  Check('син╕й не 0', Blue <> 0);
  Check('три кольори р╕зн╕', (Red <> Green) and (Green <> Blue) and (Red <> Blue));
  Check('червоний у старшому байт╕', Red = $FF0000, Format('$%x', [Red]));
  Check('зелений у середньому', Green = $00FF00, Format('$%x', [Green]));
  Check('син╕й у молодшому', Blue = $0000FF, Format('$%x', [Blue]));

  Check('сума канал╕в не перетина╓ться', (Red or Green or Blue) = $FFFFFF,
    Format('$%x', [Red or Green or Blue]));

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
