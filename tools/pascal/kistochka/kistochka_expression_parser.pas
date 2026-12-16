{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Кісточка: expression parser, який будує справжнє AST.

  Парсер підтримує і standalone expression AST, і prefix-режим зі спільним
  курсором/ареною, який використовує повний parser програми.
}
unit kistochka_expression_parser;

{$mode objfpc}{$H-}{$J-}

interface

uses
  kistochka_lexer, kistochka_ast;

type
  TExpressionErrorCode = (
    epeNone,
    epeLexical,
    epeUnexpectedToken,
    epeTrailingInput,
    epeNestingLimit,
    epeAstFailure
  );

  TExpressionError = record
    Code: TExpressionErrorCode;
    LexError: TLexError;
    AstError: TAstError;
    TokenKind: TTokenKind;
    Offset: LongInt;
    Line: LongInt;
    Column: LongInt;
  end;

function ParseExpressionAst(Source: PChar; SourceLength: LongInt;
  var Arena: TAstArena; out Root: TAstNodeId;
  var Error: TExpressionError): Boolean;

function ParseExpressionPrefixAst(var Lexer: TLexer; var Current: TToken;
  var Arena: TAstArena; out Root: TAstNodeId;
  var Error: TExpressionError): Boolean;

implementation

type
  TExpressionParser = record
    Lexer: TLexer;
    Current: TToken;
    Arena: PAstArena;
    Error: TExpressionError;
    Failed: Boolean;
    Depth: LongInt;
  end;

function TokenEnd(const Token: TToken): LongInt;
begin
  Result := Token.Offset + Token.Length;
end;

procedure SetFailure(var P: TExpressionParser;
  Code: TExpressionErrorCode);
begin
  if P.Failed then
    Exit;

  P.Failed := True;
  P.Error.Code := Code;
  P.Error.LexError := P.Lexer.Error;
  P.Error.AstError := aeNone;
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

procedure SetAstFailure(var P: TExpressionParser);
begin
  if P.Failed then
    Exit;
  P.Failed := True;
  P.Error.Code := epeAstFailure;
  P.Error.LexError := P.Lexer.Error;
  P.Error.AstError := P.Arena^.Error;
  P.Error.TokenKind := P.Current.Kind;
  P.Error.Offset := P.Current.Offset;
  P.Error.Line := P.Current.Line;
  P.Error.Column := P.Current.Column;
end;

procedure Advance(var P: TExpressionParser);
begin
  if P.Failed then
    Exit;

  P.Current := LexerNext(P.Lexer);
  if P.Current.Kind = tkInvalid then
    SetFailure(P, epeLexical)
  else if P.Current.Kind = tkForbidden then
    SetFailure(P, epeUnexpectedToken);
end;

function NewNode(var P: TExpressionParser; Kind: TAstNodeKind;
  StartOffset, EndOffset: LongInt; Value: QWord;
  OperatorCode: LongInt): TAstNodeId;
begin
  Result := KISTOCHKA_AST_NO_NODE;
  if P.Failed then
    Exit;

  Result := AstNewNode(P.Arena^, Kind, StartOffset, EndOffset,
    Value, OperatorCode);
  if Result = KISTOCHKA_AST_NO_NODE then
    SetAstFailure(P);
end;

procedure AppendChild(var P: TExpressionParser; ParentId,
  ChildId: TAstNodeId);
begin
  if P.Failed then
    Exit;
  if (ParentId = KISTOCHKA_AST_NO_NODE) or
     (ChildId = KISTOCHKA_AST_NO_NODE) then
  begin
    SetAstFailure(P);
    Exit;
  end;
  if not AstAppendChild(P.Arena^, ParentId, ChildId) then
    SetAstFailure(P);
end;

function IsTermOperator(Kind: TTokenKind): Boolean;
begin
  Result := (Kind = tkStar) or (Kind = tkDiv) or
    (Kind = tkMod) or (Kind = tkAnd) or
    (Kind = tkShl) or (Kind = tkShr);
end;

function IsSimpleOperator(Kind: TTokenKind): Boolean;
begin
  Result := (Kind = tkPlus) or (Kind = tkMinus) or
    (Kind = tkOr) or (Kind = tkXor);
end;

function IsRelationalOperator(Kind: TTokenKind): Boolean;
begin
  Result := (Kind = tkEqual) or (Kind = tkNotEqual) or
    (Kind = tkLess) or (Kind = tkLessEqual) or
    (Kind = tkGreater) or (Kind = tkGreaterEqual);
end;

function ParseExpression(var P: TExpressionParser): TAstNodeId; forward;
function ParseFactor(var P: TExpressionParser): TAstNodeId; forward;
function ParseDesignator(var P: TExpressionParser): TAstNodeId; forward;
function ParseTermRest(var P: TExpressionParser;
  LeftId: TAstNodeId): TAstNodeId; forward;

function ParseCallSuffix(var P: TExpressionParser;
  Callee: TAstNodeId): TAstNodeId;
var
  OpenToken, CloseToken: TToken;
  ArgumentId: TAstNodeId;
begin
  Result := KISTOCHKA_AST_NO_NODE;
  if P.Failed then
    Exit;

  OpenToken := P.Current;
  if OpenToken.Kind <> tkLParen then
  begin
    SetFailure(P, epeUnexpectedToken);
    Exit;
  end;
  Advance(P);

  Result := NewNode(P, akCallExpression,
    P.Arena^.Nodes[Callee].StartOffset, TokenEnd(OpenToken), 0, 0);
  AppendChild(P, Result, Callee);
  if P.Failed then
    Exit;

  if P.Current.Kind <> tkRParen then
  begin
    ArgumentId := ParseExpression(P);
    if P.Failed then
      Exit;
    AppendChild(P, Result, ArgumentId);
    if P.Failed then
      Exit;

    while not P.Failed and (P.Current.Kind = tkComma) do
    begin
      Advance(P);
      ArgumentId := ParseExpression(P);
      if P.Failed then
        Exit;
      AppendChild(P, Result, ArgumentId);
      if P.Failed then
        Exit;
    end;
  end;

  if P.Failed then
    Exit;
  if P.Current.Kind <> tkRParen then
  begin
    SetFailure(P, epeUnexpectedToken);
    Exit;
  end;

  CloseToken := P.Current;
  P.Arena^.Nodes[Result].EndOffset := TokenEnd(CloseToken);
  Advance(P);
end;

function ParseDesignator(var P: TExpressionParser): TAstNodeId;
var
  NameToken, DotToken, OpenToken, CloseToken, CaretToken: TToken;
  BaseId, FieldId, IndexId, IndexNodeId: TAstNodeId;
begin
  Result := KISTOCHKA_AST_NO_NODE;
  if P.Failed then
    Exit;

  if P.Current.Kind <> tkIdentifier then
  begin
    SetFailure(P, epeUnexpectedToken);
    Exit;
  end;

  NameToken := P.Current;
  BaseId := NewNode(P, akIdentifier, NameToken.Offset,
    TokenEnd(NameToken), 0, 0);
  Advance(P);
  if P.Failed then
    Exit;

  while not P.Failed do
  begin
    case P.Current.Kind of
      tkDot:
        begin
          DotToken := P.Current;
          Advance(P);
          if P.Current.Kind <> tkIdentifier then
          begin
            SetFailure(P, epeUnexpectedToken);
            Exit;
          end;
          NameToken := P.Current;
          FieldId := NewNode(P, akIdentifier, NameToken.Offset,
            TokenEnd(NameToken), 0, 0);
          IndexNodeId := NewNode(P, akFieldExpression,
            P.Arena^.Nodes[BaseId].StartOffset,
            TokenEnd(NameToken), 0, 0);
          AppendChild(P, IndexNodeId, BaseId);
          AppendChild(P, IndexNodeId, FieldId);
          BaseId := IndexNodeId;
          Advance(P);
        end;

      tkLBracket:
        begin
          OpenToken := P.Current;
          Advance(P);
          IndexNodeId := NewNode(P, akIndexExpression,
            P.Arena^.Nodes[BaseId].StartOffset,
            TokenEnd(OpenToken), 0, 0);
          if P.Failed then
            Exit;
          AppendChild(P, IndexNodeId, BaseId);
          if P.Failed then
            Exit;

          if P.Current.Kind = tkRBracket then
          begin
            SetFailure(P, epeUnexpectedToken);
            Exit;
          end;

          IndexId := ParseExpression(P);
          AppendChild(P, IndexNodeId, IndexId);

          while not P.Failed and (P.Current.Kind = tkComma) do
          begin
            Advance(P);
            IndexId := ParseExpression(P);
            AppendChild(P, IndexNodeId, IndexId);
          end;

          if P.Current.Kind <> tkRBracket then
          begin
            SetFailure(P, epeUnexpectedToken);
            Exit;
          end;
          CloseToken := P.Current;
          P.Arena^.Nodes[IndexNodeId].EndOffset := TokenEnd(CloseToken);
          Advance(P);
          BaseId := IndexNodeId;
        end;

      tkCaret:
        begin
          CaretToken := P.Current;
          Advance(P);
          IndexNodeId := NewNode(P, akDereferenceExpression,
            P.Arena^.Nodes[BaseId].StartOffset,
            TokenEnd(CaretToken), 0, Ord(CaretToken.Kind));
          AppendChild(P, IndexNodeId, BaseId);
          BaseId := IndexNodeId;
        end;

    else
      Break;
    end;
  end;

  Result := BaseId;
end;

function ParseFactorBody(var P: TExpressionParser): TAstNodeId;
var
  Token, OpenToken: TToken;
  ChildId: TAstNodeId;
  NodeKind: TAstNodeKind;
  NodeValue: QWord;
begin
  Result := KISTOCHKA_AST_NO_NODE;
  if P.Failed then
    Exit;

  Token := P.Current;
  case Token.Kind of
    tkNot:
      begin
        Advance(P);
        ChildId := ParseFactor(P);
        if P.Failed then
          Exit;
        Result := NewNode(P, akUnaryExpression, Token.Offset,
          P.Arena^.Nodes[ChildId].EndOffset, 0, Ord(Token.Kind));
        AppendChild(P, Result, ChildId);
      end;

    tkAt:
      begin
        Advance(P);
        ChildId := ParseDesignator(P);
        if P.Failed then
          Exit;
        if P.Current.Kind = tkLParen then
          ChildId := ParseCallSuffix(P, ChildId);
        if P.Failed then
          Exit;
        Result := NewNode(P, akUnaryExpression, Token.Offset,
          P.Arena^.Nodes[ChildId].EndOffset, 0, Ord(Token.Kind));
        AppendChild(P, Result, ChildId);
      end;

    tkIdentifier:
      begin
        Result := ParseDesignator(P);
        if P.Failed then
          Exit;
        if P.Current.Kind = tkLParen then
          Result := ParseCallSuffix(P, Result);
      end;

    tkInteger:
      begin
        Result := NewNode(P, akIntegerLiteral, Token.Offset,
          TokenEnd(Token), Token.NumberValue, 0);
        Advance(P);
      end;

    tkCharacter:
      begin
        Result := NewNode(P, akCharacterLiteral, Token.Offset,
          TokenEnd(Token), Token.NumberValue, 0);
        Advance(P);
      end;

    tkTrue, tkFalse:
      begin
        NodeKind := akBooleanLiteral;
        if Token.Kind = tkTrue then
          NodeValue := 1
        else
          NodeValue := 0;
        Result := NewNode(P, NodeKind, Token.Offset,
          TokenEnd(Token), NodeValue, 0);
        Advance(P);
      end;

    tkNil:
      begin
        Result := NewNode(P, akNilLiteral, Token.Offset,
          TokenEnd(Token), 0, 0);
        Advance(P);
      end;

    tkLParen:
      begin
        OpenToken := P.Current;
        Advance(P);
        Result := ParseExpression(P);
        if P.Failed then
          Exit;
        if P.Current.Kind <> tkRParen then
        begin
          SetFailure(P, epeUnexpectedToken);
          Exit;
        end;
        Token := P.Current;
        P.Arena^.Nodes[Result].StartOffset := OpenToken.Offset;
        P.Arena^.Nodes[Result].EndOffset := TokenEnd(Token);
        Advance(P);
      end;

  else
    SetFailure(P, epeUnexpectedToken);
  end;
end;

function ParseFactor(var P: TExpressionParser): TAstNodeId;
const
  MaxExpressionDepth = 128;
begin
  Result := KISTOCHKA_AST_NO_NODE;
  if P.Failed then
    Exit;
  if P.Depth >= MaxExpressionDepth then
  begin
    SetFailure(P, epeNestingLimit);
    Exit;
  end;
  Inc(P.Depth);
  Result := ParseFactorBody(P);
  Dec(P.Depth);
end;

function ParseTermRest(var P: TExpressionParser;
  LeftId: TAstNodeId): TAstNodeId;
var
  RightId, ParentId: TAstNodeId;
  OperatorToken: TToken;
begin
  Result := KISTOCHKA_AST_NO_NODE;
  if P.Failed then
    Exit;

  while not P.Failed and IsTermOperator(P.Current.Kind) do
  begin
    OperatorToken := P.Current;
    Advance(P);
    RightId := ParseFactor(P);
    if P.Failed then
      Exit;
    ParentId := NewNode(P, akBinaryExpression,
      P.Arena^.Nodes[LeftId].StartOffset,
      P.Arena^.Nodes[RightId].EndOffset, 0, Ord(OperatorToken.Kind));
    AppendChild(P, ParentId, LeftId);
    AppendChild(P, ParentId, RightId);
    LeftId := ParentId;
  end;
  Result := LeftId;
end;

function ParseTerm(var P: TExpressionParser): TAstNodeId;
var
  LeftId: TAstNodeId;
begin
  Result := KISTOCHKA_AST_NO_NODE;
  if P.Failed then
    Exit;

  LeftId := ParseFactor(P);
  if P.Failed then
    Exit;
  Result := ParseTermRest(P, LeftId);
end;

function ParseSimpleExpression(var P: TExpressionParser): TAstNodeId;
var
  LeftId, RightId, ParentId: TAstNodeId;
  OperatorToken: TToken;
  HasUnary: Boolean;
begin
  Result := KISTOCHKA_AST_NO_NODE;
  if P.Failed then
    Exit;

  HasUnary := (P.Current.Kind = tkPlus) or (P.Current.Kind = tkMinus);
  if HasUnary then
    OperatorToken := P.Current;
  if HasUnary then
    Advance(P);

  if HasUnary then
  begin
    LeftId := ParseFactor(P);
    if P.Failed then
      Exit;
    ParentId := NewNode(P, akUnaryExpression,
      OperatorToken.Offset, P.Arena^.Nodes[LeftId].EndOffset,
      0, Ord(OperatorToken.Kind));
    AppendChild(P, ParentId, LeftId);
    if P.Failed then
      Exit;
    LeftId := ParseTermRest(P, ParentId);
  end
  else
    LeftId := ParseTerm(P);
  if P.Failed then
    Exit;

  while not P.Failed and IsSimpleOperator(P.Current.Kind) do
  begin
    OperatorToken := P.Current;
    Advance(P);
    RightId := ParseTerm(P);
    if P.Failed then
      Exit;
    ParentId := NewNode(P, akBinaryExpression,
      P.Arena^.Nodes[LeftId].StartOffset,
      P.Arena^.Nodes[RightId].EndOffset, 0, Ord(OperatorToken.Kind));
    AppendChild(P, ParentId, LeftId);
    AppendChild(P, ParentId, RightId);
    LeftId := ParentId;
  end;
  Result := LeftId;
end;

function ParseExpression(var P: TExpressionParser): TAstNodeId;
var
  LeftId, RightId, ParentId: TAstNodeId;
  OperatorToken: TToken;
begin
  Result := KISTOCHKA_AST_NO_NODE;
  if P.Failed then
    Exit;

  LeftId := ParseSimpleExpression(P);
  if P.Failed then
    Exit;
  if IsRelationalOperator(P.Current.Kind) then
  begin
    OperatorToken := P.Current;
    Advance(P);
    RightId := ParseSimpleExpression(P);
    if P.Failed then
      Exit;
    ParentId := NewNode(P, akBinaryExpression,
      P.Arena^.Nodes[LeftId].StartOffset,
      P.Arena^.Nodes[RightId].EndOffset, 0, Ord(OperatorToken.Kind));
    AppendChild(P, ParentId, LeftId);
    AppendChild(P, ParentId, RightId);
    LeftId := ParentId;
  end;
  Result := LeftId;
end;

function ParseExpressionAst(Source: PChar; SourceLength: LongInt;
  var Arena: TAstArena; out Root: TAstNodeId;
  var Error: TExpressionError): Boolean;
var
  P: TExpressionParser;
begin
  Root := KISTOCHKA_AST_NO_NODE;
  Error.Code := epeNone;
  Error.LexError := leNone;
  Error.AstError := aeNone;
  Error.TokenKind := tkEof;
  Error.Offset := 0;
  Error.Line := 1;
  Error.Column := 1;

  AstInit(Arena, SourceLength);
  P.Failed := False;
  P.Depth := 0;
  P.Arena := @Arena;
  P.Error := Error;
  LexerInit(P.Lexer, Source, SourceLength);
  P.Current.Kind := tkInvalid;
  P.Current.Offset := 0;
  P.Current.Length := 0;
  P.Current.Line := 1;
  P.Current.Column := 1;
  P.Current.NumberValue := 0;

  Advance(P);
  if not P.Failed then
    Root := ParseExpression(P);

  if not P.Failed and (P.Current.Kind <> tkEof) then
    SetFailure(P, epeTrailingInput);

  if not P.Failed and (Arena.Error <> aeNone) then
    SetAstFailure(P);

  if not P.Failed and not AstValidate(Arena) then
    SetAstFailure(P);

  Error := P.Error;
  Result := not P.Failed;
end;


{ Parse an expression from an existing token cursor and append its nodes to
  an existing arena. The next non-expression token is returned in Current;
  Lexer is left immediately after that token, so the enclosing parser can
  continue without re-lexing or losing lookahead. }
function ParseExpressionPrefixAst(var Lexer: TLexer; var Current: TToken;
  var Arena: TAstArena; out Root: TAstNodeId;
  var Error: TExpressionError): Boolean;
var
  P: TExpressionParser;
begin
  Root := KISTOCHKA_AST_NO_NODE;
  Error.Code := epeNone;
  Error.LexError := leNone;
  Error.AstError := aeNone;
  Error.TokenKind := Current.Kind;
  Error.Offset := Current.Offset;
  Error.Line := Current.Line;
  Error.Column := Current.Column;

  P.Failed := False;
  P.Depth := 0;
  P.Arena := @Arena;
  P.Error := Error;
  P.Lexer := Lexer;
  P.Current := Current;

  if Arena.Error <> aeNone then
    SetAstFailure(P)
  else
    Root := ParseExpression(P);

  if not P.Failed and (Arena.Error <> aeNone) then
    SetAstFailure(P);
  if not P.Failed and (Root = KISTOCHKA_AST_NO_NODE) then
    SetFailure(P, epeUnexpectedToken);

  if not P.Failed and not AstValidate(Arena) then
    SetAstFailure(P);

  Lexer := P.Lexer;
  Current := P.Current;
  Error := P.Error;
  Result := not P.Failed;
end;

end.
