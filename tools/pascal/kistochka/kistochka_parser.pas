{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Кісточка: fail-closed синтаксичний аналізатор strict Pascal nucleus.
  Парсер не будує машинний код і не додає семантику FPC. }

unit kistochka_parser;

{$mode objfpc}{$H-}{$J-}

interface

uses
  kistochka_lexer;

type
  TParseErrorCode = (
    peNone,
    peLexical,
    peForbiddenConstruct,
    peUnexpectedToken,
    peExpectedIdentifier,
    peExpectedType,
    peExpectedStatement,
    peTrailingInput,
    peNestingLimit
  );

  TParseError = record
    Code: TParseErrorCode;
    LexError: TLexError;
    TokenKind: TTokenKind;
    Offset: LongInt;
    Line: LongInt;
    Column: LongInt;
  end;

function ParseSource(Source: PChar; SourceLength: LongInt;
  var Error: TParseError): Boolean;

implementation

const
  MaxParserNesting = 128;

type
  TParser = record
    Lexer: TLexer;
    Current: TToken;
    Error: TParseError;
    Failed: Boolean;
    NestingDepth: LongInt;
  end;

procedure SetFailure(var P: TParser; Code: TParseErrorCode);
begin
  if P.Failed then
    Exit;
  P.Failed := True;
  P.Error.Code := Code;
  P.Error.LexError := P.Lexer.Error;
  P.Error.TokenKind := P.Current.Kind;
  P.Error.Offset := P.Current.Offset;
  P.Error.Line := P.Current.Line;
  P.Error.Column := P.Current.Column;
  if P.Lexer.Error <> leNone then
  begin
    P.Error.Offset := P.Lexer.ErrorOffset;
    P.Error.Line := P.Lexer.ErrorLine;
    P.Error.Column := P.Lexer.ErrorColumn;
  end;
end;

function EnterNesting(var P: TParser): Boolean;
begin
  Result := False;
  if P.Failed then
    Exit;
  if P.NestingDepth >= MaxParserNesting then
  begin
    SetFailure(P, peNestingLimit);
    Exit;
  end;
  Inc(P.NestingDepth);
  Result := True;
end;

procedure LeaveNesting(var P: TParser);
begin
  if P.NestingDepth > 0 then
    Dec(P.NestingDepth);
end;

function IsOutsideFirstProfile(Kind: TTokenKind): Boolean;
begin
  case Kind of
    tkUnit, tkInterface, tkImplementation, tkUses,
    tkCase, tkOf, tkArray, tkRecord,
    tkPointer, tkPtrUInt, tkNil:
      Result := True;
  else
    Result := False;
  end;
end;

procedure Advance(var P: TParser);
begin
  if P.Failed then
    Exit;
  P.Current := LexerNext(P.Lexer);
  if P.Current.Kind = tkInvalid then
    SetFailure(P, peLexical)
  else if (P.Current.Kind = tkForbidden) or
          IsOutsideFirstProfile(P.Current.Kind) then
    SetFailure(P, peForbiddenConstruct);
end;

function Accept(var P: TParser; Kind: TTokenKind): Boolean;
begin
  Result := False;
  if P.Failed then
    Exit;
  if P.Current.Kind = Kind then
  begin
    Advance(P);
    Result := True;
  end;
end;

procedure Expect(var P: TParser; Kind: TTokenKind);
begin
  if P.Failed then
    Exit;
  if not Accept(P, Kind) then
    SetFailure(P, peUnexpectedToken);
end;

procedure ExpectIdentifier(var P: TParser);
begin
  if P.Failed then
    Exit;
  if P.Current.Kind <> tkIdentifier then
  begin
    SetFailure(P, peExpectedIdentifier);
    Exit;
  end;
  Advance(P);
end;

procedure ParseExpression(var P: TParser); forward;
procedure ParseStatement(var P: TParser); forward;
procedure ParseTypeSpec(var P: TParser); forward;
procedure ParseDeclarations(var P: TParser; BodyAllowed: Boolean); forward;

procedure ParseIdentifierList(var P: TParser);
begin
  ExpectIdentifier(P);
  while not P.Failed and (P.Current.Kind = tkComma) do
  begin
    Advance(P);
    ExpectIdentifier(P);
  end;
end;

procedure ParseTypeSpec(var P: TParser);
begin
  if P.Failed then
    Exit;

  case P.Current.Kind of
    tkIdentifier, tkByte, tkWord, tkLongWord, tkQWord, tkLongInt,
    tkInt64, tkBoolean, tkChar:
      Advance(P);
  else
    SetFailure(P, peExpectedType);
  end;
end;

procedure ParseConstSection(var P: TParser);
var
  HasDeclaration: Boolean;
begin
  Advance(P);
  HasDeclaration := False;
  while not P.Failed and (P.Current.Kind = tkIdentifier) do
  begin
    HasDeclaration := True;
    Advance(P);
    Expect(P, tkEqual);
    ParseExpression(P);
    Expect(P, tkSemicolon);
  end;
  if not P.Failed and not HasDeclaration then
    SetFailure(P, peExpectedIdentifier);
end;

procedure ParseTypeSection(var P: TParser);
var
  HasDeclaration: Boolean;
begin
  Advance(P);
  HasDeclaration := False;
  while not P.Failed and (P.Current.Kind = tkIdentifier) do
  begin
    HasDeclaration := True;
    Advance(P);
    Expect(P, tkEqual);
    ParseTypeSpec(P);
    Expect(P, tkSemicolon);
  end;
  if not P.Failed and not HasDeclaration then
    SetFailure(P, peExpectedIdentifier);
end;

procedure ParseVarSection(var P: TParser);
var
  HasDeclaration: Boolean;
begin
  Advance(P);
  HasDeclaration := False;
  while not P.Failed and (P.Current.Kind = tkIdentifier) do
  begin
    HasDeclaration := True;
    ParseIdentifierList(P);
    Expect(P, tkColon);
    ParseTypeSpec(P);
    Expect(P, tkSemicolon);
  end;
  if not P.Failed and not HasDeclaration then
    SetFailure(P, peExpectedIdentifier);
end;

procedure ParseParameters(var P: TParser);
var
  ContinueParameters: Boolean;
begin
  if not Accept(P, tkLParen) then
    Exit;
  ContinueParameters := P.Current.Kind <> tkRParen;
  while ContinueParameters and not P.Failed do
  begin
    if (P.Current.Kind = tkConst) or (P.Current.Kind = tkVar) or
       (P.Current.Kind = tkOut) then
      Advance(P);
    ParseIdentifierList(P);
    Expect(P, tkColon);
    ParseTypeSpec(P);
    if P.Current.Kind = tkSemicolon then
      Advance(P)
    else
      ContinueParameters := False;
  end;
  Expect(P, tkRParen);
end;

procedure ParseCompound(var P: TParser);
begin
  Expect(P, tkBegin);
  while not P.Failed and (P.Current.Kind <> tkEnd) do
  begin
    if P.Current.Kind = tkSemicolon then
      Advance(P)
    else
    begin
      ParseStatement(P);
      if P.Current.Kind = tkSemicolon then
        Advance(P)
      else if (not P.Failed) and (P.Current.Kind <> tkEnd) then
        SetFailure(P, peUnexpectedToken);
    end;
  end;
  Expect(P, tkEnd);
end;

procedure ParseRoutine(var P: TParser; BodyAllowed: Boolean);
var
  IsFunction: Boolean;
begin
  if P.Failed or not EnterNesting(P) then
    Exit;

  IsFunction := P.Current.Kind = tkFunction;
  Advance(P);
  ExpectIdentifier(P);
  ParseParameters(P);
  if IsFunction then
  begin
    Expect(P, tkColon);
    ParseTypeSpec(P);
  end;
  Expect(P, tkSemicolon);

  if BodyAllowed and not P.Failed then
  begin
    ParseDeclarations(P, True);
    ParseCompound(P);
    Expect(P, tkSemicolon);
  end;

  LeaveNesting(P);
end;

procedure ParseDeclarations(var P: TParser; BodyAllowed: Boolean);
var
  Again: Boolean;
begin
  Again := True;
  while Again and not P.Failed do
  begin
    Again := False;
    if P.Current.Kind = tkConst then
    begin
      Again := True;
      ParseConstSection(P);
    end
    else if P.Current.Kind = tkType then
    begin
      Again := True;
      ParseTypeSection(P);
    end
    else if P.Current.Kind = tkVar then
    begin
      Again := True;
      ParseVarSection(P);
    end
    else if (P.Current.Kind = tkProcedure) or
            (P.Current.Kind = tkFunction) then
    begin
      Again := True;
      ParseRoutine(P, BodyAllowed);
    end;
  end;
end;

procedure ParseDesignator(var P: TParser);
begin
  ExpectIdentifier(P);
end;

procedure ParseCallArguments(var P: TParser);
begin
  Expect(P, tkLParen);
  if P.Current.Kind <> tkRParen then
  begin
    ParseExpression(P);
    while not P.Failed and (P.Current.Kind = tkComma) do
    begin
      Advance(P);
      ParseExpression(P);
    end;
  end;
  Expect(P, tkRParen);
end;

procedure ParseFactor(var P: TParser);
begin
  if P.Failed or not EnterNesting(P) then
    Exit;

  case P.Current.Kind of
    tkNot:
      begin
        Advance(P);
        ParseFactor(P);
      end;

    tkIdentifier:
      begin
        ParseDesignator(P);
        if P.Current.Kind = tkLParen then
          ParseCallArguments(P);
      end;

    tkInteger, tkCharacter, tkTrue, tkFalse:
      Advance(P);

    tkLParen:
      begin
        Advance(P);
        ParseExpression(P);
        Expect(P, tkRParen);
      end;
  else
    SetFailure(P, peUnexpectedToken);
  end;

  LeaveNesting(P);
end;

procedure ParseTerm(var P: TParser);
begin
  ParseFactor(P);
  while not P.Failed and
    ((P.Current.Kind = tkStar) or
     (P.Current.Kind = tkDiv) or (P.Current.Kind = tkMod) or
     (P.Current.Kind = tkAnd) or (P.Current.Kind = tkShl) or
     (P.Current.Kind = tkShr)) do
  begin
    Advance(P);
    ParseFactor(P);
  end;
end;

procedure ParseSimpleExpression(var P: TParser);
begin
  if (P.Current.Kind = tkPlus) or (P.Current.Kind = tkMinus) then
    Advance(P);
  ParseTerm(P);
  while not P.Failed and
    ((P.Current.Kind = tkPlus) or (P.Current.Kind = tkMinus) or
     (P.Current.Kind = tkOr) or (P.Current.Kind = tkXor)) do
  begin
    Advance(P);
    ParseTerm(P);
  end;
end;

procedure ParseExpression(var P: TParser);
begin
  ParseSimpleExpression(P);
  if not P.Failed and
    ((P.Current.Kind = tkEqual) or (P.Current.Kind = tkNotEqual) or
     (P.Current.Kind = tkLess) or (P.Current.Kind = tkLessEqual) or
     (P.Current.Kind = tkGreater) or (P.Current.Kind = tkGreaterEqual)) then
  begin
    Advance(P);
    ParseSimpleExpression(P);
  end;
end;

procedure ParseStatementSequence(var P: TParser; Terminator: TTokenKind);
begin
  while not P.Failed and (P.Current.Kind <> Terminator) do
  begin
    if P.Current.Kind = tkSemicolon then
      Advance(P)
    else
    begin
      ParseStatement(P);
      if P.Current.Kind = tkSemicolon then
        Advance(P)
      else if (not P.Failed) and (P.Current.Kind <> Terminator) then
        SetFailure(P, peUnexpectedToken);
    end;
  end;
end;

procedure ParseStatement(var P: TParser);
begin
  if P.Failed or not EnterNesting(P) then
    Exit;

  case P.Current.Kind of
    tkBegin:
      ParseCompound(P);

    tkIdentifier:
      begin
        ParseDesignator(P);
        if Accept(P, tkAssign) then
          ParseExpression(P)
        else if P.Current.Kind = tkLParen then
          ParseCallArguments(P);
      end;

    tkIf:
      begin
        Advance(P);
        ParseExpression(P);
        Expect(P, tkThen);
        ParseStatement(P);
        if Accept(P, tkElse) then
          ParseStatement(P);
      end;

    tkWhile:
      begin
        Advance(P);
        ParseExpression(P);
        Expect(P, tkDo);
        ParseStatement(P);
      end;

    tkFor:
      begin
        Advance(P);
        ExpectIdentifier(P);
        Expect(P, tkAssign);
        ParseExpression(P);
        if (P.Current.Kind = tkTo) or (P.Current.Kind = tkDownto) then
          Advance(P)
        else
          SetFailure(P, peUnexpectedToken);
        ParseExpression(P);
        Expect(P, tkDo);
        ParseStatement(P);
      end;

    tkRepeat:
      begin
        Advance(P);
        ParseStatementSequence(P, tkUntil);
        Expect(P, tkUntil);
        ParseExpression(P);
      end;


  else
    SetFailure(P, peExpectedStatement);
  end;

  LeaveNesting(P);
end;

procedure ParseProgram(var P: TParser);
begin
  Expect(P, tkProgram);
  ExpectIdentifier(P);
  Expect(P, tkSemicolon);
  ParseDeclarations(P, True);
  ParseCompound(P);
  Expect(P, tkDot);
end;

function ParseSource(Source: PChar; SourceLength: LongInt;
  var Error: TParseError): Boolean;
var
  P: TParser;
begin
  P.Failed := False;
  P.NestingDepth := 0;
  P.Error.Code := peNone;
  P.Error.LexError := leNone;
  P.Error.TokenKind := tkEof;
  P.Error.Offset := 0;
  P.Error.Line := 1;
  P.Error.Column := 1;
  LexerInit(P.Lexer, Source, SourceLength);
  P.Current.Kind := tkInvalid;
  P.Current.Offset := 0;
  P.Current.Length := 0;
  P.Current.Line := 1;
  P.Current.Column := 1;
  P.Current.NumberValue := 0;
  Advance(P);

  if not P.Failed then
  begin
    if P.Current.Kind = tkProgram then
      ParseProgram(P)
    else
      SetFailure(P, peUnexpectedToken);
  end;

  if not P.Failed and (P.Current.Kind <> tkEof) then
    SetFailure(P, peTrailingInput);

  Error := P.Error;
  Result := not P.Failed;
end;

end.
