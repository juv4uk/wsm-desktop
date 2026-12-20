{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Розбір шрифту ui/fonts/vyshneva.txt і породження ui/src/vy_fontdata.pas (чистий FPC,
  замінює tools/gen_font.py). Розбір падає на будь-якій помилці формату: нерівні рядки,
  зайві символи, дубль коду, відсутній псевдонім, вихід за 9 рядків комірки чи ширину 8.
}
unit vy_fontgen;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

interface

uses
  SysUtils, Classes, vy_fontparse;

const
  FontCell = vy_fontparse.FontCell;
  FontMaxW = vy_fontparse.FontMaxW;

type
  TGlyph = vy_fontparse.TGlyph;
  TGlyphs = vy_fontparse.TGlyphs;

{ Розбирає текст шрифту (vy_fontparse); помилку віддає в Error. }
function FontParse(const Text: string; out Error: string): TGlyphs;
{ Текст vy_fontdata.pas для цих літер. }
function FontRender(const G: TGlyphs): string;
function FontFind(const G: TGlyphs; Code: LongInt): LongInt;

implementation

function FontParse(const Text: string; out Error: string): TGlyphs;
begin
  Result := vy_fontparse.FontParse(Text, Error);
  { ÷будований шрифт останній: заміну для невідомих символів мусить мати він. }
  if vy_fontparse.FontFind(Result, $FFFD) < 0 then
    Error := 'потрібна літера-заміна U+FFFD';
end;

function FontFind(const G: TGlyphs; Code: LongInt): LongInt;
begin
  Result := vy_fontparse.FontFind(G, Code);
end;

function FontRender(const G: TGlyphs): string;
var
  N, K, B: LongInt;
  S: string;
begin
  N := Length(G);
  S := '{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }'#10 +
    '{ ЗГЕНЕРО÷АНО з ui/fonts/vyshneva.txt командою ui/tools/gen_font. Не правити вручну. }'#10 +
    'unit vy_fontdata;'#10#10 +
    '{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}'#10#10 +
    'interface'#10#10 +
    'const'#10 +
    '  FontCellH = ' + IntToStr(FontCell) + ';   { рядків у комірці; великі літери займають 0..6 }'#10 +
    '  FontBaseRow = 6;   { рядок базової лінії }'#10 +
    '  GlyphCount = ' + IntToStr(N) + ';'#10#10 +
    '  GlyphCode: array[0..' + IntToStr(N - 1) + '] of LongInt = ('#10 + '    ';
  for K := 0 to N - 1 do
  begin
    S := S + '$' + IntToHex(G[K].Code, 4);
    if K < N - 1 then
      if (K + 1) mod 8 = 0 then S := S + ','#10 + '    ' else S := S + ', ';
  end;
  S := S + #10'  );'#10#10 + '  GlyphWidth: array[0..' + IntToStr(N - 1) + '] of Byte = ('#10 + '    ';
  for K := 0 to N - 1 do
  begin
    S := S + IntToStr(G[K].Width);
    if K < N - 1 then
      if (K + 1) mod 16 = 0 then S := S + ','#10 + '    ' else S := S + ', ';
  end;
  S := S + #10'  );'#10#10 + '  { 9 байтів на літеру, старший біт це лівий піксель }'#10 +
    '  GlyphBits: array[0..' + IntToStr(N * FontCell - 1) + '] of Byte = ('#10 + '    ';
  for K := 0 to N - 1 do
  begin
    for B := 0 to FontCell - 1 do
    begin
      S := S + '$' + IntToHex(G[K].Data[B], 2);
      if B < FontCell - 1 then S := S + ', ';
    end;
    if K < N - 1 then S := S + ','#10 + '    ';
  end;
  S := S + #10'  );'#10#10 + 'implementation'#10#10 + 'end.'#10;
  Result := S;
end;

end.
