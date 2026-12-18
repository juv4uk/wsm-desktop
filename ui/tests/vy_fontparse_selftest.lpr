{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест FontParse: розб╕р текстового опису шрифту.

  Шрифт зада╓ться текстом, ╕ кожна помилка тут ста╓ або мовчазно
  з╕псованою л╕терою на екран╕, або зрозум╕лою в╕дмовою. Перев╕ря╓мо
  саме те, що в╕дмови справд╕ в╕дмовляють, а не ковтають помилку.

  Запуск: vy_fontparse_selftest --selftest }

program vy_fontparse_selftest;

{$mode objfpc}{$H+}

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
  Check(#$CF#$C4#$C9#$CE' '#$C7#$CC#$A6#$C6' '#$D2#$CF#$DA#$A6#$C2#$D2#$C1#$CE#$CF'', (Err = '') and (Length(G) = 1), Err);
  if Length(G) = 1 then
  begin
    Check(#$CB#$CF#$C4' '#$CC#$A6#$D4#$C5#$D2#$C9'', G[0].Code = $41, IntToStr(G[0].Code));
    Check(#$DB#$C9#$D2#$C9#$CE#$C1' 3', G[0].Width = 3, IntToStr(G[0].Width));
    { Верхн╕й рядок '.#.' - б╕т 6 (бо 1 shl (7 - 1)). }
    Check(#$D7#$C5#$D2#$C8#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB'', G[0].Data[0] = 1 shl 6, IntToStr(G[0].Data[0]));
    Check(#$CE#$C9#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB'', G[0].Data[1] = %11100000, IntToStr(G[0].Data[1]));
  end;
end;

procedure TestIgnoresCommentsAndBlanks;
var
  G: TGlyphs;
  Err: string;
begin
  G := FontParse('# '#$CB#$CF#$CD#$C5#$CE#$D4#$C1#$D2'' + #10 + #10 + 'U+0042 B' + #10 + '#' + #10,
    Err);
  Check(#$CB#$CF#$CD#$C5#$CE#$D4#$C1#$D2' '#$A6' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$D0#$D2#$CF#$D0#$D5#$DD#$C5#$CE#$CF'',
    (Err = '') and (Length(G) = 1), Err);
end;

procedure TestErrors;
var
  G: TGlyphs;
  Err: string;
begin
  { Нема╓ рядк╕в п╕д заголовком. }
  G := FontParse('U+0041 A' + #10, Err);
  Check(#$C2#$C5#$DA' '#$D2#$D1#$C4#$CB#$A6#$D7' - '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'', (G = nil) and (Pos(#$CE#$C5#$CD#$C1#$A4' '#$D2#$D1#$C4#$CB#$A6#$D7'', Err) > 0),
    Err);

  { Рядки р╕зно╖ довжини. }
  G := FontParse('U+0041 A' + #10 + '##' + #10 + '###' + #10, Err);
  Check(#$D2#$D1#$C4#$CB#$C9' '#$D2#$A6#$DA#$CE#$CF#$A7' '#$C4#$CF#$D7#$D6#$C9#$CE#$C9' - '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'',
    (G = nil) and (Pos(#$D2#$A6#$DA#$CE#$CF#$A7' '#$C4#$CF#$D7#$D6#$C9#$CE#$C9'', Err) > 0), Err);

  { Той самий код дв╕ч╕. }
  G := FontParse('U+0041 A' + #10 + '#' + #10 + 'U+0041 A' + #10 + '#' + #10, Err);
  Check(#$CB#$CF#$C4' '#$C4#$D7#$A6#$DE#$A6' - '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'', (G = nil) and (Pos(#$C4#$D7#$A6#$DE#$A6'', Err) > 0), Err);

  { Не заголовок л╕тери. }
  G := FontParse(#$DD#$CF#$D3#$D8' '#$A6#$CE#$DB#$C5'' + #10 + '#' + #10, Err);
  Check(#$CE#$C5' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' - '#$D7#$A6#$C4#$CD#$CF#$D7#$C1'', (G = nil) and (Pos(#$CE#$C5' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB'', Err) > 0),
    Err);
end;

procedure TestEmpty;
var
  G: TGlyphs;
  Err: string;
begin
  G := FontParse('', Err);
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D4#$C5#$CB#$D3#$D4' - '#$C2#$C5#$DA' '#$D0#$CF#$CD#$C9#$CC#$CB#$C9' '#$CA' '#$C2#$C5#$DA' '#$C7#$CC#$A6#$C6#$A6#$D7'',
    (Err = '') and (Length(G) = 0), Err);
end;

procedure TestFontFind;
var
  G: TGlyphs;
  Err: string;
begin
  G := FontParse('U+0041 A' + #10 + '#' + #10 + 'U+0042 B' + #10 + '#' + #10, Err);
  Check(#$D2#$CF#$DA#$A6#$C2#$D2#$C1#$CE#$CF' '#$C4#$D7#$C1' '#$C7#$CC#$A6#$C6#$C9'', (Err = '') and (Length(G) = 2), Err);
  Check('FontFind '#$DA#$CE#$C1#$C8#$CF#$C4#$C9#$D4#$D8' '#$D0#$C5#$D2#$DB#$C9#$CA'', FontFind(G, $41) = 0,
    IntToStr(FontFind(G, $41)));
  Check('FontFind '#$DA#$CE#$C1#$C8#$CF#$C4#$C9#$D4#$D8' '#$C4#$D2#$D5#$C7#$C9#$CA'', FontFind(G, $42) = 1,
    IntToStr(FontFind(G, $42)));
  Check('FontFind '#$CE#$C5' '#$DA#$CE#$C1#$C8#$CF#$C4#$C9#$D4#$D8' '#$DE#$D5#$D6#$CF#$C7#$CF'', FontFind(G, $43) = -1,
    IntToStr(FontFind(G, $43)));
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
    WriteLn('usage: vy_fontparse_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_fontparse: '#$D3#$C1#$CD#$CF#$D4#$C5#$D3#$D4' '#$D2#$CF#$DA#$C2#$CF#$D2#$D5' '#$DB#$D2#$C9#$C6#$D4#$D5'');
  TestSimpleGlyph;
  TestIgnoresCommentsAndBlanks;
  TestErrors;
  TestEmpty;
  TestFontFind;
  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$CE#$C5#$D7#$C4#$C1#$DE': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$B4' '#$CE#$C5#$D7#$C4#$C1#$DE#$A6'');
    Halt(1);
  end;
  WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
  Halt(0);
end.
