{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест FontParse: розбір текстового опису шрифту.

  Шрифт задається текстом, і кожна помилка тут стає або мовчазно
  зіпсованою літерою на екрані, або зрозумілою відмовою. Перевіряємо
  саме те, що відмови справді відмовляють, а не ковтають помилку.

  Запуск: vy_fontparse_selftest --selftest }

program vy_fontparse_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_fontparse;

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

procedure TestSimpleGlyph;
var
  G: TGlyphs;
  Err: string;
begin
  { Один трикутник 3x2. }
  G := FontParse('U+0041 A' + #10 + '.#.' + #10 + '###' + #10, Err);
  Check('один гліф розібрано', (Err = '') and (Length(G) = 1), Err);
  if Length(G) = 1 then
  begin
    Check('код літери', G[0].Code = $41, IntToStr(G[0].Code));
    Check('ширина 3', G[0].Width = 3, IntToStr(G[0].Width));
    { Верхній рядок '.#.' - біт 6 (бо 1 shl (7 - 1)). }
    Check('верхній рядок', G[0].Data[0] = 1 shl 6, IntToStr(G[0].Data[0]));
    Check('нижній рядок', G[0].Data[1] = %11100000, IntToStr(G[0].Data[1]));
  end;
end;

procedure TestIgnoresCommentsAndBlanks;
var
  G: TGlyphs;
  Err: string;
begin
  G := FontParse('# коментар' + #10 + #10 + 'U+0042 B' + #10 + '#' + #10,
    Err);
  Check('коментар і порожній рядок пропущено',
    (Err = '') and (Length(G) = 1), Err);
end;

procedure TestErrors;
var
  G: TGlyphs;
  Err: string;
begin
  { Немає рядків під заголовком. }
  G := FontParse('U+0041 A' + #10, Err);
  Check('без рядків - відмова', (G = nil) and (Pos('немає рядків', Err) > 0),
    Err);

  { Рядки різної довжини. }
  G := FontParse('U+0041 A' + #10 + '##' + #10 + '###' + #10, Err);
  Check('рядки різної довжини - відмова',
    (G = nil) and (Pos('різної довжини', Err) > 0), Err);

  { Той самий код двічі. }
  G := FontParse('U+0041 A' + #10 + '#' + #10 + 'U+0041 A' + #10 + '#' + #10, Err);
  Check('код двічі - відмова', (G = nil) and (Pos('двічі', Err) > 0), Err);

  { Не заголовок літери. }
  G := FontParse('щось інше' + #10 + '#' + #10, Err);
  Check('не заголовок - відмова', (G = nil) and (Pos('не заголовок', Err) > 0),
    Err);
end;

procedure TestEmpty;
var
  G: TGlyphs;
  Err: string;
begin
  G := FontParse('', Err);
  Check('порожній текст - без помилки й без гліфів',
    (Err = '') and (Length(G) = 0), Err);
end;

procedure TestFontFind;
var
  G: TGlyphs;
  Err: string;
begin
  G := FontParse('U+0041 A' + #10 + '#' + #10 + 'U+0042 B' + #10 + '#' + #10, Err);
  Check('розібрано два гліфи', (Err = '') and (Length(G) = 2), Err);
  Check('FontFind знаходить перший', FontFind(G, $41) = 0,
    IntToStr(FontFind(G, $41)));
  Check('FontFind знаходить другий', FontFind(G, $42) = 1,
    IntToStr(FontFind(G, $42)));
  Check('FontFind не знаходить чужого', FontFind(G, $43) = -1,
    IntToStr(FontFind(G, $43)));
end;

var
  WantSelftest: Boolean;
  I: LongInt;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_fontparse_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_fontparse: самотест розбору шрифту');
  TestSimpleGlyph;
  TestIgnoresCommentsAndBlanks;
  TestErrors;
  TestEmpty;
  TestFontFind;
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
