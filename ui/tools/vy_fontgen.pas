{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Розб╕р шрифту ui/fonts/vyshneva.txt ╕ породження ui/src/vy_fontdata.pas (чистий FPC,
  зам╕ню╓ tools/gen_font.py). Розб╕р пада╓ на будь-як╕й помилц╕ формату: нер╕вн╕ рядки,
  зайв╕ символи, дубль коду, в╕дсутн╕й псевдон╕м, вих╕д за 9 рядк╕в ком╕рки чи ширину 8.
}
unit vy_fontgen;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

interface

uses
  SysUtils, Classes, vy_fontparse;

const
  FontCell = vy_fontparse.FontCell;
  FontMaxW = vy_fontparse.FontMaxW;

type
  TGlyph = vy_fontparse.TGlyph;
  TGlyphs = vy_fontparse.TGlyphs;

{ Розбира╓ текст шрифту (vy_fontparse); помилку в╕дда╓ в Error. }
function FontParse(const Text: string; out Error: string): TGlyphs;
{ Текст vy_fontdata.pas для цих л╕тер. }
function FontRender(const G: TGlyphs): string;
function FontFind(const G: TGlyphs; Code: LongInt): LongInt;

implementation

function FontParse(const Text: string; out Error: string): TGlyphs;
begin
  Result := vy_fontparse.FontParse(Text, Error);
  { Вбудований шрифт останн╕й: зам╕ну для нев╕домих символ╕в мусить мати в╕н. }
  if vy_fontparse.FontFind(Result, $FFFD) < 0 then
    Error := 'потр╕бна л╕тера-зам╕на U+FFFD';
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
    '{ ЗГЕНЕРОВАНО з ui/fonts/vyshneva.txt командою ui/tools/gen_font. Не правити вручну. }'#10 +
    'unit vy_fontdata;'#10#10 +
    '{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}'#10#10 +
    'interface'#10#10 +
    'const'#10 +
    '  FontCellH = ' + IntToStr(FontCell) + ';   { рядк╕в у ком╕рц╕; велик╕ л╕тери займають 0..6 }'#10 +
    '  FontBaseRow = 6;   { рядок базово╖ л╕н╕╖ }'#10 +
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
  S := S + #10'  );'#10#10 + '  { 9 байт╕в на л╕теру, старший б╕т це л╕вий п╕ксель }'#10 +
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
