{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 VOLNOSTI authors }
{ Лексер Pascal Core. Не використовує керованих рядків або heap-об'єктів. }
unit vp_lexer;

{$mode objfpc}{$H+}

interface

type
  TKind = (
    tkEnd, tkIdent, tkNumber, tkString,
    tkPlus, tkMinus, tkStar, tkSlash,
    tkEq, tkNe, tkLt, tkLe, tkGt, tkGe,
    tkAssign, tkDot, tkRange, tkComma, tkColon, tkSemi,
    tkLParen, tkRParen, tkLBrack, tkRBrack, tkCaret, tkAt,
    tkBad
  );

  TToken = record
    Kind: TKind;
    Start: LongInt;
    Len: LongInt;
    Value: Int64;
  end;

  TScanner = record
    Src: PChar;
    Pos: LongInt;
    Len: LongInt;
    Failed: Boolean;
    ErrorAt: LongInt;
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
  S.Failed := (Src = nil) or (Len < 0);
  S.ErrorAt := 0;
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

function IsHexDigit(C: Char): Boolean;
begin
  Result := IsDigit(C) or ((C >= 'a') and (C <= 'f')) or
    ((C >= 'A') and (C <= 'F'));
end;

function HexValue(C: Char): LongInt;
begin
  if IsDigit(C) then
    Result := Ord(C) - Ord('0')
  else if (C >= 'a') and (C <= 'f') then
    Result := Ord(C) - Ord('a') + 10
  else
    Result := Ord(C) - Ord('A') + 10;
end;

function IsAlpha(C: Char): Boolean;
begin
  Result := ((C >= 'a') and (C <= 'z')) or
    ((C >= 'A') and (C <= 'Z')) or (C = '_');
end;

procedure MarkBad(var S: TScanner; AtPos: LongInt);
begin
  if not S.Failed then
  begin
    S.Failed := True;
    S.ErrorAt := AtPos;
  end;
end;

procedure SkipSpaceAndComments(var S: TScanner);
var
  C, N: Char;
  CommentStart: LongInt;
  Closed: Boolean;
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
    else if C = '{' then
    begin
      CommentStart := S.Pos;
      if At(S, S.Pos + 1) = '
      while S.Pos < S.Len do
      begin
        C := At(S, S.Pos);
        N := At(S, S.Pos + 1);
        if (C = '*') and (N = ')') then
        begin
          Inc(S.Pos, 2);
          Closed := True;
          Break;
        end;
        Inc(S.Pos);
      end;
      if not Closed then
        MarkBad(S, CommentStart);
    end
    else
      Break;
  until (S.Pos >= S.Len) or S.Failed;
end;

function ScanNext(var S: TScanner): TToken;
var
  C, N: Char;
  Start: LongInt;
  V, Digit, Base: Int64;
  Overflowed, Closed: Boolean;
begin
  Result.Kind := tkEnd;
  Result.Start := S.Pos;
  Result.Len := 0;
  Result.Value := 0;

  if S.Failed then
  begin
    Result.Kind := tkBad;
    Result.Start := S.ErrorAt;
    Exit;
  end;

  SkipSpaceAndComments(S);
  Result.Start := S.Pos;
  if S.Failed then
  begin
    Result.Kind := tkBad;
    Result.Start := S.ErrorAt;
    Exit;
  end;
  if S.Pos >= S.Len then
    Exit;

  C := At(S, S.Pos);
  Start := S.Pos;

  if IsAlpha(C) then
  begin
    while (S.Pos < S.Len) and
      (IsAlpha(At(S, S.Pos)) or IsDigit(At(S, S.Pos))) do
      Inc(S.Pos);
    Result.Kind := tkIdent;
    Result.Start := Start;
    Result.Len := S.Pos - Start;
    Exit;
  end;

  if IsDigit(C) or (C = '$') then
  begin
    V := 0;
    Overflowed := False;
    if C = '$' then
    begin
      Inc(S.Pos);
      if not IsHexDigit(At(S, S.Pos)) then
      begin
        MarkBad(S, Start);
        Result.Kind := tkBad;
        Result.Start := Start;
        Result.Len := S.Pos - Start;
        Exit;
      end;
      Base := 16;
      while (S.Pos < S.Len) and IsHexDigit(At(S, S.Pos)) do
      begin
        Digit := HexValue(At(S, S.Pos));
        if V > (High(Int64) - Digit) div Base then
          Overflowed := True
        else if not Overflowed then
          V := V * Base + Digit;
        Inc(S.Pos);
      end;
    end
    else
    begin
      Base := 10;
      while (S.Pos < S.Len) and IsDigit(At(S, S.Pos)) do
      begin
        Digit := Ord(At(S, S.Pos)) - Ord('0');
        if V > (High(Int64) - Digit) div Base then
          Overflowed := True
        else if not Overflowed then
          V := V * Base + Digit;
        Inc(S.Pos);
      end;
    end;
    Result.Start := Start;
    Result.Len := S.Pos - Start;
    Result.Value := V;
    if Overflowed then
    begin
      MarkBad(S, Start);
      Result.Kind := tkBad;
    end
    else
      Result.Kind := tkNumber;
    Exit;
  end;

  if C = '''' then
  begin
    Inc(S.Pos);
    Closed := False;
    while S.Pos < S.Len do
    begin
      if At(S, S.Pos) = '''' then
      begin
        Inc(S.Pos);
        if At(S, S.Pos) = '''' then
          Inc(S.Pos)
        else
        begin
          Closed := True;
          Break;
        end;
      end
      else
        Inc(S.Pos);
    end;
    Result.Start := Start;
    Result.Len := S.Pos - Start;
    if Closed then
      Result.Kind := tkString
    else
    begin
      MarkBad(S, Start);
      Result.Kind := tkBad;
    end;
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
    '.':
      if N = '.' then
      begin
        Inc(S.Pos);
        Result.Kind := tkRange;
      end
      else
        Result.Kind := tkDot;
    ',': Result.Kind := tkComma;
    ';': Result.Kind := tkSemi;
    '(': Result.Kind := tkLParen;
    ')': Result.Kind := tkRParen;
    '[': Result.Kind := tkLBrack;
    ']': Result.Kind := tkRBrack;
    '^': Result.Kind := tkCaret;
    '@': Result.Kind := tkAt;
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
    MarkBad(S, Start);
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
    tkRange: Result := '..';
    tkComma: Result := ',';
    tkColon: Result := ':';
    tkSemi: Result := ';';
    tkLParen: Result := '(';
    tkRParen: Result := ')';
    tkLBrack: Result := '[';
    tkRBrack: Result := ']';
    tkCaret: Result := '^';
    tkAt: Result := '@';
  else
    Result := 'bad';
  end;
end;

end.
 then
        MarkBad(S, CommentStart)
      else
      begin
        Inc(S.Pos);
        while (S.Pos < S.Len) and (At(S, S.Pos) <> '}') do
          Inc(S.Pos);
        if S.Pos < S.Len then
          Inc(S.Pos)
        else
          MarkBad(S, CommentStart);
      end;
    end
    else if (C = '(') and (At(S, S.Pos + 1) = '*') then
    begin
      CommentStart := S.Pos;
      Inc(S.Pos, 2);
      if At(S, S.Pos) = '
      while S.Pos < S.Len do
      begin
        C := At(S, S.Pos);
        N := At(S, S.Pos + 1);
        if (C = '*') and (N = ')') then
        begin
          Inc(S.Pos, 2);
          Closed := True;
          Break;
        end;
        Inc(S.Pos);
      end;
      if not Closed then
        MarkBad(S, CommentStart);
    end
    else
      Break;
  until (S.Pos >= S.Len) or S.Failed;
end;

function ScanNext(var S: TScanner): TToken;
var
  C, N: Char;
  Start: LongInt;
  V, Digit, Base: Int64;
  Overflowed, Closed: Boolean;
begin
  Result.Kind := tkEnd;
  Result.Start := S.Pos;
  Result.Len := 0;
  Result.Value := 0;

  if S.Failed then
  begin
    Result.Kind := tkBad;
    Result.Start := S.ErrorAt;
    Exit;
  end;

  SkipSpaceAndComments(S);
  Result.Start := S.Pos;
  if S.Failed then
  begin
    Result.Kind := tkBad;
    Result.Start := S.ErrorAt;
    Exit;
  end;
  if S.Pos >= S.Len then
    Exit;

  C := At(S, S.Pos);
  Start := S.Pos;

  if IsAlpha(C) then
  begin
    while (S.Pos < S.Len) and
      (IsAlpha(At(S, S.Pos)) or IsDigit(At(S, S.Pos))) do
      Inc(S.Pos);
    Result.Kind := tkIdent;
    Result.Start := Start;
    Result.Len := S.Pos - Start;
    Exit;
  end;

  if IsDigit(C) or (C = '$') then
  begin
    V := 0;
    Overflowed := False;
    if C = '$' then
    begin
      Inc(S.Pos);
      if not IsHexDigit(At(S, S.Pos)) then
      begin
        MarkBad(S, Start);
        Result.Kind := tkBad;
        Result.Start := Start;
        Result.Len := S.Pos - Start;
        Exit;
      end;
      Base := 16;
      while (S.Pos < S.Len) and IsHexDigit(At(S, S.Pos)) do
      begin
        Digit := HexValue(At(S, S.Pos));
        if V > (High(Int64) - Digit) div Base then
          Overflowed := True
        else if not Overflowed then
          V := V * Base + Digit;
        Inc(S.Pos);
      end;
    end
    else
    begin
      Base := 10;
      while (S.Pos < S.Len) and IsDigit(At(S, S.Pos)) do
      begin
        Digit := Ord(At(S, S.Pos)) - Ord('0');
        if V > (High(Int64) - Digit) div Base then
          Overflowed := True
        else if not Overflowed then
          V := V * Base + Digit;
        Inc(S.Pos);
      end;
    end;
    Result.Start := Start;
    Result.Len := S.Pos - Start;
    Result.Value := V;
    if Overflowed then
    begin
      MarkBad(S, Start);
      Result.Kind := tkBad;
    end
    else
      Result.Kind := tkNumber;
    Exit;
  end;

  if C = '''' then
  begin
    Inc(S.Pos);
    Closed := False;
    while S.Pos < S.Len do
    begin
      if At(S, S.Pos) = '''' then
      begin
        Inc(S.Pos);
        if At(S, S.Pos) = '''' then
          Inc(S.Pos)
        else
        begin
          Closed := True;
          Break;
        end;
      end
      else
        Inc(S.Pos);
    end;
    Result.Start := Start;
    Result.Len := S.Pos - Start;
    if Closed then
      Result.Kind := tkString
    else
    begin
      MarkBad(S, Start);
      Result.Kind := tkBad;
    end;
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
    '.':
      if N = '.' then
      begin
        Inc(S.Pos);
        Result.Kind := tkRange;
      end
      else
        Result.Kind := tkDot;
    ',': Result.Kind := tkComma;
    ';': Result.Kind := tkSemi;
    '(': Result.Kind := tkLParen;
    ')': Result.Kind := tkRParen;
    '[': Result.Kind := tkLBrack;
    ']': Result.Kind := tkRBrack;
    '^': Result.Kind := tkCaret;
    '@': Result.Kind := tkAt;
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
    MarkBad(S, Start);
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
    tkRange: Result := '..';
    tkComma: Result := ',';
    tkColon: Result := ':';
    tkSemi: Result := ';';
    tkLParen: Result := '(';
    tkRParen: Result := ')';
    tkLBrack: Result := '[';
    tkRBrack: Result := ']';
    tkCaret: Result := '^';
    tkAt: Result := '@';
  else
    Result := 'bad';
  end;
end;

end.
 then
        MarkBad(S, CommentStart);
      Closed := False;
      while S.Pos < S.Len do
      begin
        C := At(S, S.Pos);
        N := At(S, S.Pos + 1);
        if (C = '*') and (N = ')') then
        begin
          Inc(S.Pos, 2);
          Closed := True;
          Break;
        end;
        Inc(S.Pos);
      end;
      if not Closed then
        MarkBad(S, CommentStart);
    end
    else
      Break;
  until (S.Pos >= S.Len) or S.Failed;
end;

function ScanNext(var S: TScanner): TToken;
var
  C, N: Char;
  Start: LongInt;
  V, Digit, Base: Int64;
  Overflowed, Closed: Boolean;
begin
  Result.Kind := tkEnd;
  Result.Start := S.Pos;
  Result.Len := 0;
  Result.Value := 0;

  if S.Failed then
  begin
    Result.Kind := tkBad;
    Result.Start := S.ErrorAt;
    Exit;
  end;

  SkipSpaceAndComments(S);
  Result.Start := S.Pos;
  if S.Failed then
  begin
    Result.Kind := tkBad;
    Result.Start := S.ErrorAt;
    Exit;
  end;
  if S.Pos >= S.Len then
    Exit;

  C := At(S, S.Pos);
  Start := S.Pos;

  if IsAlpha(C) then
  begin
    while (S.Pos < S.Len) and
      (IsAlpha(At(S, S.Pos)) or IsDigit(At(S, S.Pos))) do
      Inc(S.Pos);
    Result.Kind := tkIdent;
    Result.Start := Start;
    Result.Len := S.Pos - Start;
    Exit;
  end;

  if IsDigit(C) or (C = '$') then
  begin
    V := 0;
    Overflowed := False;
    if C = '$' then
    begin
      Inc(S.Pos);
      if not IsHexDigit(At(S, S.Pos)) then
      begin
        MarkBad(S, Start);
        Result.Kind := tkBad;
        Result.Start := Start;
        Result.Len := S.Pos - Start;
        Exit;
      end;
      Base := 16;
      while (S.Pos < S.Len) and IsHexDigit(At(S, S.Pos)) do
      begin
        Digit := HexValue(At(S, S.Pos));
        if V > (High(Int64) - Digit) div Base then
          Overflowed := True
        else if not Overflowed then
          V := V * Base + Digit;
        Inc(S.Pos);
      end;
    end
    else
    begin
      Base := 10;
      while (S.Pos < S.Len) and IsDigit(At(S, S.Pos)) do
      begin
        Digit := Ord(At(S, S.Pos)) - Ord('0');
        if V > (High(Int64) - Digit) div Base then
          Overflowed := True
        else if not Overflowed then
          V := V * Base + Digit;
        Inc(S.Pos);
      end;
    end;
    Result.Start := Start;
    Result.Len := S.Pos - Start;
    Result.Value := V;
    if Overflowed then
    begin
      MarkBad(S, Start);
      Result.Kind := tkBad;
    end
    else
      Result.Kind := tkNumber;
    Exit;
  end;

  if C = '''' then
  begin
    Inc(S.Pos);
    Closed := False;
    while S.Pos < S.Len do
    begin
      if At(S, S.Pos) = '''' then
      begin
        Inc(S.Pos);
        if At(S, S.Pos) = '''' then
          Inc(S.Pos)
        else
        begin
          Closed := True;
          Break;
        end;
      end
      else
        Inc(S.Pos);
    end;
    Result.Start := Start;
    Result.Len := S.Pos - Start;
    if Closed then
      Result.Kind := tkString
    else
    begin
      MarkBad(S, Start);
      Result.Kind := tkBad;
    end;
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
    '.':
      if N = '.' then
      begin
        Inc(S.Pos);
        Result.Kind := tkRange;
      end
      else
        Result.Kind := tkDot;
    ',': Result.Kind := tkComma;
    ';': Result.Kind := tkSemi;
    '(': Result.Kind := tkLParen;
    ')': Result.Kind := tkRParen;
    '[': Result.Kind := tkLBrack;
    ']': Result.Kind := tkRBrack;
    '^': Result.Kind := tkCaret;
    '@': Result.Kind := tkAt;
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
    MarkBad(S, Start);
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
    tkRange: Result := '..';
    tkComma: Result := ',';
    tkColon: Result := ':';
    tkSemi: Result := ';';
    tkLParen: Result := '(';
    tkRParen: Result := ')';
    tkLBrack: Result := '[';
    tkRBrack: Result := ']';
    tkCaret: Result := '^';
    tkAt: Result := '@';
  else
    Result := 'bad';
  end;
end;

end.
