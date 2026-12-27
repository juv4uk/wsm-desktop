{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Розбір шрифту в текстовому форматі (опис формату у ui/fonts/vyshneva.txt). Ним користуються
  генератор vy_fontdata (ui/tools) і теми під час роботи системи. Падає на будь-якій помилці
  формату: нерівні рядки, зайві символи, дубль коду, відсутній псевдонім, вихід за 9 рядків
  комірки чи ширину 8.
}
unit vy_fontparse;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  vy_os;

const
  FontCell = 9;
  FontMaxW = 8;

type

  TGlyph = record
    Code: LongInt;
    Width: LongInt;
    Data: array[0..FontCell - 1] of Byte;   { старший біт це лівий піксель }
  end;

  TGlyphs = array of TGlyph;
  TLineArray = array of string;

{ Розбирає текст шрифту; помилку віддає в Error, а не кидає. Результат впорядкований за кодом. }
function FontParse(const Text: string; var Error: string): TGlyphs;
function FontFind(const G: TGlyphs; Code: LongInt): LongInt;

implementation

function SplitLines(const S: string): TLineArray;
var
  L: TOsStringArray;
  I: LongInt;
begin
  SplitLines := nil;
  L := OsSplitLines(S);
  SetLength(SplitLines, Length(L));
  for I := 0 to High(L) do
    SplitLines[I] := L[I];
end;

function FontFind(const G: TGlyphs; Code: LongInt): LongInt;
var
  I: LongInt;
begin
  for I := 0 to High(G) do
    if G[I].Code = Code then
      begin FontFind := I; Exit; end;
  FontFind := -1;
end;

function ParseCode(const Tok: string; var Code: LongInt): Boolean;
var
  I: LongInt;
  H: string;
begin
  ParseCode := False;
  Code := 0;
  if (Length(Tok) < 6) or (Length(Tok) > 8) or (Copy(Tok, 1, 2) <> 'U+') then
    Exit;
  H := Copy(Tok, 3, Length(Tok));
  for I := 1 to Length(H) do
    if not (H[I] in ['0'..'9', 'A'..'F']) then
      Exit;
  Code := OsStrToIntDef('$' + H, -1);
  ParseCode := Code >= 0;
end;

function Tokens(const S: string): TLineArray;
var
  I, Start, N: LongInt;
begin
  Tokens := nil;
  N := 0;
  I := 1;
  while I <= Length(S) do
  begin
    while (I <= Length(S)) and (S[I] in [' ', #9]) do Inc(I);
    Start := I;
    while (I <= Length(S)) and not (S[I] in [' ', #9]) do Inc(I);
    if I > Start then
    begin
      SetLength(Tokens, N + 1);
      Tokens[N] := Copy(S, Start, I - Start);
      Inc(N);
    end;
  end;
end;

function OnlyDots(const S: string): Boolean;
var
  I: LongInt;
begin
  OnlyDots := S <> '';
  for I := 1 to Length(S) do
    if not (S[I] in ['#', '.']) then
      begin OnlyDots := False; Exit; end;
end;

function SeenCode(const G: TGlyphs; const A: array of LongInt; N, ACode: LongInt): Boolean;
var
  I: LongInt;
begin
  SeenCode := FontFind(G, ACode) >= 0;
  for I := 0 to N - 1 do
    if A[I] = ACode then
      begin SeenCode := True; Exit; end;
end;

function FontParse(const Text: string; var Error: string): TGlyphs;
var
  Lines: TLineArray;
  I, Code, Target, Y, K, C, Width, NA, J, At: LongInt;
  Raw, Row: string;
  T: TLineArray;
  Rows: array of string;
  AFrom, ATo: array of LongInt;
  G: TGlyph;
begin
  Error := '';
  FontParse := nil;
  SetLength(AFrom, 0);
  SetLength(ATo, 0);
  NA := 0;
  Lines := SplitLines(Text);
  I := 0;
  while I < Length(Lines) do
  begin
    Raw := OsTrimRight(Lines[I]);
    Inc(I);
    if (Raw = '') or (Raw[1] = '#') then
      Continue;
    T := Tokens(Raw);
    { псевдонім: U+XXXX назва = U+YYYY }
    if (Length(T) = 4) and (T[2] = '=') and ParseCode(T[0], Code) and ParseCode(T[3], Target) then
    begin
      if SeenCode(FontParse, AFrom, NA, Code) then
        begin Error := 'U+' + OsIntToHex(Code, 4) + ' задано двічі'; FontParse := nil; Exit; end;
      SetLength(AFrom, NA + 1);
      SetLength(ATo, NA + 1);
      AFrom[NA] := Code;
      ATo[NA] := Target;
      Inc(NA);
      Continue;
    end;
    Y := 0;
    if not (((Length(T) = 2) or ((Length(T) = 3) and (Copy(T[2], 1, 2) = 'y=') and
        (Length(T[2]) > 2) and (OsStrToIntDef(Copy(T[2], 3, 9), -1) >= 0))) and ParseCode(T[0], Code)) then
      begin Error := 'рядок ' + OsIntToStr(I) + ': не заголовок літери: ' + Raw; FontParse := nil; Exit; end;
    if Length(T) = 3 then
      Y := OsStrToIntDef(Copy(T[2], 3, 9), 0);
    if SeenCode(FontParse, AFrom, NA, Code) then
      begin Error := 'U+' + OsIntToHex(Code, 4) + ' задано двічі'; FontParse := nil; Exit; end;
    SetLength(Rows, 0);
    while (I < Length(Lines)) and OnlyDots(OsTrim(Lines[I])) do
    begin
      SetLength(Rows, Length(Rows) + 1);
      Rows[High(Rows)] := OsTrim(Lines[I]);
      Inc(I);
    end;
    if Length(Rows) = 0 then
      begin Error := 'U+' + OsIntToHex(Code, 4) + ': немає рядків'; FontParse := nil; Exit; end;
    Width := Length(Rows[0]);
    for K := 0 to High(Rows) do
      if Length(Rows[K]) <> Width then
        begin Error := 'U+' + OsIntToHex(Code, 4) + ': рядки різної довжини'; FontParse := nil; Exit; end;
    if (Width < 1) or (Width > FontMaxW) then
      begin Error := 'U+' + OsIntToHex(Code, 4) + ': ширина ' + OsIntToStr(Width) + ' поза 1..' + OsIntToStr(FontMaxW); FontParse := nil; Exit; end;
    if Y + Length(Rows) > FontCell then
      begin Error := 'U+' + OsIntToHex(Code, 4) + ': виходить за ' + OsIntToStr(FontCell) + ' рядків комірки'; FontParse := nil; Exit; end;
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
    SetLength(FontParse, Length(FontParse) + 1);
    FontParse[High(FontParse)] := G;
  end;
  for J := 0 to NA - 1 do
  begin
    At := FontFind(FontParse, ATo[J]);
    if At < 0 then
      begin Error := 'U+' + OsIntToHex(AFrom[J], 4) + ': псевдонім на відсутню U+' + OsIntToHex(ATo[J], 4); FontParse := nil; Exit; end;
    G := FontParse[At];
    G.Code := AFrom[J];
    SetLength(FontParse, Length(FontParse) + 1);
    FontParse[High(FontParse)] := G;
  end;
  { за кодом }
  for I := 1 to High(FontParse) do
  begin
    G := FontParse[I];
    J := I - 1;
    while (J >= 0) and (FontParse[J].Code > G.Code) do
    begin
      FontParse[J + 1] := FontParse[J];
      Dec(J);
    end;
    FontParse[J + 1] := G;
  end;
end;

end.
