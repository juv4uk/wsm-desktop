{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Лексер підмножини Pascal: лише те, що потрібно ядру й утилітам Вишні.
  Ніяких рядкових типів RTL — тільки масив символів і вказівник. }
unit vp_lexer;

{$mode objfpc}{$H+}

interface

type
  TKind = (
    tkEnd, tkIdent, tkNumber, tkString,
    tkPlus, tkMinus, tkStar, tkSlash,
    tkEq, tkNe, tkLt, tkLe, tkGt, tkGe,
    tkAssign, tkDot, tkComma, tkColon, tkSemi,
    tkLParen, tkRParen, tkLBrack, tkRBrack,
    tkBad
  );

  TToken = record
    Kind: TKind;
    Start: LongInt;   { зсув у джерелі }
    Len: LongInt;
    Value: Int64;     { для tkNumber }
  end;

  TScanner = record
    Src: PChar;
    Pos: LongInt;
    Len: LongInt;
  end;

procedure ScanInit(var S: TScanner; Src: PChar; Len: LongInt);
function ScanNext(var S: TScanner): TToken;
function KindName(K: TKind): PChar;

implementation

procedure ScanInit(var S: TScanner; Src: PChar; Len: LongInt);
begin
  S.Src := Src;
  S.Pos := 0;
  S.Len := Len;
end;

function At(const S: TScanner; I: LongInt): Char;
begin
  if (I >= 0) and (I < S.Len) then
    Result := S.Src[I]
  else
    Result := #0;
end;

function IsDigit(C: Char): Boolean;
begin
  Result := (C >= '0') and (C <= '9');
end;

function IsAlpha(C: Char): Boolean;
begin
  Result := ((C >= 'a') and (C <= 'z')) or ((C >= 'A') and (C <= 'Z')) or (C = '_');
end;

procedure SkipSpaceAndComments(var S: TScanner);
var
  C, N: Char;
begin
  repeat
    C := At(S, S.Pos);
    if (C = ' ') or (C = #9) or (C = #10) or (C = #13) then
      Inc(S.Pos)
    else if (C = '/') and (At(S, S.Pos + 1) = '/') then
    begin
      while (S.Pos < S.Len) and (At(S, S.Pos) <> #10) do
        Inc(S.Pos);
    end
    else if (C = '{') then
    begin
      while (S.Pos < S.Len) and (At(S, S.Pos) <> '}') do
        Inc(S.Pos);
      if S.Pos < S.Len then
        Inc(S.Pos);
    end
    else if (C = '(') and (At(S, S.Pos + 1) = '*') then
    begin
      Inc(S.Pos, 2);
      repeat
        C := At(S, S.Pos);
        N := At(S, S.Pos + 1);
        if (C = #0) and (S.Pos >= S.Len) then
          Break;
        Inc(S.Pos);
      until (C = '*') and (N = ')');
    end
    else
      Break;
  until False;
end;

function ScanNext(var S: TScanner): TToken;
var
  C, N: Char;
  Start: LongInt;
  V: Int64;
begin
  SkipSpaceAndComments(S);
  Result.Kind := tkEnd;
  Result.Start := S.Pos;
  Result.Len := 0;
  Result.Value := 0;
  if S.Pos >= S.Len then
    Exit;

  C := At(S, S.Pos);
  Start := S.Pos;

  { Ідентифікатор або ключове слово — розрізняє парсер, не лексер. }
  if IsAlpha(C) then
  begin
    while (S.Pos < S.Len) and (IsAlpha(At(S, S.Pos)) or IsDigit(At(S, S.Pos))) do
      Inc(S.Pos);
    Result.Kind := tkIdent;
    Result.Start := Start;
    Result.Len := S.Pos - Start;
    Exit;
  end;

  { Число: десяткове або $hex. }
  if IsDigit(C) or ((C = '$') and IsDigit(At(S, S.Pos + 1))) then
  begin
    V := 0;
    if C = '$' then
    begin
      Inc(S.Pos);
      while S.Pos < S.Len do
      begin
        C := At(S, S.Pos);
        if (C >= '0') and (C <= '9') then
          V := V * 16 + (Ord(C) - Ord('0'))
        else if (C >= 'a') and (C <= 'f') then
          V := V * 16 + (Ord(C) - Ord('a') + 10)
        else if (C >= 'A') and (C <= 'F') then
          V := V * 16 + (Ord(C) - Ord('A') + 10)
        else
          Break;
        Inc(S.Pos);
      end;
    end
    else
      while (S.Pos < S.Len) and IsDigit(At(S, S.Pos)) do
      begin
        V := V * 10 + (Ord(At(S, S.Pos)) - Ord('0'));
        Inc(S.Pos);
      end;
    Result.Kind := tkNumber;
    Result.Start := Start;
    Result.Len := S.Pos - Start;
    Result.Value := V;
    Exit;
  end;

  { Рядок в одинарних лапках; подвоєна лапка — це одна лапка. }
  if C = '''' then
  begin
    Inc(S.Pos);
    while S.Pos < S.Len do
    begin
      if At(S, S.Pos) = '''' then
      begin
        Inc(S.Pos);
        if At(S, S.Pos) <> '''' then
          Break;
      end;
      Inc(S.Pos);
    end;
    Result.Kind := tkString;
    Result.Start := Start;
    Result.Len := S.Pos - Start;
    Exit;
  end;

  N := At(S, S.Pos + 1);
  Inc(S.Pos);
  case C of
    '+': Result.Kind := tkPlus;
    '-': Result.Kind := tkMinus;
    '*': Result.Kind := tkStar;
    '/': Result.Kind := tkSlash;
    '=': Result.Kind := tkEq;
    '.': Result.Kind := tkDot;
    ',': Result.Kind := tkComma;
    ';': Result.Kind := tkSemi;
    '(': Result.Kind := tkLParen;
    ')': Result.Kind := tkRParen;
    '[': Result.Kind := tkLBrack;
    ']': Result.Kind := tkRBrack;
    ':':
      if N = '=' then
      begin
        Inc(S.Pos);
        Result.Kind := tkAssign;
      end
      else
        Result.Kind := tkColon;
    '<':
      if N = '=' then
      begin
        Inc(S.Pos);
        Result.Kind := tkLe;
      end
      else if N = '>' then
      begin
        Inc(S.Pos);
        Result.Kind := tkNe;
      end
      else
        Result.Kind := tkLt;
    '>':
      if N = '=' then
      begin
        Inc(S.Pos);
        Result.Kind := tkGe;
      end
      else
        Result.Kind := tkGt;
  else
    Result.Kind := tkBad;
  end;
  Result.Start := Start;
  Result.Len := S.Pos - Start;
end;

function KindName(K: TKind): PChar;
begin
  case K of
    tkEnd: Result := 'end';
    tkIdent: Result := 'ident';
    tkNumber: Result := 'number';
    tkString: Result := 'string';
    tkPlus: Result := '+';
    tkMinus: Result := '-';
    tkStar: Result := '*';
    tkSlash: Result := '/';
    tkEq: Result := '=';
    tkNe: Result := '<>';
    tkLt: Result := '<';
    tkLe: Result := '<=';
    tkGt: Result := '>';
    tkGe: Result := '>=';
    tkAssign: Result := ':=';
    tkDot: Result := '.';
    tkComma: Result := ',';
    tkColon: Result := ':';
    tkSemi: Result := ';';
    tkLParen: Result := '(';
    tkRParen: Result := ')';
    tkLBrack: Result := '[';
    tkRBrack: Result := ']';
  else
    Result := 'bad';
  end;
end;

end.
