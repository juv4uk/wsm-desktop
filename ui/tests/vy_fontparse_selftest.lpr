{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест FontParse: розб╕р текстового опису шрифту.

  Шрифт зада╓ться текстом, ╕ кожна помилка тут ста╓ або мовчазно
  з╕псованою л╕терою на екран╕, або зрозум╕лою в╕дмовою. Перев╕ря╓мо
  саме те, що в╕дмови справд╕ в╕дмовляють, а не ковтають помилку.

  Запуск: vy_fontparse_selftest --selftest }

program vy_fontparse_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_fontparse;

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

procedure TestSimpleGlyph;
var
  G: TGlyphs;
  Err: string;
begin
  { Один трикутник 3x2. }
  G := FontParse('U+0041 A' + #10 + '.#.' + #10 + '###' + #10, Err);
  Check('один гл╕ф роз╕брано', (Err = '') and (Length(G) = 1), Err);
  if Length(G) = 1 then
  begin
    Check('код л╕тери', G[0].Code = $41, IntToStr(G[0].Code));
    Check('ширина 3', G[0].Width = 3, IntToStr(G[0].Width));
    { Верхн╕й рядок '.#.' - б╕т 6 (бо 1 shl (7 - 1)). }
    Check('верхн╕й рядок', G[0].Data[0] = 1 shl 6, IntToStr(G[0].Data[0]));
    Check('нижн╕й рядок', G[0].Data[1] = %11100000, IntToStr(G[0].Data[1]));
  end;
end;

procedure TestIgnoresCommentsAndBlanks;
var
  G: TGlyphs;
  Err: string;
begin
  G := FontParse('# коментар' + #10 + #10 + 'U+0042 B' + #10 + '#' + #10,
    Err);
  Check('коментар ╕ порожн╕й рядок пропущено',
    (Err = '') and (Length(G) = 1), Err);
end;

procedure TestErrors;
var
  G: TGlyphs;
  Err: string;
begin
  { Нема╓ рядк╕в п╕д заголовком. }
  G := FontParse('U+0041 A' + #10, Err);
  Check('без рядк╕в - в╕дмова', (G = nil) and (Pos('нема╓ рядк╕в', Err) > 0),
    Err);

  { Рядки р╕зно╖ довжини. }
  G := FontParse('U+0041 A' + #10 + '##' + #10 + '###' + #10, Err);
  Check('рядки р╕зно╖ довжини - в╕дмова',
    (G = nil) and (Pos('р╕зно╖ довжини', Err) > 0), Err);

  { Той самий код дв╕ч╕. }
  G := FontParse('U+0041 A' + #10 + '#' + #10 + 'U+0041 A' + #10 + '#' + #10, Err);
  Check('код дв╕ч╕ - в╕дмова', (G = nil) and (Pos('дв╕ч╕', Err) > 0), Err);

  { Не заголовок л╕тери. }
  G := FontParse('щось ╕нше' + #10 + '#' + #10, Err);
  Check('не заголовок - в╕дмова', (G = nil) and (Pos('не заголовок', Err) > 0),
    Err);
end;

procedure TestEmpty;
var
  G: TGlyphs;
  Err: string;
begin
  G := FontParse('', Err);
  Check('порожн╕й текст - без помилки й без гл╕ф╕в',
    (Err = '') and (Length(G) = 0), Err);
end;

procedure TestFontFind;
var
  G: TGlyphs;
  Err: string;
begin
  G := FontParse('U+0041 A' + #10 + '#' + #10 + 'U+0042 B' + #10 + '#' + #10, Err);
  Check('роз╕брано два гл╕фи', (Err = '') and (Length(G) = 2), Err);
  Check('FontFind знаходить перший', FontFind(G, $41) = 0,
    IntToStr(FontFind(G, $41)));
  Check('FontFind знаходить другий', FontFind(G, $42) = 1,
    IntToStr(FontFind(G, $42)));
  Check('FontFind не знаходить чужого', FontFind(G, $43) = -1,
    IntToStr(FontFind(G, $43)));
end;

var
  WantSelftest: Boolean;
  I: Integer;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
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
  WriteLn(Format('Перев╕рок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('╢ невдач╕');
    Halt(1);
  end;
  WriteLn('ус╕ перев╕рки пройдено');
  Halt(0);
end.
