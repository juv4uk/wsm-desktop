{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Кісточка: fail-closed ObjFPC parser із необов'язковою побудовою AST програми.
  ParseSource перевіряє граматику; ParseSourceWithAst будує дерево вузлів.
  Обидва режими ще не виконують семантичну перевірку чи генерацію коду. }

unit kistochka_parser;

{$mode objfpc}{$H-}{$J-}

interface

uses
  kistochka_lexer, kistochka_ast, kistochka_expression_parser;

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
  var Arena: TAstArena; out RootId: TAstNodeId;
  var Error: TParseError): Boolean;

implementation

const
  MaxParserDepth = 128;

type
  TParser = record
    Lexer: TLexer;
    Current: TToken;
    Error: TParseError;
    Failed: Boolean;
    Depth: LongInt;
    Ast: PAstArena;
    AstParent: TAstNodeId;
    AstRoot: TAstNodeId;
    LastTokenEnd: LongInt;
    SourceLength: LongInt;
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

procedure SetAstFailure(var P: TParser);
begin
  if P.Failed then
    Exit;
  P.Failed := True;
  P.Error.Code := peAstFailure;
  P.Error.LexError := P.Lexer.Error;
  P.Error.TokenKind := P.Current.Kind;
  P.Error.Offset := P.Current.Offset;
  P.Error.Line := P.Current.Line;
  P.Error.Column := P.Current.Column;
end;

function AstBeginNode(var P: TParser; Kind: TAstNodeKind;
  out PreviousParent: TAstNodeId): TAstNodeId;
begin
  Result := KISTOCHKA_AST_NO_NODE;
  PreviousParent := P.AstParent;
  if (P.Ast = nil) or P.Failed then
    Exit;

  Result := AstNewNode(P.Ast^, Kind, P.Current.Offset,
    P.Current.Offset + P.Current.Length, P.Current.NumberValue,
    Ord(P.Current.Kind));
  if Result = KISTOCHKA_AST_NO_NODE then
  begin
    SetAstFailure(P);
    Exit;
  end;

  if PreviousParent <> KISTOCHKA_AST_NO_NODE then
  begin
    if not AstAppendChild(P.Ast^, PreviousParent, Result) then
    begin
      SetAstFailure(P);
      Exit;
    end;
  end
  else if P.AstRoot = KISTOCHKA_AST_NO_NODE then
    P.AstRoot := Result
  else
  begin
    SetAstFailure(P);
    Exit;
  end;

  P.AstParent := Result;
end;

procedure AstFinishNode(var P: TParser; NodeId,
  PreviousParent: TAstNodeId);
begin
  if (NodeId <> KISTOCHKA_AST_NO_NODE) and (P.Ast <> nil) then
  begin
    if P.LastTokenEnd >= P.Ast^.Nodes[NodeId].StartOffset then
      P.Ast^.Nodes[NodeId].EndOffset := P.LastTokenEnd;
  end;
  P.AstParent := PreviousParent;
end;

procedure AstAddCurrentToken(var P: TParser; Kind: TAstNodeKind);
var
  NodeId: TAstNodeId;
begin
  if (P.Ast = nil) or P.Failed then
    Exit;
  NodeId := AstNewNode(P.Ast^, Kind, P.Current.Offset,
    P.Current.Offset + P.Current.Length, P.Current.NumberValue,
    Ord(P.Current.Kind));
  if (NodeId = KISTOCHKA_AST_NO_NODE) or
     (P.AstParent = KISTOCHKA_AST_NO_NODE) or
     not AstAppendChild(P.Ast^, P.AstParent, NodeId) then
    SetAstFailure(P);
end;

function AstExpressionIsInProfile(const Arena: TAstArena;
  RootId: TAstNodeId): Boolean;
var
  Stack: array[0..KISTOCHKA_AST_MAX_NODES - 1] of TAstNodeId;
  Top, NodeId, ChildId: LongInt;
begin
  Result := False;
  if (RootId < 0) or (RootId >= Arena.Count) then
    Exit;

  Top := 0;
  Stack[Top] := RootId;
  while Top >= 0 do
  begin
    NodeId := Stack[Top];
    Dec(Top);
    case Arena.Nodes[NodeId].Kind of
      akNilLiteral, akFieldExpression, akIndexExpression,
      akDereferenceExpression:
        Exit;
      akUnaryExpression:
        if Arena.Nodes[NodeId].OperatorCode = Ord(tkAt) then
          Exit;
    else
      { All other AST node kinds are admitted by this first profile. }
    end;

    ChildId := Arena.Nodes[NodeId].FirstChild;
    while ChildId <> KISTOCHKA_AST_NO_NODE do
    begin
      if (ChildId < 0) or (ChildId >= Arena.Count) or
         (Top >= KISTOCHKA_AST_MAX_NODES - 1) then
        Exit;
      Inc(Top);
      Stack[Top] := ChildId;
      ChildId := Arena.Nodes[ChildId].NextSibling;
    end;
  end;

  Result := True;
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
  P.LastTokenEnd := P.Current.Offset + P.Current.Length;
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
  AstAddCurrentToken(P, akIdentifier);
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
      begin
        AstAddCurrentToken(P, akNamedType);
        Advance(P);
      end;
  else
    SetFailure(P, peExpectedType);
  end;
end;

procedure ParseConstSection(var P: TParser);
var
  SectionId, PreviousSection: TAstNodeId;
  DeclarationId, PreviousDeclaration: TAstNodeId;
begin
  SectionId := AstBeginNode(P, akConstSection, PreviousSection);
  Advance(P);
  while not P.Failed and (P.Current.Kind = tkIdentifier) do
  begin
    DeclarationId := AstBeginNode(P, akConstDeclaration, PreviousDeclaration);
    ExpectIdentifier(P);
    Expect(P, tkEqual);
    ParseExpression(P);
    Expect(P, tkSemicolon);
    AstFinishNode(P, DeclarationId, PreviousDeclaration);
  end;
  AstFinishNode(P, SectionId, PreviousSection);
end;

procedure ParseTypeSection(var P: TParser);
var
  SectionId, PreviousSection: TAstNodeId;
  DeclarationId, PreviousDeclaration: TAstNodeId;
begin
  SectionId := AstBeginNode(P, akTypeSection, PreviousSection);
  Advance(P);
  while not P.Failed and (P.Current.Kind = tkIdentifier) do
  begin
    DeclarationId := AstBeginNode(P, akTypeDeclaration, PreviousDeclaration);
    ExpectIdentifier(P);
    Expect(P, tkEqual);
    ParseTypeSpec(P);
    Expect(P, tkSemicolon);
    AstFinishNode(P, DeclarationId, PreviousDeclaration);
  end;
  AstFinishNode(P, SectionId, PreviousSection);
end;

procedure ParseVarSection(var P: TParser);
var
  SectionId, PreviousSection: TAstNodeId;
  DeclarationId, PreviousDeclaration: TAstNodeId;
begin
  SectionId := AstBeginNode(P, akVarSection, PreviousSection);
  Advance(P);
  while not P.Failed and (P.Current.Kind = tkIdentifier) do
  begin
    DeclarationId := AstBeginNode(P, akVariableDeclaration, PreviousDeclaration);
    ParseIdentifierList(P);
    Expect(P, tkColon);
    ParseTypeSpec(P);
    Expect(P, tkSemicolon);
    AstFinishNode(P, DeclarationId, PreviousDeclaration);
  end;
  AstFinishNode(P, SectionId, PreviousSection);
end;

procedure ParseParameters(var P: TParser);
var
  ContinueParameters: Boolean;
  ParameterId, PreviousParameter: TAstNodeId;
begin
  if not Accept(P, tkLParen) then
    Exit;
  ContinueParameters := P.Current.Kind <> tkRParen;
  while ContinueParameters and not P.Failed do
  begin
    ParameterId := AstBeginNode(P, akParameter, PreviousParameter);
    if (P.Current.Kind = tkConst) or (P.Current.Kind = tkVar) or
       (P.Current.Kind = tkOut) then
    begin
      if (P.Ast <> nil) and
         (ParameterId <> KISTOCHKA_AST_NO_NODE) then
        P.Ast^.Nodes[ParameterId].OperatorCode := Ord(P.Current.Kind);
      Advance(P);
    end;
    ParseIdentifierList(P);
    Expect(P, tkColon);
    ParseTypeSpec(P);
    AstFinishNode(P, ParameterId, PreviousParameter);
    if P.Current.Kind = tkSemicolon then
      Advance(P)
    else
      ContinueParameters := False;
  end;
  Expect(P, tkRParen);
end;

procedure ParseCompound(var P: TParser);
var
  NodeId, PreviousParent: TAstNodeId;
begin
  NodeId := AstBeginNode(P, akCompoundStatement, PreviousParent);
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
  AstFinishNode(P, NodeId, PreviousParent);
end;

procedure ParseRoutine(var P: TParser; BodyAllowed: Boolean);
var
  IsFunction: Boolean;
  NodeId, PreviousParent: TAstNodeId;
begin
  if P.Failed then
    Exit;
  if P.Depth >= MaxParserDepth then
  begin
    SetFailure(P, peNestingLimit);
    Exit;
  end;
  Inc(P.Depth);

  NodeId := AstBeginNode(P, akRoutineDeclaration, PreviousParent);
  IsFunction := P.Current.Kind = tkFunction;
  if (P.Ast <> nil) and (NodeId <> KISTOCHKA_AST_NO_NODE) then
    P.Ast^.Nodes[NodeId].OperatorCode := Ord(P.Current.Kind);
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

  AstFinishNode(P, NodeId, PreviousParent);
  Dec(P.Depth);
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

procedure ParseFactor(var P: TParser); forward;

procedure ParseFactorBody(var P: TParser);
begin
  if P.Failed then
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
end;


procedure ParseFactor(var P: TParser);
begin
  if P.Failed then
    Exit;
  if P.Depth >= MaxParserDepth then
  begin
    SetFailure(P, peNestingLimit);
    Exit;
  end;
  Inc(P.Depth);
  ParseFactorBody(P);
  Dec(P.Depth);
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

procedure ParseExpressionGrammar(var P: TParser);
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

procedure ParseExpression(var P: TParser);
var
  RootId: TAstNodeId;
  ExpressionError: TExpressionError;
  ErrorCode: TParseErrorCode;
begin
  if P.Failed then
    Exit;

  if P.Ast = nil then
  begin
    ParseExpressionGrammar(P);
    Exit;
  end;

  if not ParseExpressionPrefixAst(P.Lexer, P.Current, P.Ast^,
    RootId, ExpressionError) then
  begin
    case ExpressionError.Code of
      epeLexical:
        ErrorCode := peLexical;
      epeNestingLimit:
        ErrorCode := peNestingLimit;
      epeAstFailure:
        ErrorCode := peAstFailure;
    else
      ErrorCode := peUnexpectedToken;
    end;
    SetFailure(P, ErrorCode);
    P.Error.Offset := ExpressionError.Offset;
    P.Error.Line := ExpressionError.Line;
    P.Error.Column := ExpressionError.Column;
    P.Error.TokenKind := ExpressionError.TokenKind;
    P.Error.LexError := ExpressionError.LexError;
    Exit;
  end;

  P.LastTokenEnd := P.Ast^.Nodes[RootId].EndOffset;

  if not AstExpressionIsInProfile(P.Ast^, RootId) then
  begin
    SetFailure(P, peForbiddenConstruct);
    Exit;
  end;

  if (P.AstParent = KISTOCHKA_AST_NO_NODE) or
     not AstAppendChild(P.Ast^, P.AstParent, RootId) then
    SetAstFailure(P);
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

procedure ParseStatementBody(var P: TParser);
var
  NodeId, PreviousParent: TAstNodeId;
  DirectionKind: TTokenKind;
begin
  if P.Failed then
    Exit;

  case P.Current.Kind of
    tkBegin:
      ParseCompound(P);

    tkIdentifier:
      begin
        NodeId := AstBeginNode(P, akAssignment, PreviousParent);
        ParseDesignator(P);
        if Accept(P, tkAssign) then
          ParseExpression(P)
        else
        begin
          if (P.Ast <> nil) and
             (NodeId <> KISTOCHKA_AST_NO_NODE) then
            P.Ast^.Nodes[NodeId].Kind := akCallExpression;
          if P.Current.Kind = tkLParen then
            ParseCallArguments(P);
        end;
        AstFinishNode(P, NodeId, PreviousParent);
      end;

    tkIf:
      begin
        NodeId := AstBeginNode(P, akIfStatement, PreviousParent);
        Advance(P);
        ParseExpression(P);
        Expect(P, tkThen);
        ParseStatement(P);
        if Accept(P, tkElse) then
          ParseStatement(P);
        AstFinishNode(P, NodeId, PreviousParent);
      end;

    tkWhile:
      begin
        NodeId := AstBeginNode(P, akWhileStatement, PreviousParent);
        Advance(P);
        ParseExpression(P);
        Expect(P, tkDo);
        ParseStatement(P);
        AstFinishNode(P, NodeId, PreviousParent);
      end;

    tkFor:
      begin
        NodeId := AstBeginNode(P, akForStatement, PreviousParent);
        Advance(P);
        ExpectIdentifier(P);
        Expect(P, tkAssign);
        ParseExpression(P);
        if (P.Current.Kind = tkTo) or (P.Current.Kind = tkDownto) then
        begin
          DirectionKind := P.Current.Kind;
          if (P.Ast <> nil) and
             (NodeId <> KISTOCHKA_AST_NO_NODE) then
            P.Ast^.Nodes[NodeId].OperatorCode := Ord(DirectionKind);
          Advance(P);
        end
        else
          SetFailure(P, peUnexpectedToken);
        ParseExpression(P);
        Expect(P, tkDo);
        ParseStatement(P);
        AstFinishNode(P, NodeId, PreviousParent);
      end;

    tkRepeat:
      begin
        NodeId := AstBeginNode(P, akRepeatStatement, PreviousParent);
        Advance(P);
        ParseStatementSequence(P, tkUntil);
        Expect(P, tkUntil);
        ParseExpression(P);
        AstFinishNode(P, NodeId, PreviousParent);
      end;

  else
    SetFailure(P, peExpectedStatement);
  end;
end;


procedure ParseStatement(var P: TParser);
begin
  if P.Failed then
    Exit;
  if P.Depth >= MaxParserDepth then
  begin
    SetFailure(P, peNestingLimit);
    Exit;
  end;
  Inc(P.Depth);
  ParseStatementBody(P);
  Dec(P.Depth);
end;

procedure ParseProgram(var P: TParser);
var
  NodeId, PreviousParent: TAstNodeId;
begin
  NodeId := AstBeginNode(P, akProgram, PreviousParent);
  Expect(P, tkProgram);
  ExpectIdentifier(P);
  Expect(P, tkSemicolon);
  ParseDeclarations(P, True);
  ParseCompound(P);
  Expect(P, tkDot);
  AstFinishNode(P, NodeId, PreviousParent);
end;

function ParseSource(Source: PChar; SourceLength: LongInt;
  var Error: TParseError): Boolean;
var
  P: TParser;
begin
  P.Failed := False;
  P.Depth := 0;
  P.Ast := nil;
  P.AstParent := KISTOCHKA_AST_NO_NODE;
  P.AstRoot := KISTOCHKA_AST_NO_NODE;
  P.LastTokenEnd := 0;
  P.SourceLength := SourceLength;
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


function ParseSourceWithAst(Source: PChar; SourceLength: LongInt;
  var Arena: TAstArena; out RootId: TAstNodeId;
  var Error: TParseError): Boolean;
var
  P: TParser;
begin
  RootId := KISTOCHKA_AST_NO_NODE;
  AstInit(Arena, SourceLength);

  P.Failed := False;
  P.Depth := 0;
  P.Ast := @Arena;
  P.AstParent := KISTOCHKA_AST_NO_NODE;
  P.AstRoot := KISTOCHKA_AST_NO_NODE;
  P.LastTokenEnd := 0;
  P.SourceLength := SourceLength;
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
  if Arena.Error <> aeNone then
    SetAstFailure(P);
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

  if not P.Failed and
     (P.AstParent <> KISTOCHKA_AST_NO_NODE) then
    SetAstFailure(P);
  if not P.Failed and
     (P.AstRoot = KISTOCHKA_AST_NO_NODE) then
    SetAstFailure(P);
  if not P.Failed and not AstValidate(Arena) then
    SetAstFailure(P);

  if P.Failed then
  begin
    { A failed parse must never publish a partial program tree. Keep the
      arena error code for AST-capacity/corruption diagnostics. }
    Arena.Count := 0;
    RootId := KISTOCHKA_AST_NO_NODE;
  end
  else
    RootId := P.AstRoot;

  Error := P.Error;
  Result := not P.Failed;
end;

end.
