{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Кісточка: fail-closed parser і структурний AST strict Pascal nucleus.
  Семантичної перевірки та генерації машинного коду ще немає. }

unit kistochka_parser;

{$mode objfpc}{$H-}{$J-}

interface

uses
  kistochka_lexer, kistochka_ast, kistochka_expression;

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
    peNestingLimit,
    peAstFailure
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

function ParseSourceWithAst(Source: PChar; SourceLength: LongInt;
  var Arena: TAstArena; var Error: TParseError): Boolean;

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
    Arena: PAstArena;
    LastEndOffset: LongInt;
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


function NewAstNode(var P: TParser; Kind: TAstNodeKind;
  StartOffset, EndOffset: LongInt; Value: QWord;
  OperatorCode: LongInt): TAstNodeId;
begin
  Result := KISTOCHKA_AST_NO_NODE;
  if P.Arena = nil then Exit;
  Result := AstNewNode(P.Arena^, Kind, StartOffset, EndOffset, Value, OperatorCode);
  if Result = KISTOCHKA_AST_NO_NODE then SetFailure(P, peAstFailure);
end;

procedure AddAstChild(var P: TParser; ParentId, ChildId: TAstNodeId);
begin
  if P.Failed or (P.Arena = nil) or (ParentId = KISTOCHKA_AST_NO_NODE) or
     (ChildId = KISTOCHKA_AST_NO_NODE) then Exit;
  if not AstAppendChild(P.Arena^, ParentId, ChildId) then
    SetFailure(P, peAstFailure);
end;

procedure AddAstToken(var P: TParser; ParentId: TAstNodeId;
  Kind: TAstNodeKind; const Token: TToken);
var NodeId: TAstNodeId;
begin
  if (P.Arena = nil) or (ParentId = KISTOCHKA_AST_NO_NODE) then Exit;
  NodeId := NewAstNode(P, Kind, Token.Offset, Token.Offset + Token.Length,
    Token.NumberValue, 0);
  AddAstChild(P, ParentId, NodeId);
end;

procedure FinishAstNode(var P: TParser; NodeId: TAstNodeId);
begin
  if (P.Arena <> nil) and (NodeId >= 0) and (NodeId < P.Arena^.Count) then
    P.Arena^.Nodes[NodeId].EndOffset := P.LastEndOffset;
end;

procedure SetAstOperator(var P: TParser; NodeId: TAstNodeId; OperatorCode: LongInt);
begin
  if (P.Arena <> nil) and (NodeId >= 0) and (NodeId < P.Arena^.Count) then
    P.Arena^.Nodes[NodeId].OperatorCode := OperatorCode;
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
  if (P.Current.Kind <> tkInvalid) and (P.Current.Kind <> tkEof) then
    P.LastEndOffset := P.Current.Offset + P.Current.Length;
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
procedure ParseExpressionAst(var P: TParser; ParentId: TAstNodeId); forward;
procedure ParseStatement(var P: TParser; ParentId: TAstNodeId); forward;
procedure ParseCompound(var P: TParser; ParentId: TAstNodeId); forward;
procedure ParseTypeSpec(var P: TParser; ParentId: TAstNodeId); forward;
procedure ParseDeclarations(var P: TParser; ParentId: TAstNodeId;
  BodyAllowed: Boolean); forward;
procedure ParseRoutine(var P: TParser; ParentId: TAstNodeId;
  BodyAllowed: Boolean); forward;

procedure ParseIdentifierList(var P: TParser; ParentId: TAstNodeId);
var
  Token: TToken;
begin
  if P.Current.Kind = tkIdentifier then
  begin
    Token := P.Current;
    ExpectIdentifier(P);
    AddAstToken(P, ParentId, akIdentifier, Token);
  end
  else
    ExpectIdentifier(P);

  while not P.Failed and (P.Current.Kind = tkComma) do
  begin
    Advance(P);
    if P.Current.Kind = tkIdentifier then
    begin
      Token := P.Current;
      ExpectIdentifier(P);
      AddAstToken(P, ParentId, akIdentifier, Token);
    end
    else
      ExpectIdentifier(P);
  end;
end;

procedure ParseTypeSpec(var P: TParser; ParentId: TAstNodeId);
var
  Token: TToken;
  NodeId: TAstNodeId;
begin
  if P.Failed then
    Exit;

  case P.Current.Kind of
    tkIdentifier, tkByte, tkWord, tkLongWord, tkQWord, tkLongInt,
    tkInt64, tkBoolean, tkChar:
      begin
        Token := P.Current;
        Advance(P);
        if ParentId <> KISTOCHKA_AST_NO_NODE then
        begin
          NodeId := NewAstNode(P, akNamedType, Token.Offset,
            Token.Offset + Token.Length, 0, Ord(Token.Kind));
          AddAstChild(P, ParentId, NodeId);
        end;
      end;
  else
    SetFailure(P, peExpectedType);
  end;
end;

procedure ParseConstSection(var P: TParser; ParentId: TAstNodeId);
var
  HasDeclaration: Boolean;
  NameToken: TToken;
  DeclarationId: TAstNodeId;
begin
  Advance(P);
  HasDeclaration := False;
  while not P.Failed and (P.Current.Kind = tkIdentifier) do
  begin
    HasDeclaration := True;
    NameToken := P.Current;
    DeclarationId := NewAstNode(P, akConstDeclaration, NameToken.Offset,
      NameToken.Offset + NameToken.Length, 0, 0);
    AddAstChild(P, ParentId, DeclarationId);
    Advance(P);
    AddAstToken(P, DeclarationId, akIdentifier, NameToken);
    Expect(P, tkEqual);
    ParseExpressionAst(P, DeclarationId);
    Expect(P, tkSemicolon);
    FinishAstNode(P, DeclarationId);
  end;
  if not P.Failed and not HasDeclaration then
    SetFailure(P, peExpectedIdentifier);
end;

procedure ParseTypeSection(var P: TParser; ParentId: TAstNodeId);
var
  HasDeclaration: Boolean;
  NameToken: TToken;
  DeclarationId: TAstNodeId;
begin
  Advance(P);
  HasDeclaration := False;
  while not P.Failed and (P.Current.Kind = tkIdentifier) do
  begin
    HasDeclaration := True;
    NameToken := P.Current;
    DeclarationId := NewAstNode(P, akTypeDeclaration, NameToken.Offset,
      NameToken.Offset + NameToken.Length, 0, 0);
    AddAstChild(P, ParentId, DeclarationId);
    Advance(P);
    AddAstToken(P, DeclarationId, akIdentifier, NameToken);
    Expect(P, tkEqual);
    ParseTypeSpec(P, DeclarationId);
    Expect(P, tkSemicolon);
    FinishAstNode(P, DeclarationId);
  end;
  if not P.Failed and not HasDeclaration then
    SetFailure(P, peExpectedIdentifier);
end;

procedure ParseVarSection(var P: TParser; ParentId: TAstNodeId);
var
  HasDeclaration: Boolean;
  StartToken: TToken;
  DeclarationId: TAstNodeId;
begin
  Advance(P);
  HasDeclaration := False;
  while not P.Failed and (P.Current.Kind = tkIdentifier) do
  begin
    HasDeclaration := True;
    StartToken := P.Current;
    DeclarationId := NewAstNode(P, akVariableDeclaration, StartToken.Offset,
      StartToken.Offset + StartToken.Length, 0, 0);
    AddAstChild(P, ParentId, DeclarationId);
    ParseIdentifierList(P, DeclarationId);
    Expect(P, tkColon);
    ParseTypeSpec(P, DeclarationId);
    Expect(P, tkSemicolon);
    FinishAstNode(P, DeclarationId);
  end;
  if not P.Failed and not HasDeclaration then
    SetFailure(P, peExpectedIdentifier);
end;

procedure ParseParameters(var P: TParser; ParentId: TAstNodeId);
var
  ContinueParameters: Boolean;
  StartToken, ModeToken: TToken;
  ParameterId: TAstNodeId;
  ModeCode: LongInt;
begin
  if not Accept(P, tkLParen) then
    Exit;
  ContinueParameters := P.Current.Kind <> tkRParen;
  while ContinueParameters and not P.Failed do
  begin
    StartToken := P.Current;
    ModeCode := 0;
    if (P.Current.Kind = tkConst) or (P.Current.Kind = tkVar) or
       (P.Current.Kind = tkOut) then
    begin
      ModeToken := P.Current;
      ModeCode := Ord(ModeToken.Kind);
      Advance(P);
    end;

    ParameterId := NewAstNode(P, akParameter, StartToken.Offset,
      StartToken.Offset + StartToken.Length, 0, ModeCode);
    AddAstChild(P, ParentId, ParameterId);
    ParseIdentifierList(P, ParameterId);
    Expect(P, tkColon);
    ParseTypeSpec(P, ParameterId);
    if P.Current.Kind = tkSemicolon then
      Advance(P)
    else
      ContinueParameters := False;
    FinishAstNode(P, ParameterId);
  end;
  Expect(P, tkRParen);
end;

procedure ParseCompound(var P: TParser; ParentId: TAstNodeId);
var CompoundId: TAstNodeId; StartOffset: LongInt;
begin
  StartOffset := P.Current.Offset;
  CompoundId := KISTOCHKA_AST_NO_NODE;
  if ParentId <> KISTOCHKA_AST_NO_NODE then
  begin
    CompoundId := NewAstNode(P, akCompoundStatement, StartOffset, StartOffset, 0, 0);
    AddAstChild(P, ParentId, CompoundId);
  end;
  Expect(P, tkBegin);
  while not P.Failed and (P.Current.Kind <> tkEnd) do
  begin
    if P.Current.Kind = tkSemicolon then Advance(P)
    else
    begin
      ParseStatement(P, CompoundId);
      if P.Current.Kind = tkSemicolon then Advance(P)
      else if (not P.Failed) and (P.Current.Kind <> tkEnd) then SetFailure(P, peUnexpectedToken);
    end;
  end;
  Expect(P, tkEnd);
  FinishAstNode(P, CompoundId);
end;

procedure ParseRoutine(var P: TParser; ParentId: TAstNodeId;
  BodyAllowed: Boolean);
var
  IsFunction: Boolean;
  StartToken, NameToken: TToken;
  RoutineId: TAstNodeId;
begin
  if P.Failed or not EnterNesting(P) then
    Exit;

  StartToken := P.Current;
  IsFunction := P.Current.Kind = tkFunction;
  RoutineId := NewAstNode(P, akRoutineDeclaration, StartToken.Offset,
    StartToken.Offset + StartToken.Length, 0, Ord(IsFunction));
  AddAstChild(P, ParentId, RoutineId);

  Advance(P);
  NameToken := P.Current;
  ExpectIdentifier(P);
  AddAstToken(P, RoutineId, akIdentifier, NameToken);
  ParseParameters(P, RoutineId);
  if IsFunction then
  begin
    Expect(P, tkColon);
    ParseTypeSpec(P, RoutineId);
  end;
  Expect(P, tkSemicolon);

  if BodyAllowed and not P.Failed then
  begin
    ParseDeclarations(P, RoutineId, True);
    ParseCompound(P, RoutineId);
    Expect(P, tkSemicolon);
  end;

  FinishAstNode(P, RoutineId);
  LeaveNesting(P);
end;

procedure ParseDeclarations(var P: TParser; ParentId: TAstNodeId;
  BodyAllowed: Boolean);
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
      ParseConstSection(P, ParentId);
    end
    else if P.Current.Kind = tkType then
    begin
      Again := True;
      ParseTypeSection(P, ParentId);
    end
    else if P.Current.Kind = tkVar then
    begin
      Again := True;
      ParseVarSection(P, ParentId);
    end
    else if (P.Current.Kind = tkProcedure) or
            (P.Current.Kind = tkFunction) then
    begin
      Again := True;
      ParseRoutine(P, ParentId, BodyAllowed);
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


procedure ParseExpressionAst(var P: TParser; ParentId: TAstNodeId);
var StartOffset, ExpressionLength: LongInt;
    ExpressionRoot: TAstNodeId;
    ExpressionError: TExpressionError;
begin
  StartOffset := P.Current.Offset;
  ParseExpression(P);
  if P.Failed or (P.Arena = nil) or (ParentId = KISTOCHKA_AST_NO_NODE) then Exit;
  ExpressionLength := P.LastEndOffset - StartOffset;
  if ExpressionLength <= 0 then begin SetFailure(P, peAstFailure); Exit; end;
  if not ParseExpressionIntoArena(P.Lexer.Source + StartOffset, ExpressionLength,
      StartOffset, P.Arena^, ExpressionRoot, ExpressionError) then
  begin
    SetFailure(P, peAstFailure);
    Exit;
  end;
  AddAstChild(P, ParentId, ExpressionRoot);
end;

procedure ParseStatementSequence(var P: TParser; Terminator: TTokenKind;
  ParentId: TAstNodeId);
begin
  while not P.Failed and (P.Current.Kind <> Terminator) do
  begin
    if P.Current.Kind = tkSemicolon then Advance(P)
    else
    begin
      ParseStatement(P, ParentId);
      if P.Current.Kind = tkSemicolon then Advance(P)
      else if (not P.Failed) and (P.Current.Kind <> Terminator) then SetFailure(P, peUnexpectedToken);
    end;
  end;
end;

procedure ParseCallStatementArguments(var P: TParser; CallId: TAstNodeId);
begin
  Expect(P, tkLParen);
  if P.Current.Kind <> tkRParen then
  begin
    ParseExpressionAst(P, CallId);
    while not P.Failed and (P.Current.Kind = tkComma) do
    begin
      Advance(P);
      ParseExpressionAst(P, CallId);
    end;
  end;
  Expect(P, tkRParen);
end;

procedure ParseStatement(var P: TParser; ParentId: TAstNodeId);
var NodeId, IdentifierId: TAstNodeId;
    StartToken, DirectionToken: TToken;
begin
  if P.Failed or not EnterNesting(P) then Exit;
  StartToken := P.Current;
  NodeId := KISTOCHKA_AST_NO_NODE;
  case P.Current.Kind of
    tkBegin:
      ParseCompound(P, ParentId);
    tkIdentifier:
      begin
        ParseDesignator(P);
        if Accept(P, tkAssign) then
        begin
          if ParentId <> KISTOCHKA_AST_NO_NODE then
          begin
            NodeId := NewAstNode(P, akAssignment, StartToken.Offset,
              StartToken.Offset + StartToken.Length, 0, 0);
            AddAstChild(P, ParentId, NodeId);
            IdentifierId := NewAstNode(P, akIdentifier, StartToken.Offset,
              StartToken.Offset + StartToken.Length, 0, 0);
            AddAstChild(P, NodeId, IdentifierId);
          end;
          ParseExpressionAst(P, NodeId);
          FinishAstNode(P, NodeId);
        end
        else
        begin
          if ParentId <> KISTOCHKA_AST_NO_NODE then
          begin
            NodeId := NewAstNode(P, akCallExpression, StartToken.Offset,
              StartToken.Offset + StartToken.Length, 0, 0);
            AddAstChild(P, ParentId, NodeId);
            IdentifierId := NewAstNode(P, akIdentifier, StartToken.Offset,
              StartToken.Offset + StartToken.Length, 0, 0);
            AddAstChild(P, NodeId, IdentifierId);
          end;
          if P.Current.Kind = tkLParen then ParseCallStatementArguments(P, NodeId);
          FinishAstNode(P, NodeId);
        end;
      end;
    tkIf:
      begin
        if ParentId <> KISTOCHKA_AST_NO_NODE then begin
          NodeId := NewAstNode(P, akIfStatement, StartToken.Offset,
            StartToken.Offset + StartToken.Length, 0, 0);
          AddAstChild(P, ParentId, NodeId);
        end;
        Advance(P);
        ParseExpressionAst(P, NodeId);
        Expect(P, tkThen);
        ParseStatement(P, NodeId);
        if Accept(P, tkElse) then ParseStatement(P, NodeId);
        FinishAstNode(P, NodeId);
      end;
    tkWhile:
      begin
        if ParentId <> KISTOCHKA_AST_NO_NODE then begin
          NodeId := NewAstNode(P, akWhileStatement, StartToken.Offset,
            StartToken.Offset + StartToken.Length, 0, 0);
          AddAstChild(P, ParentId, NodeId);
        end;
        Advance(P);
        ParseExpressionAst(P, NodeId);
        Expect(P, tkDo);
        ParseStatement(P, NodeId);
        FinishAstNode(P, NodeId);
      end;
    tkFor:
      begin
        if ParentId <> KISTOCHKA_AST_NO_NODE then begin
          NodeId := NewAstNode(P, akForStatement, StartToken.Offset,
            StartToken.Offset + StartToken.Length, 0, 0);
          AddAstChild(P, ParentId, NodeId);
        end;
        Advance(P);
        StartToken := P.Current;
        ExpectIdentifier(P);
        if NodeId <> KISTOCHKA_AST_NO_NODE then begin
          IdentifierId := NewAstNode(P, akIdentifier, StartToken.Offset,
            StartToken.Offset + StartToken.Length, 0, 0);
          AddAstChild(P, NodeId, IdentifierId);
        end;
        Expect(P, tkAssign);
        ParseExpressionAst(P, NodeId);
        if (P.Current.Kind = tkTo) or (P.Current.Kind = tkDownto) then
        begin
          DirectionToken := P.Current;
          SetAstOperator(P, NodeId, Ord(DirectionToken.Kind));
          Advance(P);
        end
        else SetFailure(P, peUnexpectedToken);
        ParseExpressionAst(P, NodeId);
        Expect(P, tkDo);
        ParseStatement(P, NodeId);
        FinishAstNode(P, NodeId);
      end;
    tkRepeat:
      begin
        if ParentId <> KISTOCHKA_AST_NO_NODE then begin
          NodeId := NewAstNode(P, akRepeatStatement, StartToken.Offset,
            StartToken.Offset + StartToken.Length, 0, 0);
          AddAstChild(P, ParentId, NodeId);
        end;
        Advance(P);
        ParseStatementSequence(P, tkUntil, NodeId);
        Expect(P, tkUntil);
        ParseExpressionAst(P, NodeId);
        FinishAstNode(P, NodeId);
      end;
  else
    SetFailure(P, peExpectedStatement);
  end;
  LeaveNesting(P);
end;

procedure ParseProgram(var P: TParser);
var ProgramId, BlockId: TAstNodeId;
    NameToken: TToken;
begin
  ProgramId := NewAstNode(P, akProgram, 0, P.Lexer.SourceLength, 0, 0);
  Expect(P, tkProgram);
  NameToken := P.Current;
  ExpectIdentifier(P);
  AddAstToken(P, ProgramId, akIdentifier, NameToken);
  Expect(P, tkSemicolon);
  BlockId := NewAstNode(P, akBlock, 0, P.Lexer.SourceLength, 0, 0);
  AddAstChild(P, ProgramId, BlockId);
  ParseDeclarations(P, BlockId, True);
  ParseCompound(P, BlockId);
  Expect(P, tkDot);
  FinishAstNode(P, BlockId);
  FinishAstNode(P, ProgramId);
end;

function ParseSourceInternal(Source: PChar; SourceLength: LongInt;
  Arena: PAstArena; var Error: TParseError): Boolean;
var P: TParser;
begin
  P.Failed := False;
  P.NestingDepth := 0;
  P.Arena := Arena;
  P.LastEndOffset := 0;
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
    if P.Current.Kind = tkProgram then ParseProgram(P)
    else SetFailure(P, peUnexpectedToken);
  end;
  if not P.Failed and (P.Current.Kind <> tkEof) then SetFailure(P, peTrailingInput);
  if not P.Failed and (P.Arena <> nil) and not AstValidate(P.Arena^) then
    SetFailure(P, peAstFailure);
  Error := P.Error;
  Result := not P.Failed;
end;

function ParseSource(Source: PChar; SourceLength: LongInt;
  var Error: TParseError): Boolean;
begin
  Result := ParseSourceInternal(Source, SourceLength, nil, Error);
end;

function ParseSourceWithAst(Source: PChar; SourceLength: LongInt;
  var Arena: TAstArena; var Error: TParseError): Boolean;
begin
  AstInit(Arena, SourceLength);
  Result := ParseSourceInternal(Source, SourceLength, @Arena, Error);
  { A rejected program must not leak a half-built tree to later compiler phases. }
  if not Result then
    AstInit(Arena, SourceLength);
end;

end.
