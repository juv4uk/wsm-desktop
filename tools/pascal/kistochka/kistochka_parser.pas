{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Кісточка: fail-closed синтаксичний аналізатор strict Pascal nucleus.
  Парсер не будує машинний код і не додає семантику FPC. }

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

procedure ParseExpressionSyntax(var P: TParser);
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
  ParseExpressionSyntax(P);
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
  ParseDeclarations(P, True);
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
end;

end.
