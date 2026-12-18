{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Розб╕р шрифту в текстовому формат╕ (опис формату у ui/fonts/vyshneva.txt). Ним користуються
  генератор vy_fontdata (ui/tools) ╕ теми п╕д час роботи системи. Пада╓ на будь-як╕й помилц╕
  формату: нер╕вн╕ рядки, зайв╕ символи, дубль коду, в╕дсутн╕й псевдон╕м, вих╕д за 9 рядк╕в
  ком╕рки чи ширину 8.
}
unit vy_fontparse;

{$mode objfpc}{$H+}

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
    Data: array[0..FontCell - 1] of Byte;   { старший б╕т це л╕вий п╕ксель }
  end;

  TGlyphs = array of TGlyph;
  TLineArray = array of string;

{ Розбира╓ текст шрифту; помилку в╕дда╓ в Error, а не кида╓. Результат впорядкований за кодом. }
function FontParse(const Text: string; out Error: string): TGlyphs;
function FontFind(const G: TGlyphs; Code: LongInt): LongInt;

implementation

function SplitLines(const S: string): TLineArray;
var
  L: TOsStringArray;
  I: LongInt;
begin
  Result := nil;
  L := OsSplitLines(S);
  SetLength(Result, Length(L));
  for I := 0 to High(L) do
    Result[I] := L[I];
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
  Code := OsStrToIntDef('$' + H, -1);
  Result := Code >= 0;
end;

function Tokens(const S: string): TLineArray;
var
  I, Start, N: LongInt;
begin
  Result := nil;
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

function FontParse(const Text: string; out Error: string): TGlyphs;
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
  Result := nil;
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
    { псевдон╕м: U+XXXX назва = U+YYYY }
    if (Length(T) = 4) and (T[2] = '=') and ParseCode(T[0], Code) and ParseCode(T[3], Target) then
    begin
      if SeenCode(Result, AFrom, NA, Code) then
        begin Error := 'U+' + OsIntToHex(Code, 4) + ' '#$DA#$C1#$C4#$C1#$CE#$CF' '#$C4#$D7#$A6#$DE#$A6''; Exit(nil); end;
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
      begin Error := #$D2#$D1#$C4#$CF#$CB' ' + OsIntToStr(I) + ': '#$CE#$C5' '#$DA#$C1#$C7#$CF#$CC#$CF#$D7#$CF#$CB' '#$CC#$A6#$D4#$C5#$D2#$C9': ' + Raw; Exit(nil); end;
    if Length(T) = 3 then
      Y := OsStrToIntDef(Copy(T[2], 3, 9), 0);
    if SeenCode(Result, AFrom, NA, Code) then
      begin Error := 'U+' + OsIntToHex(Code, 4) + ' '#$DA#$C1#$C4#$C1#$CE#$CF' '#$C4#$D7#$A6#$DE#$A6''; Exit(nil); end;
    SetLength(Rows, 0);
    while (I < Length(Lines)) and OnlyDots(OsTrim(Lines[I])) do
    begin
      SetLength(Rows, Length(Rows) + 1);
      Rows[High(Rows)] := OsTrim(Lines[I]);
      Inc(I);
    end;
    if Length(Rows) = 0 then
      begin Error := 'U+' + OsIntToHex(Code, 4) + ': '#$CE#$C5#$CD#$C1#$A4' '#$D2#$D1#$C4#$CB#$A6#$D7''; Exit(nil); end;
    Width := Length(Rows[0]);
    for K := 0 to High(Rows) do
      if Length(Rows[K]) <> Width then
        begin Error := 'U+' + OsIntToHex(Code, 4) + ': '#$D2#$D1#$C4#$CB#$C9' '#$D2#$A6#$DA#$CE#$CF#$A7' '#$C4#$CF#$D7#$D6#$C9#$CE#$C9''; Exit(nil); end;
    if (Width < 1) or (Width > FontMaxW) then
      begin Error := 'U+' + OsIntToHex(Code, 4) + ': '#$DB#$C9#$D2#$C9#$CE#$C1' ' + OsIntToStr(Width) + ' '#$D0#$CF#$DA#$C1' 1..' + OsIntToStr(FontMaxW); Exit(nil); end;
    if Y + Length(Rows) > FontCell then
      begin Error := 'U+' + OsIntToHex(Code, 4) + ': '#$D7#$C9#$C8#$CF#$C4#$C9#$D4#$D8' '#$DA#$C1' ' + OsIntToStr(FontCell) + ' '#$D2#$D1#$C4#$CB#$A6#$D7' '#$CB#$CF#$CD#$A6#$D2#$CB#$C9''; Exit(nil); end;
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
      begin Error := 'U+' + OsIntToHex(AFrom[J], 4) + ': '#$D0#$D3#$C5#$D7#$C4#$CF#$CE#$A6#$CD' '#$CE#$C1' '#$D7#$A6#$C4#$D3#$D5#$D4#$CE#$C0' U+' + OsIntToHex(ATo[J], 4); Exit(nil); end;
    G := Result[At];
    G.Code := AFrom[J];
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := G;
  end;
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

end.
