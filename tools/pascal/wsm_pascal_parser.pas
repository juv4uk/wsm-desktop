unit wsm_pascal_parser;

{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }

{$mode objfpc}{$H+}

interface

uses
  wsm_pascal_lexer;

type
  TPascalParser = record
    Lexer: TPascalLexer;
    Current: TPascalToken;
    Failed: Boolean;
    Error: AnsiString;
    ErrorLine: SizeInt;
    ErrorColumn: SizeInt;
  end;

function ParsePascalExpression(const Source: AnsiString;
  out ErrorText: AnsiString; out ErrorLine, ErrorColumn: SizeInt): Boolean;
function ParsePascalBlock(const Source: AnsiString;
  out ErrorText: AnsiString; out ErrorLine, ErrorColumn: SizeInt): Boolean;

implementation

function SameWord(const Left, Right: AnsiString): Boolean;
var
  I: SizeInt;
  A, B: AnsiChar;
begin
  if Length(Left) <> Length(Right) then
    Exit(False);

  for I := 1 to Length(Left) do
  begin
    A := Left[I];
    B := Right[I];
    if (A >= 'a') and (A <= 'z') then
      A := AnsiChar(Ord(A) - Ord('a') + Ord('A'));
    if (B >= 'a') and (B <= 'z') then
      B := AnsiChar(Ord(B) - Ord('a') + Ord('A'));
    if A <> B then
      Exit(False);
  end;
  Result := True;
end;

procedure SetParserError(var Parser: TPascalParser;
  const Message: AnsiString; Line, Column: SizeInt);
begin
  if Parser.Failed then
    Exit;
  Parser.Failed := True;
  Parser.Error := Message;
  Parser.ErrorLine := Line;
  Parser.ErrorColumn := Column;
end;

function Advance(var Parser: TPascalParser): Boolean;
begin
  if Parser.Failed then
    Exit(False);

  if not NextPascalToken(Parser.Lexer, Parser.Current) then
  begin
    SetParserError(Parser, Parser.Lexer.Error,
      Parser.Lexer.ErrorLine, Parser.Lexer.ErrorColumn);
    Exit(False);
  end;
  Result := True;
end;

function IsWord(const Parser: TPascalParser;
  const Value: AnsiString): Boolean;
begin
  Result := (Parser.Current.Kind = ptKeyword) and
    SameWord(Parser.Current.Lexeme, Value);
end;

function IsSymbol(const Parser: TPascalParser;
  const Value: AnsiString): Boolean;
begin
  Result := (Parser.Current.Kind = ptSymbol) and
    (Parser.Current.Lexeme = Value);
end;

function AcceptWord(var Parser: TPascalParser;
  const Value: AnsiString): Boolean;
begin
  Result := IsWord(Parser, Value);
  if Result then
    Advance(Parser);
end;

function AcceptSymbol(var Parser: TPascalParser;
  const Value: AnsiString): Boolean;
begin
  Result := IsSymbol(Parser, Value);
  if Result then
    Advance(Parser);
end;

function ExpectWord(var Parser: TPascalParser;
  const Value: AnsiString): Boolean;
begin
  if AcceptWord(Parser, Value) then
    Exit(True);
  SetParserError(Parser, 'expected keyword ' + Value,
    Parser.Current.Line, Parser.Current.Column);
  Result := False;
end;

function ExpectSymbol(var Parser: TPascalParser;
  const Value: AnsiString): Boolean;
begin
  if AcceptSymbol(Parser, Value) then
    Exit(True);
  SetParserError(Parser, 'expected symbol ' + Value,
    Parser.Current.Line, Parser.Current.Column);
  Result := False;
end;

function ParseExpression(var Parser: TPascalParser): Boolean; forward;
function ParseStatement(var Parser: TPascalParser): Boolean; forward;

function IsRelation(const Parser: TPascalParser): Boolean;
begin
  Result := IsSymbol(Parser, '=') or IsSymbol(Parser, '<>') or
    IsSymbol(Parser, '<') or IsSymbol(Parser, '<=') or
    IsSymbol(Parser, '>') or IsSymbol(Parser, '>=');
end;

function IsAddOperator(const Parser: TPascalParser): Boolean;
begin
  Result := IsSymbol(Parser, '+') or IsSymbol(Parser, '-') or
    IsWord(Parser, 'OR') or IsWord(Parser, 'XOR');
end;

function IsMultiplyOperator(const Parser: TPascalParser): Boolean;
begin
  Result := IsSymbol(Parser, '*') or IsSymbol(Parser, '/') or
    IsWord(Parser, 'DIV') or IsWord(Parser, 'MOD') or
    IsWord(Parser, 'AND') or IsWord(Parser, 'SHL') or
    IsWord(Parser, 'SHR');
end;

function ParseExpressionList(var Parser: TPascalParser;
  const Terminator: AnsiString): Boolean;
begin
  if IsSymbol(Parser, Terminator) then
    Exit(True);

  if not ParseExpression(Parser) then
    Exit(False);
  while AcceptSymbol(Parser, ',') do
    if not ParseExpression(Parser) then
      Exit(False);

  Result := True;
end;

function ParsePostfix(var Parser: TPascalParser): Boolean;
begin
  while not Parser.Failed do
  begin
    if AcceptSymbol(Parser, '.') then
    begin
      if Parser.Current.Kind <> ptIdentifier then
      begin
        SetParserError(Parser, 'expected field identifier',
          Parser.Current.Line, Parser.Current.Column);
        Exit(False);
      end;
      if not Advance(Parser) then
        Exit(False);
      Continue;
    end;

    if AcceptSymbol(Parser, '^') then
      Continue;

    if AcceptSymbol(Parser, '[') then
    begin
      if IsSymbol(Parser, ']') then
      begin
        SetParserError(Parser, 'array index expression is required',
          Parser.Current.Line, Parser.Current.Column);
        Exit(False);
      end;
      if not ParseExpressionList(Parser, ']') then
        Exit(False);
      if not ExpectSymbol(Parser, ']') then
        Exit(False);
      Continue;
    end;

    if AcceptSymbol(Parser, '(') then
    begin
      if not ParseExpressionList(Parser, ')') then
        Exit(False);
      if not ExpectSymbol(Parser, ')') then
        Exit(False);
      Continue;
    end;

    Break;
  end;
  Result := not Parser.Failed;
end;

function ParseFactor(var Parser: TPascalParser): Boolean;
begin
  if IsSymbol(Parser, '+') or IsSymbol(Parser, '-') or
     IsSymbol(Parser, '@') or IsWord(Parser, 'NOT') then
  begin
    if not Advance(Parser) then
      Exit(False);
    Exit(ParseFactor(Parser));
  end;

  case Parser.Current.Kind of
    ptInteger, ptString:
      begin
        if not Advance(Parser) then
          Exit(False);
        { Literals are values, not postfix-capable designators. }
        Result := True;
      end;

    ptIdentifier:
      begin
        if not Advance(Parser) then
          Exit(False);
        Result := ParsePostfix(Parser);
      end;

    ptKeyword:
      if IsWord(Parser, 'TRUE') or IsWord(Parser, 'FALSE') or
         IsWord(Parser, 'NIL') then
      begin
        if not Advance(Parser) then
          Exit(False);
        { Boolean and nil literals cannot be called, indexed or selected. }
        Result := True;
      end
      else
      begin
        SetParserError(Parser, 'expected expression factor',
          Parser.Current.Line, Parser.Current.Column);
        Result := False;
      end;

    ptSymbol:
      if AcceptSymbol(Parser, '(') then
      begin
        if not ParseExpression(Parser) then
          Exit(False);
        if not ExpectSymbol(Parser, ')') then
          Exit(False);
        { Parenthesized expressions are not designators in subset v0. }
        Result := True;
      end
      else
      begin
        SetParserError(Parser, 'expected expression factor',
          Parser.Current.Line, Parser.Current.Column);
        Result := False;
      end;
  else
    SetParserError(Parser, 'expected expression factor',
      Parser.Current.Line, Parser.Current.Column);
    Result := False;
  end;
end;

function ParseTerm(var Parser: TPascalParser): Boolean;
begin
  if not ParseFactor(Parser) then
    Exit(False);
  while IsMultiplyOperator(Parser) do
  begin
    if not Advance(Parser) then
      Exit(False);
    if not ParseFactor(Parser) then
      Exit(False);
  end;
  Result := True;
end;

function ParseSimpleExpression(var Parser: TPascalParser): Boolean;
begin
  if IsSymbol(Parser, '+') or IsSymbol(Parser, '-') then
    if not Advance(Parser) then
      Exit(False);

  if not ParseTerm(Parser) then
    Exit(False);
  while IsAddOperator(Parser) do
  begin
    if not Advance(Parser) then
      Exit(False);
    if not ParseTerm(Parser) then
      Exit(False);
  end;
  Result := True;
end;

function ParseExpression(var Parser: TPascalParser): Boolean;
begin
  if not ParseSimpleExpression(Parser) then
    Exit(False);

  if IsRelation(Parser) then
  begin
    if not Advance(Parser) then
      Exit(False);
    if not ParseSimpleExpression(Parser) then
      Exit(False);
    if IsRelation(Parser) then
    begin
      SetParserError(Parser, 'chained relation operators are not supported',
        Parser.Current.Line, Parser.Current.Column);
      Exit(False);
    end;
  end;

  Result := True;
end;

function ParseDesignator(var Parser: TPascalParser;
  out HasSelector: Boolean): Boolean;
begin
  HasSelector := False;
  if Parser.Current.Kind <> ptIdentifier then
  begin
    SetParserError(Parser, 'expected identifier',
      Parser.Current.Line, Parser.Current.Column);
    Exit(False);
  end;

  if not Advance(Parser) then
    Exit(False);

  while not Parser.Failed do
  begin
    if AcceptSymbol(Parser, '.') then
    begin
      HasSelector := True;
      if Parser.Current.Kind <> ptIdentifier then
      begin
        SetParserError(Parser, 'expected field identifier',
          Parser.Current.Line, Parser.Current.Column);
        Exit(False);
      end;
      if not Advance(Parser) then
        Exit(False);
      Continue;
    end;

    if AcceptSymbol(Parser, '^') then
    begin
      HasSelector := True;
      Continue;
    end;

    if AcceptSymbol(Parser, '[') then
    begin
      HasSelector := True;
      if IsSymbol(Parser, ']') then
      begin
        SetParserError(Parser, 'array index expression is required',
          Parser.Current.Line, Parser.Current.Column);
        Exit(False);
      end;
      if not ParseExpressionList(Parser, ']') then
        Exit(False);
      if not ExpectSymbol(Parser, ']') then
        Exit(False);
      Continue;
    end;

    Break;
  end;

  Result := not Parser.Failed;
end;

function ParseIdentifierStatement(var Parser: TPascalParser): Boolean;
var
  HasSelector: Boolean;
begin
  if not ParseDesignator(Parser, HasSelector) then
    Exit(False);

  if AcceptSymbol(Parser, ':=') then
    Exit(ParseExpression(Parser));

  if AcceptSymbol(Parser, '(') then
  begin
    if not ParseExpressionList(Parser, ')') then
      Exit(False);
    if not ExpectSymbol(Parser, ')') then
      Exit(False);
    if IsSymbol(Parser, ':=') then
    begin
      SetParserError(Parser, 'a function call is not an assignment target',
        Parser.Current.Line, Parser.Current.Column);
      Exit(False);
    end;
    Exit(True);
  end;

  if HasSelector then
  begin
    SetParserError(Parser, 'selected designator must be assigned or called',
      Parser.Current.Line, Parser.Current.Column);
    Exit(False);
  end;

  { A bare identifier is a valid parameterless procedure statement. }
  Result := True;
end;

function ParseStatementSequence(var Parser: TPascalParser;
  const Terminator: AnsiString): Boolean;
begin
  while AcceptSymbol(Parser, ';') do
    ;

  while not Parser.Failed and not IsWord(Parser, Terminator) do
  begin
    if Parser.Current.Kind = ptEof then
    begin
      SetParserError(Parser, 'expected keyword ' + Terminator,
        Parser.Current.Line, Parser.Current.Column);
      Exit(False);
    end;

    if not ParseStatement(Parser) then
      Exit(False);

    if AcceptSymbol(Parser, ';') then
    begin
      while AcceptSymbol(Parser, ';') do
        ;
      Continue;
    end;

    if not IsWord(Parser, Terminator) then
    begin
      SetParserError(Parser, 'expected semicolon or keyword ' + Terminator,
        Parser.Current.Line, Parser.Current.Column);
      Exit(False);
    end;
  end;

  Result := not Parser.Failed;
end;

function ParseCompoundStatement(var Parser: TPascalParser): Boolean;
begin
  if not ExpectWord(Parser, 'BEGIN') then
    Exit(False);
  if not ParseStatementSequence(Parser, 'END') then
    Exit(False);
  Result := ExpectWord(Parser, 'END');
end;

function ParseIfStatement(var Parser: TPascalParser): Boolean;
begin
  if not ExpectWord(Parser, 'IF') then
    Exit(False);
  if not ParseExpression(Parser) then
    Exit(False);
  if not ExpectWord(Parser, 'THEN') then
    Exit(False);
  if not ParseStatement(Parser) then
    Exit(False);
  if AcceptWord(Parser, 'ELSE') then
    if not ParseStatement(Parser) then
      Exit(False);
  Result := True;
end;

function ParseWhileStatement(var Parser: TPascalParser): Boolean;
begin
  if not ExpectWord(Parser, 'WHILE') then
    Exit(False);
  if not ParseExpression(Parser) then
    Exit(False);
  if not ExpectWord(Parser, 'DO') then
    Exit(False);
  Result := ParseStatement(Parser);
end;

function ParseRepeatStatement(var Parser: TPascalParser): Boolean;
begin
  if not ExpectWord(Parser, 'REPEAT') then
    Exit(False);
  if not ParseStatementSequence(Parser, 'UNTIL') then
    Exit(False);
  if not ExpectWord(Parser, 'UNTIL') then
    Exit(False);
  Result := ParseExpression(Parser);
end;

function ParseForStatement(var Parser: TPascalParser): Boolean;
begin
  if not ExpectWord(Parser, 'FOR') then
    Exit(False);

  if Parser.Current.Kind <> ptIdentifier then
  begin
    SetParserError(Parser, 'expected loop variable identifier',
      Parser.Current.Line, Parser.Current.Column);
    Exit(False);
  end;
  if not Advance(Parser) then
    Exit(False);
  if not ExpectSymbol(Parser, ':=') then
    Exit(False);
  if not ParseExpression(Parser) then
    Exit(False);

  if AcceptWord(Parser, 'TO') then
  begin
    { TO consumed. }
  end
  else if not AcceptWord(Parser, 'DOWNTO') then
  begin
    SetParserError(Parser, 'expected TO or DOWNTO',
      Parser.Current.Line, Parser.Current.Column);
    Exit(False);
  end;

  if not ParseExpression(Parser) then
    Exit(False);
  if not ExpectWord(Parser, 'DO') then
    Exit(False);
  Result := ParseStatement(Parser);
end;

function ParseCaseLabel(var Parser: TPascalParser): Boolean;
begin
  if IsSymbol(Parser, '+') or IsSymbol(Parser, '-') then
  begin
    if not Advance(Parser) then
      Exit(False);
    if Parser.Current.Kind <> ptInteger then
    begin
      SetParserError(Parser, 'signed case label must be an integer literal',
        Parser.Current.Line, Parser.Current.Column);
      Exit(False);
    end;
    Exit(Advance(Parser));
  end;

  case Parser.Current.Kind of
    ptInteger, ptString, ptIdentifier:
      Exit(Advance(Parser));
    ptKeyword:
      if IsWord(Parser, 'TRUE') or IsWord(Parser, 'FALSE') then
        Exit(Advance(Parser));
  end;

  SetParserError(Parser, 'expected constant case label',
    Parser.Current.Line, Parser.Current.Column);
  Result := False;
end;

function ParseCaseStatement(var Parser: TPascalParser): Boolean;
var
  SawArm: Boolean;
begin
  if not ExpectWord(Parser, 'CASE') then
    Exit(False);
  if not ParseExpression(Parser) then
    Exit(False);
  if not ExpectWord(Parser, 'OF') then
    Exit(False);

  SawArm := False;
  while not Parser.Failed and not IsWord(Parser, 'END') and
    not IsWord(Parser, 'ELSE') and not IsWord(Parser, 'OTHERWISE') do
  begin
    if not ParseCaseLabel(Parser) then
      Exit(False);
    while AcceptSymbol(Parser, ',') do
      if not ParseCaseLabel(Parser) then
        Exit(False);

    if not ExpectSymbol(Parser, ':') then
      Exit(False);
    if not ParseStatement(Parser) then
      Exit(False);
    SawArm := True;

    if AcceptSymbol(Parser, ';') then
    begin
      while AcceptSymbol(Parser, ';') do
        ;
      Continue;
    end;

    if not IsWord(Parser, 'END') then
    begin
      SetParserError(Parser, 'expected semicolon or keyword END after case arm',
        Parser.Current.Line, Parser.Current.Column);
      Exit(False);
    end;
  end;

  if not SawArm then
  begin
    SetParserError(Parser, 'case statement requires at least one arm',
      Parser.Current.Line, Parser.Current.Column);
    Exit(False);
  end;

  if AcceptWord(Parser, 'ELSE') then
  begin
    if not ParseStatementSequence(Parser, 'END') then
      Exit(False);
  end
  else if AcceptWord(Parser, 'OTHERWISE') then
  begin
    if not ParseStatementSequence(Parser, 'END') then
      Exit(False);
  end;

  Result := ExpectWord(Parser, 'END');
end;

function ParseStatement(var Parser: TPascalParser): Boolean;
begin
  if IsWord(Parser, 'BEGIN') then
    Exit(ParseCompoundStatement(Parser));
  if IsWord(Parser, 'CASE') then
    Exit(ParseCaseStatement(Parser));
  if IsWord(Parser, 'IF') then
    Exit(ParseIfStatement(Parser));
  if IsWord(Parser, 'WHILE') then
    Exit(ParseWhileStatement(Parser));
  if IsWord(Parser, 'REPEAT') then
    Exit(ParseRepeatStatement(Parser));
  if IsWord(Parser, 'FOR') then
    Exit(ParseForStatement(Parser));
  if Parser.Current.Kind = ptIdentifier then
    Exit(ParseIdentifierStatement(Parser));

  SetParserError(Parser, 'statement is outside parser prototype',
    Parser.Current.Line, Parser.Current.Column);
  Result := False;
end;

procedure InitParser(var Parser: TPascalParser;
  const Source: AnsiString);
begin
  InitPascalLexer(Parser.Lexer, Source);
  Parser.Current.Kind := ptInvalid;
  Parser.Current.Lexeme := '';
  Parser.Current.ByteOffset := 1;
  Parser.Current.Line := 1;
  Parser.Current.Column := 1;
  Parser.Failed := False;
  Parser.Error := '';
  Parser.ErrorLine := 0;
  Parser.ErrorColumn := 0;
  Advance(Parser);
end;

function FinishParse(var Parser: TPascalParser;
  out ErrorText: AnsiString; out ErrorLine, ErrorColumn: SizeInt): Boolean;
begin
  if not Parser.Failed and (Parser.Current.Kind <> ptEof) then
    SetParserError(Parser, 'unexpected token after parsed construct',
      Parser.Current.Line, Parser.Current.Column);

  ErrorText := Parser.Error;
  ErrorLine := Parser.ErrorLine;
  ErrorColumn := Parser.ErrorColumn;
  Result := not Parser.Failed;
end;

function ParsePascalExpression(const Source: AnsiString;
  out ErrorText: AnsiString; out ErrorLine, ErrorColumn: SizeInt): Boolean;
var
  Parser: TPascalParser;
begin
  InitParser(Parser, Source);
  if not Parser.Failed then
    ParseExpression(Parser);
  Result := FinishParse(Parser, ErrorText, ErrorLine, ErrorColumn);
end;

function ParsePascalBlock(const Source: AnsiString;
  out ErrorText: AnsiString; out ErrorLine, ErrorColumn: SizeInt): Boolean;
var
  Parser: TPascalParser;
begin
  InitParser(Parser, Source);
  if not Parser.Failed and IsWord(Parser, 'BEGIN') then
    ParseCompoundStatement(Parser)
  else if not Parser.Failed then
    SetParserError(Parser, 'expected keyword BEGIN',
      Parser.Current.Line, Parser.Current.Column);

  if not Parser.Failed then
    AcceptSymbol(Parser, '.');
  Result := FinishParse(Parser, ErrorText, ErrorLine, ErrorColumn);
end;

end.
