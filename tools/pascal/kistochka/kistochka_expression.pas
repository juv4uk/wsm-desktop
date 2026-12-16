{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Кісточка: окремий виразний parser, який будує AST, а не лише валідує токени. }
unit kistochka_expression;

{$mode objfpc}{$H-}{$J-}

interface

uses
  kistochka_lexer, kistochka_ast;

type
  TExpressionErrorCode = (
    eeNone,
    eeLexical,
    eeUnexpectedToken,
    eeNestingLimit,
    eeAstFailure
  );

  TExpressionError = record
    Code: TExpressionErrorCode;
    LexError: TLexError;
    TokenKind: TTokenKind;
    Offset: LongInt;
    Line: LongInt;
    Column: LongInt;
  end;

function ParseExpressionIntoArena(Source: PChar; SourceLength,
  SourceOffset: LongInt; var Arena: TAstArena; var Root: TAstNodeId;
  var Error: TExpressionError): Boolean;

function ParseExpressionSource(Source: PChar; SourceLength: LongInt;
  var Arena: TAstArena; var Root: TAstNodeId;
  var Error: TExpressionError): Boolean;

implementation

const
  MaxExpressionNesting = 128;

type
  TExpressionParser = record
    Lexer: TLexer;
    Current: TToken;
    Error: TExpressionError;
    Failed: Boolean;
    NestingDepth: LongInt;
    BaseOffset: LongInt;
  end;

procedure SetFailure(var P: TExpressionParser; Code: TExpressionErrorCode);
begin
  if P.Failed then
    Exit;
  P.Failed := True;
  P.Error.Code := Code;
  P.Error.LexError := P.Lexer.Error;
  P.Error.TokenKind := P.Current.Kind;
  P.Error.Offset := P.Current.Offset + P.BaseOffset;
  P.Error.Line := P.Current.Line;
  P.Error.Column := P.Current.Column;
  if P.Lexer.Error <> leNone then
  begin
    P.Error.Offset := P.Lexer.ErrorOffset + P.BaseOffset;
    P.Error.Line := P.Lexer.ErrorLine;
    P.Error.Column := P.Lexer.ErrorColumn;
  end;
end;

function EnterNesting(var P: TExpressionParser): Boolean;
begin
  Result := False;
  if P.Failed then
    Exit;
  if P.NestingDepth >= MaxExpressionNesting then
  begin
    SetFailure(P, eeNestingLimit);
    Exit;
  end;
  Inc(P.NestingDepth);
  Result := True;
end;

procedure LeaveNesting(var P: TExpressionParser);
begin
  if P.NestingDepth > 0 then
    Dec(P.NestingDepth);
end;

procedure Advance(var P: TExpressionParser);
begin
  if P.Failed then
    Exit;
  P.Current := LexerNext(P.Lexer);
  if P.Current.Kind = tkInvalid then
    SetFailure(P, eeLexical);
end;

function Accept(var P: TExpressionParser; Kind: TTokenKind): Boolean;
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

procedure Expect(var P: TExpressionParser; Kind: TTokenKind);
begin
  if P.Failed then
    Exit;
  if not Accept(P, Kind) then
    SetFailure(P, eeUnexpectedToken);
end;

function NewNode(var P: TExpressionParser; var Arena: TAstArena;
  Kind: TAstNodeKind; StartOffset, EndOffset: LongInt;
  Value: QWord; OperatorCode: LongInt): TAstNodeId;
begin
  Result := KISTOCHKA_AST_NO_NODE;
  if P.Failed then
    Exit;
  Result := AstNewNode(Arena, Kind, StartOffset, EndOffset, Value, OperatorCode);
  if Result = KISTOCHKA_AST_NO_NODE then
    SetFailure(P, eeAstFailure);
end;

procedure AddChild(var P: TExpressionParser; var Arena: TAstArena;
  ParentId, ChildId: TAstNodeId);
begin
  if P.Failed then
    Exit;
  if not AstAppendChild(Arena, ParentId, ChildId) then
    SetFailure(P, eeAstFailure);
end;

function LeafKind(Kind: TTokenKind): TAstNodeKind;
begin
  case Kind of
    tkInteger: Result := akIntegerLiteral;
    tkCharacter: Result := akCharacterLiteral;
    tkTrue, tkFalse: Result := akBooleanLiteral;
  else
    Result := akIdentifier;
  end;
end;

function MakeLeaf(var P: TExpressionParser; var Arena: TAstArena;
  const Token: TToken): TAstNodeId;
var
  Value: QWord;
begin
  Value := Token.NumberValue;
  if Token.Kind = tkTrue then
    Value := 1
  else if Token.Kind = tkFalse then
    Value := 0;
  Result := NewNode(P, Arena, LeafKind(Token.Kind),
    Token.Offset + P.BaseOffset,
    Token.Offset + Token.Length + P.BaseOffset, Value, 0);
end;

function MakeUnary(var P: TExpressionParser; var Arena: TAstArena;
  OperatorToken: TToken; ChildId: TAstNodeId): TAstNodeId;
begin
  Result := NewNode(P, Arena, akUnaryExpression,
    OperatorToken.Offset + P.BaseOffset,
    Arena.Nodes[ChildId].EndOffset, 0, Ord(OperatorToken.Kind));
  AddChild(P, Arena, Result, ChildId);
end;

function MakeBinary(var P: TExpressionParser; var Arena: TAstArena;
  OperatorToken: TToken; LeftId, RightId: TAstNodeId): TAstNodeId;
begin
  Result := NewNode(P, Arena, akBinaryExpression,
    Arena.Nodes[LeftId].StartOffset, Arena.Nodes[RightId].EndOffset,
    0, Ord(OperatorToken.Kind));
  AddChild(P, Arena, Result, LeftId);
  AddChild(P, Arena, Result, RightId);
end;

procedure ParseExpr(var P: TExpressionParser; var Arena: TAstArena;
  var NodeId: TAstNodeId); forward;
procedure ParseSimple(var P: TExpressionParser; var Arena: TAstArena;
  var NodeId: TAstNodeId); forward;
procedure ParseTerm(var P: TExpressionParser; var Arena: TAstArena;
  var NodeId: TAstNodeId); forward;
procedure ParseFactor(var P: TExpressionParser; var Arena: TAstArena;
  var NodeId: TAstNodeId); forward;

procedure ParseCall(var P: TExpressionParser; var Arena: TAstArena;
  CalleeId: TAstNodeId; StartOffset: LongInt; var NodeId: TAstNodeId);
var
  ArgumentId, CallId: TAstNodeId;
  ClosingOffset: LongInt;
begin
  CallId := NewNode(P, Arena, akCallExpression,
    StartOffset + P.BaseOffset, Arena.SourceLength, 0, 0);
  NodeId := CallId;
  AddChild(P, Arena, CallId, CalleeId);
  Expect(P, tkLParen);
  if not P.Failed and (P.Current.Kind <> tkRParen) then
  begin
    repeat
      ParseExpr(P, Arena, ArgumentId);
      AddChild(P, Arena, CallId, ArgumentId);
    until P.Failed or not Accept(P, tkComma);
  end;
  ClosingOffset := P.Current.Offset + P.Current.Length + P.BaseOffset;
  Expect(P, tkRParen);
  if not P.Failed then
    Arena.Nodes[CallId].EndOffset := ClosingOffset;
end;

procedure ParseFactor(var P: TExpressionParser; var Arena: TAstArena;
  var NodeId: TAstNodeId);
var
  Token: TToken;
  ChildId, CalleeId: TAstNodeId;
begin
  NodeId := KISTOCHKA_AST_NO_NODE;
  if P.Failed or not EnterNesting(P) then
    Exit;

  Token := P.Current;
  case P.Current.Kind of
    tkNot:
      begin
        Advance(P);
        ParseFactor(P, Arena, ChildId);
        if not P.Failed then
          NodeId := MakeUnary(P, Arena, Token, ChildId);
      end;

    tkIdentifier:
      begin
        Advance(P);
        CalleeId := MakeLeaf(P, Arena, Token);
        if not P.Failed then
        begin
          if P.Current.Kind = tkLParen then
            ParseCall(P, Arena, CalleeId, Token.Offset, NodeId)
          else
            NodeId := CalleeId;
        end;
      end;

    tkInteger, tkCharacter, tkTrue, tkFalse:
      begin
        Advance(P);
        NodeId := MakeLeaf(P, Arena, Token);
      end;

    tkLParen:
      begin
        Advance(P);
        ParseExpr(P, Arena, NodeId);
        Expect(P, tkRParen);
      end;
  else
    SetFailure(P, eeUnexpectedToken);
  end;

  LeaveNesting(P);
end;

function IsTermOperator(Kind: TTokenKind): Boolean;
begin
  Result := (Kind = tkStar) or (Kind = tkDiv) or (Kind = tkMod) or
    (Kind = tkAnd) or (Kind = tkShl) or (Kind = tkShr);
end;

function IsSimpleOperator(Kind: TTokenKind): Boolean;
begin
  Result := (Kind = tkPlus) or (Kind = tkMinus) or
    (Kind = tkOr) or (Kind = tkXor);
end;

function IsRelationOperator(Kind: TTokenKind): Boolean;
begin
  Result := (Kind = tkEqual) or (Kind = tkNotEqual) or
    (Kind = tkLess) or (Kind = tkLessEqual) or
    (Kind = tkGreater) or (Kind = tkGreaterEqual);
end;

procedure ParseTerm(var P: TExpressionParser; var Arena: TAstArena;
  var NodeId: TAstNodeId);
var
  RightId: TAstNodeId;
  OperatorToken: TToken;
begin
  ParseFactor(P, Arena, NodeId);
  while not P.Failed and IsTermOperator(P.Current.Kind) do
  begin
    OperatorToken := P.Current;
    Advance(P);
    ParseFactor(P, Arena, RightId);
    if not P.Failed then
      NodeId := MakeBinary(P, Arena, OperatorToken, NodeId, RightId);
  end;
end;

procedure ParseSimple(var P: TExpressionParser; var Arena: TAstArena;
  var NodeId: TAstNodeId);
var
  RightId: TAstNodeId;
  OperatorToken: TToken;
  HasUnary: Boolean;
begin
  HasUnary := (P.Current.Kind = tkPlus) or (P.Current.Kind = tkMinus);
  OperatorToken := P.Current;
  if HasUnary then
    Advance(P);
  ParseTerm(P, Arena, NodeId);
  if not P.Failed and HasUnary then
    NodeId := MakeUnary(P, Arena, OperatorToken, NodeId);

  while not P.Failed and IsSimpleOperator(P.Current.Kind) do
  begin
    OperatorToken := P.Current;
    Advance(P);
    ParseTerm(P, Arena, RightId);
    if not P.Failed then
      NodeId := MakeBinary(P, Arena, OperatorToken, NodeId, RightId);
  end;
end;

procedure ParseExpr(var P: TExpressionParser; var Arena: TAstArena;
  var NodeId: TAstNodeId);
var
  RightId: TAstNodeId;
  OperatorToken: TToken;
begin
  ParseSimple(P, Arena, NodeId);
  if not P.Failed and IsRelationOperator(P.Current.Kind) then
  begin
    OperatorToken := P.Current;
    Advance(P);
    ParseSimple(P, Arena, RightId);
    if not P.Failed then
      NodeId := MakeBinary(P, Arena, OperatorToken, NodeId, RightId);
  end;
end;

procedure RollbackNewNodes(var Arena: TAstArena; FirstNewNode: LongInt;
  OriginalError: TAstError);
var
  I: LongInt;
begin
  for I := FirstNewNode to Arena.Count - 1 do
  begin
    Arena.Nodes[I].Kind := akEmptyStatement;
    Arena.Nodes[I].StartOffset := 0;
    Arena.Nodes[I].EndOffset := 0;
    Arena.Nodes[I].Parent := KISTOCHKA_AST_NO_NODE;
    Arena.Nodes[I].FirstChild := KISTOCHKA_AST_NO_NODE;
    Arena.Nodes[I].LastChild := KISTOCHKA_AST_NO_NODE;
    Arena.Nodes[I].NextSibling := KISTOCHKA_AST_NO_NODE;
    Arena.Nodes[I].Value := 0;
    Arena.Nodes[I].OperatorCode := 0;
  end;
  Arena.Count := FirstNewNode;
  Arena.Error := OriginalError;
end;

function ParseExpressionIntoArena(Source: PChar; SourceLength,
  SourceOffset: LongInt; var Arena: TAstArena; var Root: TAstNodeId;
  var Error: TExpressionError): Boolean;
var
  P: TExpressionParser;
  InitialCount: LongInt;
  InitialError: TAstError;
  InvalidInput: Boolean;
begin
  Root := KISTOCHKA_AST_NO_NODE;
  InitialCount := Arena.Count;
  InitialError := Arena.Error;

  P.Failed := False;
  P.NestingDepth := 0;
  P.BaseOffset := SourceOffset;
  P.Error.Code := eeNone;
  P.Error.LexError := leNone;
  P.Error.TokenKind := tkEof;
  P.Error.Offset := SourceOffset;
  P.Error.Line := 1;
  P.Error.Column := 1;

  InvalidInput := (InitialError <> aeNone) or
    (InitialCount < 0) or (InitialCount > KISTOCHKA_AST_MAX_NODES) or
    (Arena.SourceLength < 0) or (SourceOffset < 0) or
    (SourceLength < 0) or ((Source = nil) and (SourceLength > 0));
  if not InvalidInput then
    InvalidInput := (SourceOffset > Arena.SourceLength) or
      (SourceLength > Arena.SourceLength - SourceOffset);

  if InvalidInput then
  begin
    P.Failed := True;
    P.Error.Code := eeAstFailure;
  end;

  if not P.Failed then
    LexerInit(P.Lexer, Source, SourceLength);
  P.Current.Kind := tkInvalid;
  P.Current.Offset := 0;
  P.Current.Length := 0;
  P.Current.Line := 1;
  P.Current.Column := 1;
  P.Current.NumberValue := 0;
  if not P.Failed then
    Advance(P);

  if not P.Failed then
    ParseExpr(P, Arena, Root);

  if not P.Failed and (P.Current.Kind <> tkEof) then
    SetFailure(P, eeUnexpectedToken);

  if P.Failed then
  begin
    Root := KISTOCHKA_AST_NO_NODE;
    RollbackNewNodes(Arena, InitialCount, InitialError);
  end;
  Error := P.Error;
  Result := not P.Failed;
end;

function ParseExpressionSource(Source: PChar; SourceLength: LongInt;
  var Arena: TAstArena; var Root: TAstNodeId;
  var Error: TExpressionError): Boolean;
begin
  AstInit(Arena, SourceLength);
  Result := ParseExpressionIntoArena(Source, SourceLength, 0,
    Arena, Root, Error);
  if Result and not AstValidate(Arena) then
  begin
    Root := KISTOCHKA_AST_NO_NODE;
    Error.Code := eeAstFailure;
    Result := False;
  end;
end;

end.
