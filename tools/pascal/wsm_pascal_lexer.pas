unit wsm_pascal_lexer;

{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }

{$mode objfpc}{$H+}

interface

type
  TPascalTokenKind = (
    ptEof,
    ptIdentifier,
    ptKeyword,
    ptInteger,
    ptString,
    ptSymbol,
    ptInvalid
  );

  TPascalToken = record
    Kind: TPascalTokenKind;
    Lexeme: AnsiString;
    ByteOffset: SizeInt;
    Line: SizeInt;
    Column: SizeInt;
  end;

  TPascalLexer = record
    Source: AnsiString;
    Offset: SizeInt;
    Line: SizeInt;
    Column: SizeInt;
    Failed: Boolean;
    Error: AnsiString;
    ErrorLine: SizeInt;
    ErrorColumn: SizeInt;
  end;

procedure InitPascalLexer(var Lexer: TPascalLexer;
  const Source: AnsiString);
function NextPascalToken(var Lexer: TPascalLexer;
  out Token: TPascalToken): Boolean;
function PascalTokenKindName(Kind: TPascalTokenKind): AnsiString;

implementation

function AtEnd(const Lexer: TPascalLexer): Boolean;
begin
  Result := Lexer.Offset > Length(Lexer.Source);
end;

function Peek(const Lexer: TPascalLexer;
  Delta: SizeInt = 0): AnsiChar;
var
  Position: SizeInt;
begin
  Position := Lexer.Offset + Delta;
  if (Position < 1) or (Position > Length(Lexer.Source)) then
    Result := #0
  else
    Result := Lexer.Source[Position];
end;

procedure Advance(var Lexer: TPascalLexer);
var
  Current: AnsiChar;
begin
  if AtEnd(Lexer) then
    Exit;

  Current := Peek(Lexer);
  if Current = #13 then
  begin
    Inc(Lexer.Offset);
    if Peek(Lexer) = #10 then
      Inc(Lexer.Offset);
    Inc(Lexer.Line);
    Lexer.Column := 1;
  end
  else if Current = #10 then
  begin
    Inc(Lexer.Offset);
    Inc(Lexer.Line);
    Lexer.Column := 1;
  end
  else
  begin
    Inc(Lexer.Offset);
    Inc(Lexer.Column);
  end;
end;

procedure SetError(var Lexer: TPascalLexer; const Message: AnsiString;
  ErrorLine, ErrorColumn: SizeInt);
begin
  if Lexer.Failed then
    Exit;
  Lexer.Failed := True;
  Lexer.Error := Message;
  Lexer.ErrorLine := ErrorLine;
  Lexer.ErrorColumn := ErrorColumn;
end;

function IsAsciiLetter(C: AnsiChar): Boolean;
begin
  Result := ((C >= 'A') and (C <= 'Z')) or
    ((C >= 'a') and (C <= 'z'));
end;

function IsDigit(C: AnsiChar): Boolean;
begin
  Result := (C >= '0') and (C <= '9');
end;

function IsHexDigit(C: AnsiChar): Boolean;
begin
  Result := IsDigit(C) or
    ((C >= 'A') and (C <= 'F')) or
    ((C >= 'a') and (C <= 'f'));
end;

function IsIdentifierStart(C: AnsiChar): Boolean;
begin
  Result := IsAsciiLetter(C) or (C = '_');
end;

function IsIdentifierPart(C: AnsiChar): Boolean;
begin
  Result := IsIdentifierStart(C) or IsDigit(C);
end;

function UpperAscii(const Value: AnsiString): AnsiString;
var
  I: SizeInt;
  C: AnsiChar;
begin
  Result := Value;
  for I := 1 to Length(Result) do
  begin
    C := Result[I];
    if (C >= 'a') and (C <= 'z') then
      Result[I] := AnsiChar(Ord(C) - Ord('a') + Ord('A'));
  end;
end;

function IsKeyword(const Value: AnsiString): Boolean;
var
  WordUpper: AnsiString;
begin
  WordUpper := UpperAscii(Value);
  Result :=
    (WordUpper = 'ABSOLUTE') or
    (WordUpper = 'ABSTRACT') or
    (WordUpper = 'ALIAS') or
    (WordUpper = 'AND') or
    (WordUpper = 'ARRAY') or
    (WordUpper = 'ASM') or
    (WordUpper = 'ASSEMBLER') or
    (WordUpper = 'AS') or
    (WordUpper = 'BEGIN') or
    (WordUpper = 'BITPACKED') or
    (WordUpper = 'BREAK') or
    (WordUpper = 'CASE') or
    (WordUpper = 'CLASS') or
    (WordUpper = 'CONST') or
    (WordUpper = 'CONSTRUCTOR') or
    (WordUpper = 'CONTINUE') or
    (WordUpper = 'DEPRECATED') or
    (WordUpper = 'DESTRUCTOR') or
    (WordUpper = 'DISPOSE') or
    (WordUpper = 'DIV') or
    (WordUpper = 'DO') or
    (WordUpper = 'DOWNTO') or
    (WordUpper = 'ELSE') or
    (WordUpper = 'END') or
    (WordUpper = 'EXCEPT') or
    (WordUpper = 'EXPORTS') or
    (WordUpper = 'EXTERNAL') or
    (WordUpper = 'FILE') or
    (WordUpper = 'FINALIZATION') or
    (WordUpper = 'FINALLY') or
    (WordUpper = 'FOR') or
    (WordUpper = 'FORWARD') or
    (WordUpper = 'FUNCTION') or
    (WordUpper = 'GENERIC') or
    (WordUpper = 'GOTO') or
    (WordUpper = 'HELPER') or
    (WordUpper = 'IF') or
    (WordUpper = 'IMPLEMENTATION') or
    (WordUpper = 'IN') or
    (WordUpper = 'INHERITED') or
    (WordUpper = 'INITIALIZATION') or
    (WordUpper = 'INLINE') or
    (WordUpper = 'INTERFACE') or
    (WordUpper = 'INTERRUPT') or
    (WordUpper = 'IS') or
    (WordUpper = 'LABEL') or
    (WordUpper = 'LIBRARY') or
    (WordUpper = 'MOD') or
    (WordUpper = 'NIL') or
    (WordUpper = 'NODEFAULT') or
    (WordUpper = 'NOT') or
    (WordUpper = 'OBJECT') or
    (WordUpper = 'OF') or
    (WordUpper = 'ON') or
    (WordUpper = 'OPERATOR') or
    (WordUpper = 'OR') or
    (WordUpper = 'OTHERWISE') or
    (WordUpper = 'OUT') or
    (WordUpper = 'OVERLOAD') or
    (WordUpper = 'OVERRIDE') or
    (WordUpper = 'PACKED') or
    (WordUpper = 'PRIVATE') or
    (WordUpper = 'PROCEDURE') or
    (WordUpper = 'PROGRAM') or
    (WordUpper = 'PROPERTY') or
    (WordUpper = 'PROTECTED') or
    (WordUpper = 'PUBLIC') or
    (WordUpper = 'PUBLISHED') or
    (WordUpper = 'RAISE') or
    (WordUpper = 'READ') or
    (WordUpper = 'RECORD') or
    (WordUpper = 'REINTRODUCE') or
    (WordUpper = 'REPEAT') or
    (WordUpper = 'RESOURCESTRING') or
    (WordUpper = 'RESULT') or
    (WordUpper = 'SET') or
    (WordUpper = 'SHL') or
    (WordUpper = 'SHR') or
    (WordUpper = 'SPECIALIZE') or
    (WordUpper = 'STATIC') or
    (WordUpper = 'STORED') or
    (WordUpper = 'STRING') or
    (WordUpper = 'THEN') or
    (WordUpper = 'THREADVAR') or
    (WordUpper = 'TO') or
    (WordUpper = 'TRY') or
    (WordUpper = 'TYPE') or
    (WordUpper = 'UNIT') or
    (WordUpper = 'UNTIL') or
    (WordUpper = 'USES') or
    (WordUpper = 'VAR') or
    (WordUpper = 'VIRTUAL') or
    (WordUpper = 'WHILE') or
    (WordUpper = 'WITH') or
    (WordUpper = 'WRITE') or
    (WordUpper = 'XOR') or
    (WordUpper = 'TRUE') or
    (WordUpper = 'FALSE');
end;

function SkipTrivia(var Lexer: TPascalLexer): Boolean;
var
  CommentLine, CommentColumn: SizeInt;
  Closed: Boolean;
begin
  Result := False;
  while not AtEnd(Lexer) do
  begin
    if (Peek(Lexer) = ' ') or (Peek(Lexer) = #9) or
       (Peek(Lexer) = #10) or (Peek(Lexer) = #13) then
    begin
      Advance(Lexer);
      Continue;
    end;

    if (Peek(Lexer) = '/') and (Peek(Lexer, 1) = '/') then
    begin
      Advance(Lexer);
      Advance(Lexer);
      while not AtEnd(Lexer) and
        (Peek(Lexer) <> #10) and (Peek(Lexer) <> #13) do
        Advance(Lexer);
      Continue;
    end;

    if Peek(Lexer) = '{' then
    begin
      CommentLine := Lexer.Line;
      CommentColumn := Lexer.Column;
      Advance(Lexer);
      if Peek(Lexer) = '$' then
      begin
        SetError(Lexer, 'compiler directives are outside strict subset v0',
          CommentLine, CommentColumn);
        Exit;
      end;

      Closed := False;
      while not AtEnd(Lexer) do
      begin
        if (Peek(Lexer) = '{') or
           ((Peek(Lexer) = '(') and (Peek(Lexer, 1) = '*')) then
        begin
          SetError(Lexer, 'nested block comments are not supported',
            Lexer.Line, Lexer.Column);
          Exit;
        end;
        if Peek(Lexer) = '}' then
        begin
          Advance(Lexer);
          Closed := True;
          Break;
        end;
        Advance(Lexer);
      end;
      if not Closed then
      begin
        SetError(Lexer, 'unterminated brace comment',
          CommentLine, CommentColumn);
        Exit;
      end;
      Continue;
    end;

    if (Peek(Lexer) = '(') and (Peek(Lexer, 1) = '*') then
    begin
      CommentLine := Lexer.Line;
      CommentColumn := Lexer.Column;
      Advance(Lexer);
      Advance(Lexer);
      if Peek(Lexer) = '$' then
      begin
        SetError(Lexer, 'compiler directives are outside strict subset v0',
          CommentLine, CommentColumn);
        Exit;
      end;

      Closed := False;
      while not AtEnd(Lexer) do
      begin
        if (Peek(Lexer) = '{') or
           ((Peek(Lexer) = '(') and (Peek(Lexer, 1) = '*')) then
        begin
          SetError(Lexer, 'nested block comments are not supported',
            Lexer.Line, Lexer.Column);
          Exit;
        end;
        if (Peek(Lexer) = '*') and (Peek(Lexer, 1) = ')') then
        begin
          Advance(Lexer);
          Advance(Lexer);
          Closed := True;
          Break;
        end;
        Advance(Lexer);
      end;
      if not Closed then
      begin
        SetError(Lexer, 'unterminated parenthesis comment',
          CommentLine, CommentColumn);
        Exit;
      end;
      Continue;
    end;

    Break;
  end;

  Result := not Lexer.Failed;
end;

procedure InitPascalLexer(var Lexer: TPascalLexer;
  const Source: AnsiString);
begin
  Lexer.Source := Source;
  Lexer.Offset := 1;
  Lexer.Line := 1;
  Lexer.Column := 1;
  Lexer.Failed := False;
  Lexer.Error := '';
  Lexer.ErrorLine := 0;
  Lexer.ErrorColumn := 0;
end;

function NextPascalToken(var Lexer: TPascalLexer;
  out Token: TPascalToken): Boolean;
var
  StartOffset, StartLine, StartColumn: SizeInt;
  Current: AnsiChar;
  Closed: Boolean;
begin
  Token.Kind := ptInvalid;
  Token.Lexeme := '';
  Token.ByteOffset := Lexer.Offset;
  Token.Line := Lexer.Line;
  Token.Column := Lexer.Column;

  if Lexer.Failed then
    Exit(False);
  if not SkipTrivia(Lexer) then
    Exit(False);

  StartOffset := Lexer.Offset;
  StartLine := Lexer.Line;
  StartColumn := Lexer.Column;
  Token.ByteOffset := StartOffset;
  Token.Line := StartLine;
  Token.Column := StartColumn;

  if AtEnd(Lexer) then
  begin
    Token.Kind := ptEof;
    Exit(True);
  end;

  Current := Peek(Lexer);

  if IsIdentifierStart(Current) then
  begin
    Advance(Lexer);
    while not AtEnd(Lexer) and IsIdentifierPart(Peek(Lexer)) do
      Advance(Lexer);
    Token.Lexeme := Copy(Lexer.Source, StartOffset,
      Lexer.Offset - StartOffset);
    if IsKeyword(Token.Lexeme) then
      Token.Kind := ptKeyword
    else
      Token.Kind := ptIdentifier;
    Exit(True);
  end;

  if IsDigit(Current) then
  begin
    Advance(Lexer);
    while not AtEnd(Lexer) and IsDigit(Peek(Lexer)) do
      Advance(Lexer);

    if (Peek(Lexer) = '.') and (Peek(Lexer, 1) <> '.') and
       IsDigit(Peek(Lexer, 1)) then
    begin
      SetError(Lexer, 'real literals are outside strict subset v0',
        StartLine, StartColumn);
      Exit(False);
    end;

    if (Peek(Lexer) = 'e') or (Peek(Lexer) = 'E') then
    begin
      if IsDigit(Peek(Lexer, 1)) or
         (((Peek(Lexer, 1) = '+') or (Peek(Lexer, 1) = '-')) and
          IsDigit(Peek(Lexer, 2))) then
      begin
        SetError(Lexer, 'real literals are outside strict subset v0',
          StartLine, StartColumn);
        Exit(False);
      end;
    end;

    Token.Kind := ptInteger;
    Token.Lexeme := Copy(Lexer.Source, StartOffset,
      Lexer.Offset - StartOffset);
    Exit(True);
  end;

  if Current = '$' then
  begin
    Advance(Lexer);
    if not IsHexDigit(Peek(Lexer)) then
    begin
      SetError(Lexer, 'hex integer requires at least one digit',
        StartLine, StartColumn);
      Exit(False);
    end;
    while not AtEnd(Lexer) and IsHexDigit(Peek(Lexer)) do
      Advance(Lexer);
    if IsIdentifierPart(Peek(Lexer)) then
    begin
      SetError(Lexer, 'invalid character in hexadecimal integer',
        StartLine, StartColumn);
      Exit(False);
    end;
    Token.Kind := ptInteger;
    Token.Lexeme := Copy(Lexer.Source, StartOffset,
      Lexer.Offset - StartOffset);
    Exit(True);
  end;

  if Current = #39 then
  begin
    Advance(Lexer);
    Closed := False;
    while not AtEnd(Lexer) do
    begin
      Current := Peek(Lexer);
      if (Current = #10) or (Current = #13) then
      begin
        SetError(Lexer, 'newline in string literal',
          Lexer.Line, Lexer.Column);
        Exit(False);
      end;
      if Current = #0 then
      begin
        SetError(Lexer, 'NUL byte in string literal',
          Lexer.Line, Lexer.Column);
        Exit(False);
      end;
      if Current = #39 then
      begin
        Advance(Lexer);
        if Peek(Lexer) = #39 then
          Advance(Lexer)
        else
        begin
          Closed := True;
          Break;
        end;
      end
      else
        Advance(Lexer);
    end;
    if not Closed then
    begin
      SetError(Lexer, 'unterminated string literal',
        StartLine, StartColumn);
      Exit(False);
    end;
    Token.Kind := ptString;
    Token.Lexeme := Copy(Lexer.Source, StartOffset,
      Lexer.Offset - StartOffset);
    Exit(True);
  end;

  if (Current = ':') and (Peek(Lexer, 1) = '=') then
  begin
    Advance(Lexer);
    Advance(Lexer);
  end
  else if (Current = '.') and (Peek(Lexer, 1) = '.') then
  begin
    Advance(Lexer);
    Advance(Lexer);
  end
  else if ((Current = '<') and
      ((Peek(Lexer, 1) = '=') or (Peek(Lexer, 1) = '>'))) or
      ((Current = '>') and (Peek(Lexer, 1) = '=')) then
  begin
    Advance(Lexer);
    Advance(Lexer);
  end
  else if Current in [';', ':', ',', '.', '(', ')', '[', ']',
    '+', '-', '*', '/', '=', '<', '>', '^', '@'] then
    Advance(Lexer)
  else
  begin
    if Ord(Current) >= 128 then
      SetError(Lexer, 'non-ASCII byte outside a string literal',
        StartLine, StartColumn)
    else
      SetError(Lexer, 'character is not in strict subset v0',
        StartLine, StartColumn);
    Exit(False);
  end;

  Token.Kind := ptSymbol;
  Token.Lexeme := Copy(Lexer.Source, StartOffset,
    Lexer.Offset - StartOffset);
  Result := True;
end;

function PascalTokenKindName(Kind: TPascalTokenKind): AnsiString;
begin
  case Kind of
    ptEof: Result := 'eof';
    ptIdentifier: Result := 'identifier';
    ptKeyword: Result := 'keyword';
    ptInteger: Result := 'integer';
    ptString: Result := 'string';
    ptSymbol: Result := 'symbol';
    ptInvalid: Result := 'invalid';
  else
    Result := 'unknown';
  end;
end;

end.
