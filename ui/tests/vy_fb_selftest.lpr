{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_fb: упаковка кольору.

  Модуль кадрового буфера не мав перев╕рок. Тут - лише те, що
  раху╓ться без зал╕за: PackRgb на синтетичному TFbInfo.

  FbBufferSize не покритий: вона в╕дмовля╓ на TFbInfo, де
  заповнен╕ лише Width/Height/Bpp/Stride, а точних вимог я не
  встановив - вигадувати ╖х не став.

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
    WriteLn(#$F7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': vy_fb_selftest --selftest');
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
  Check(#$D2#$CF#$DA#$CD#$A6#$D2' = Stride * Height', FbBufferSize(I, Bytes), #$D7#$A6#$C4#$CD#$CF#$D7#$C1'');
  Check('40 * 4 = 160', Bytes = 160, Format('%d', [Bytes]));

  I.Height := 1;
  Check(#$CF#$C4#$C9#$CE' '#$D2#$D1#$C4#$CF#$CB' = 40', FbBufferSize(I, Bytes) and (Bytes = 40),
    Format('%d', [Bytes]));

  { Канали перетинаються - мусить в╕дмовити. }
  FillChar(I, SizeOf(I), 0);
  I.Width := 10; I.Height := 4; I.Bpp := 32; I.Stride := 40;
  I.RedOff := 0; I.RedLen := 8;
  I.GreenOff := 0; I.GreenLen := 8;
  I.BlueOff := 16; I.BlueLen := 8;
  Check(#$D0#$C5#$D2#$C5#$D4#$C9#$CE' '#$CB#$C1#$CE#$C1#$CC#$A6#$D7' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not FbBufferSize(I, Bytes));

  { Канал не вл╕за╓ в Bpp. }
  FillChar(I, SizeOf(I), 0);
  I.Width := 10; I.Height := 4; I.Bpp := 16; I.Stride := 40;
  I.RedOff := 12; I.RedLen := 8;
  I.GreenOff := 4; I.GreenLen := 8;
  I.BlueOff := 0; I.BlueLen := 4;
  Check(#$CB#$C1#$CE#$C1#$CC' '#$D0#$CF#$DA#$C1' Bpp '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'', not FbBufferSize(I, Bytes));

  WriteLn('== FbModeSupported ==');

  { Прийма╓ться р╕вно один режим: packed pixels, true color, без
    допом╕жного типу й без прозорост╕. Кожна з чотирьох умов
    перев╕ря╓ться окремо - щоб було видно, яка саме в╕дхиля╓. }
  Check(#$C5#$D4#$C1#$CC#$CF#$CE#$CE#$C9#$CA' '#$D2#$C5#$D6#$C9#$CD' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4#$D4#$D8#$D3#$D1'',
    FbModeSupported(FbTypePackedPixels, 0, FbVisualTrueColor, 0));

  Check(#$A6#$CE#$DB#$C9#$CA' '#$D4#$C9#$D0' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    not FbModeSupported(FbTypePackedPixels + 1, 0, FbVisualTrueColor, 0));
  Check(#$CE#$C5#$CE#$D5#$CC#$D8#$CF#$D7#$C9#$CA' ATypeAux '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    not FbModeSupported(FbTypePackedPixels, 1, FbVisualTrueColor, 0));
  Check(#$A6#$CE#$DB#$C9#$CA' visual '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    not FbModeSupported(FbTypePackedPixels, 0, FbVisualTrueColor + 1, 0));
  Check(#$D0#$D2#$CF#$DA#$CF#$D2#$A6#$D3#$D4#$D8' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    not FbModeSupported(FbTypePackedPixels, 0, FbVisualTrueColor, 1));

  Check(#$D5#$D3#$C5' '#$CE#$C5#$D0#$D2#$C1#$D7#$C9#$CC#$D8#$CE#$CF' - '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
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

  Check(#$DE#$CF#$D2#$CE#$C9#$CA' '#$C4#$C1#$A4' 0', None = 0, Format('%d', [None]));
  Check(#$DE#$C5#$D2#$D7#$CF#$CE#$C9#$CA' '#$CE#$C5' 0', Red <> 0);
  Check(#$DA#$C5#$CC#$C5#$CE#$C9#$CA' '#$CE#$C5' 0', Green <> 0);
  Check(#$D3#$C9#$CE#$A6#$CA' '#$CE#$C5' 0', Blue <> 0);
  Check(#$D4#$D2#$C9' '#$CB#$CF#$CC#$D8#$CF#$D2#$C9' '#$D2#$A6#$DA#$CE#$A6'', (Red <> Green) and (Green <> Blue) and (Red <> Blue));
  Check(#$DE#$C5#$D2#$D7#$CF#$CE#$C9#$CA' '#$D5' '#$D3#$D4#$C1#$D2#$DB#$CF#$CD#$D5' '#$C2#$C1#$CA#$D4#$A6'', Red = $FF0000, Format('$%x', [Red]));
  Check(#$DA#$C5#$CC#$C5#$CE#$C9#$CA' '#$D5' '#$D3#$C5#$D2#$C5#$C4#$CE#$D8#$CF#$CD#$D5'', Green = $00FF00, Format('$%x', [Green]));
  Check(#$D3#$C9#$CE#$A6#$CA' '#$D5' '#$CD#$CF#$CC#$CF#$C4#$DB#$CF#$CD#$D5'', Blue = $0000FF, Format('$%x', [Blue]));

  Check(#$D3#$D5#$CD#$C1' '#$CB#$C1#$CE#$C1#$CC#$A6#$D7' '#$CE#$C5' '#$D0#$C5#$D2#$C5#$D4#$C9#$CE#$C1#$A4#$D4#$D8#$D3#$D1'', (Red or Green or Blue) = $FFFFFF,
    Format('$%x', [Red or Green or Blue]));

  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$D0#$D2#$CF#$D7#$C1#$CC#$A6#$D7': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': FAIL');
    Halt(1);
  end;
  WriteLn(#$F2#$E5#$FA#$F5#$EC#$F8#$F4#$E1#$F4': OK');
end.
