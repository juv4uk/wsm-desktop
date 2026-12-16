{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Розбір шрифту ui/fonts/vyshneva.txt і породження ui/src/vy_fontdata.pas (чистий FPC,
  замінює tools/gen_font.py). Розбір падає на будь-якій помилці формату: нерівні рядки,
  зайві символи, дубль коду, відсутній псевдонім, вихід за 9 рядків комірки чи ширину 8.
}
unit vy_fontgen;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes;

const
  FontCell = 9;
  FontMaxW = 8;

type
  EFontError = class(Exception);

  TGlyph = record
    Code: LongInt;
    Width: LongInt;
    Data: array[0..FontCell - 1] of Byte;   { старший біт це лівий піксель }
  end;

  TGlyphs = array of TGlyph;
  TLineArray = array of string;

{ Розбирає текст шрифту; кидає EFontError. Результат впорядкований за кодом. }
function FontParse(const Text: string): TGlyphs;
{ Текст vy_fontdata.pas для цих літер. }
function FontRender(const G: TGlyphs): string;
function FontFind(const G: TGlyphs; Code: LongInt): LongInt;

implementation

function SplitLines(const S: string): TLineArray;
var
  L: TStringList;
  I: LongInt;
begin
  L := TStringList.Create;
  try
    L.Text := S;
    SetLength(Result, L.Count);
    for I := 0 to L.Count - 1 do
      Result[I] := L[I];
  finally
    L.Free;
  end;
end;

function FontFind(const G: TGlyphs; Code: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := 0 to High(G) do
    if G[I].Code = Code then
      Exit(I);
  Result := -1;
end;

function ParseCode(const Tok: string; out Code: LongInt): Boolean;
var
  I: LongInt;
  H: string;
begin
  Result := False;
  Code := 0;
  if (Length(Tok) < 6) or (Length(Tok) > 8) or (Copy(Tok, 1, 2) <> 'U+') then
    Exit;
  H := Copy(Tok, 3, Length(Tok));
  for I := 1 to Length(H) do
    if not (H[I] in ['0'..'9', 'A'..'F']) then
      Exit;
  Code := StrToInt('$' + H);
  Result := True;
end;

function Tokens(const S: string): TLineArray;
var
  I, Start, N: LongInt;
begin
  SetLength(Result, 0);
  N := 0;
  I := 1;
  while I <= Length(S) do
  begin
    while (I <= Length(S)) and (S[I] in [' ', #9]) do Inc(I);
    Start := I;
    while (I <= Length(S)) and not (S[I] in [' ', #9]) do Inc(I);
    if I > Start then
    begin
      SetLength(Result, N + 1);
      Result[N] := Copy(S, Start, I - Start);
      Inc(N);
    end;
  end;
end;

function OnlyDots(const S: string): Boolean;
var
  I: LongInt;
begin
  Result := S <> '';
  for I := 1 to Length(S) do
    if not (S[I] in ['#', '.']) then
      Exit(False);
end;

function SeenCode(const G: TGlyphs; const A: array of LongInt; N, ACode: LongInt): Boolean;
var
  I: LongInt;
begin
  Result := FontFind(G, ACode) >= 0;
  for I := 0 to N - 1 do
    if A[I] = ACode then
      Exit(True);
end;

function FontParse(const Text: string): TGlyphs;
var
  Lines: TLineArray;
  I, Code, Target, Y, K, C, Width, NA, J, At: LongInt;
  Raw, Row: string;
  T: TLineArray;
  Rows: array of string;
  AFrom, ATo: array of LongInt;
  G: TGlyph;
begin
  SetLength(Result, 0);
  SetLength(AFrom, 0);
  SetLength(ATo, 0);
  NA := 0;
  Lines := SplitLines(Text);
  I := 0;
  while I < Length(Lines) do
  begin
    Raw := TrimRight(Lines[I]);
    Inc(I);
    if (Raw = '') or (Raw[1] = '#') then
      Continue;
    T := Tokens(Raw);
    { псевдонім: U+XXXX назва = U+YYYY }
    if (Length(T) = 4) and (T[2] = '=') and ParseCode(T[0], Code) and ParseCode(T[3], Target) then
    begin
      if SeenCode(Result, AFrom, NA, Code) then
        raise EFontError.CreateFmt('U+%.4X задано двічі', [Code]);
      SetLength(AFrom, NA + 1);
      SetLength(ATo, NA + 1);
      AFrom[NA] := Code;
      ATo[NA] := Target;
      Inc(NA);
      Continue;
    end;
    Y := 0;
    if not (((Length(T) = 2) or ((Length(T) = 3) and (Copy(T[2], 1, 2) = 'y=') and
        (Length(T[2]) > 2) and (StrToIntDef(Copy(T[2], 3, 9), -1) >= 0))) and ParseCode(T[0], Code)) then
      raise EFontError.CreateFmt('рядок %d: не заголовок літери: %s', [I, Raw]);
    if Length(T) = 3 then
      Y := StrToInt(Copy(T[2], 3, 9));
    if SeenCode(Result, AFrom, NA, Code) then
      raise EFontError.CreateFmt('U+%.4X задано двічі', [Code]);
    SetLength(Rows, 0);
    while (I < Length(Lines)) and OnlyDots(Trim(Lines[I])) do
    begin
      SetLength(Rows, Length(Rows) + 1);
      Rows[High(Rows)] := Trim(Lines[I]);
      Inc(I);
    end;
    if Length(Rows) = 0 then
      raise EFontError.CreateFmt('U+%.4X: немає рядків', [Code]);
    Width := Length(Rows[0]);
    for K := 0 to High(Rows) do
      if Length(Rows[K]) <> Width then
        raise EFontError.CreateFmt('U+%.4X: рядки різної довжини', [Code]);
    if (Width < 1) or (Width > FontMaxW) then
      raise EFontError.CreateFmt('U+%.4X: ширина %d поза 1..%d', [Code, Width, FontMaxW]);
    if Y + Length(Rows) > FontCell then
      raise EFontError.CreateFmt('U+%.4X: виходить за %d рядків комірки', [Code, FontCell]);
    FillChar(G, SizeOf(G), 0);
    G.Code := Code;
    G.Width := Width;
    for K := 0 to High(Rows) do
    begin
      Row := Rows[K];
      for C := 0 to Width - 1 do
        if Row[C + 1] = '#' then
          G.Data[Y + K] := G.Data[Y + K] or (1 shl (7 - C));
    end;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := G;
  end;
  for J := 0 to NA - 1 do
  begin
    At := FontFind(Result, ATo[J]);
    if At < 0 then
      raise EFontError.CreateFmt('U+%.4X: псевдонім на відсутню U+%.4X', [AFrom[J], ATo[J]]);
    G := Result[At];
    G.Code := AFrom[J];
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := G;
  end;
  if FontFind(Result, $FFFD) < 0 then
    raise EFontError.Create('потрібна літера-заміна U+FFFD');
  { за кодом }
  for I := 1 to High(Result) do
  begin
    G := Result[I];
    J := I - 1;
    while (J >= 0) and (Result[J].Code > G.Code) do
    begin
      Result[J + 1] := Result[J];
      Dec(J);
    end;
    Result[J + 1] := G;
  end;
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
    '{$mode objfpc}{$H+}'#10#10 +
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
