{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  ë¦ÓÔÏÞËÁ: expression parser, ÑËÉÊ ÂÕÄÕ¤ ÓÐÒÁ×ÖÎ¤ AST.

  ãÅ ÏËÒÅÍÉÊ ÚÁ×ÅÒÛÅÎÉÊ ÅÔÁÐ: ÏÄÉÎ expression -> ÏÄÎÅ AST-ÄÅÒÅ×Ï.
  ðÏ×ÎÉÊ parser ÐÒÏÇÒÁÍÉ ÐÏËÉ ÌÉÛÁ¤ÔØÓÑ ×ÁÌ¦ÄÁÔÏÒÏÍ ÇÒÁÍÁÔÉËÉ.
}
unit kistochka_expression_parser;

{$mode fpc}{$H-}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

interface

uses
  kistochka_lexer, kistochka_ast;

type
  TExpressionErrorCode = (
    epeNone,
    epeLexical,
    epeUnexpectedToken,
    epeTrailingInput,
    epeAstFailure,
    epeNestingLimit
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
  var Arena: TAstArena; var Root: TAstNodeId;
  var Error: TExpressionError): Boolean;

{ äÏÄÁ¤ ×ÉÒÁÚ ÄÏ ×ÖÅ ÎÁÑ×ÎÏ§ ÁÒÅÎÉ ÑË ÄÉÔÉÎÕ ParentId.
  BaseOffset ÐÅÒÅ×ÏÄÉÔØ ÌÏËÁÌØÎ¦ ÍÅÖ¦ ÚÒ¦ÚÕ Õ ÍÅÖ¦ ÐÏ×ÎÏÇÏ ÆÁÊÌÁ.
  áÒÅÎÕ ¦Î¦Ã¦ÁÌ¦ÚÕ¤ ×ÉËÌÉËÁÞ ¦ ÐÅÒÅ×¦ÒÑ¤ §§ Ã¦Ì¦ÓÎ¦ÓÔØ Ð¦ÓÌÑ ÚÁ×ÅÒÛÅÎÎÑ. }
function ParseExpressionAstInto(Source: PChar; SourceLength: LongInt;
  var Arena: TAstArena; ParentId: TAstNodeId; BaseOffset: LongInt;
  var Root: TAstNodeId; var Error: TExpressionError): Boolean;

implementation

type
  TExpressionParser = record
    Lexer: TLexer;
    Current: TToken;
    Arena: PAstArena;
    Error: TExpressionError;
    Failed: Boolean;
    BaseOffset: LongInt;
    Depth: LongInt;
  end;

function TokenEnd(const Token: TToken): LongInt;
begin
  TokenEnd := Token.Offset + Token.Length;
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

procedure SetAstFailure(var P: TExpressionParser);
begin
  if P.Failed then
    Exit;
  P.Failed := True;
  P.Error.Code := epeAstFailure;
  P.Error.LexError := P.Lexer.Error;
  P.Error.AstError := P.Arena^.Error;
  if P.Error.AstError = aeNone then
    P.Error.AstError := aeCorruptTree;
  P.Error.TokenKind := P.Current.Kind;
  P.Error.Offset := P.Current.Offset + P.BaseOffset;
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
  NewNode := KISTOCHKA_AST_NO_NODE;
  if P.Failed then
    Exit;

  NewNode := AstNewNode(P.Arena^, Kind, StartOffset + P.BaseOffset,
    EndOffset + P.BaseOffset, Value, OperatorCode);
  if NewNode = KISTOCHKA_AST_NO_NODE then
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
  IsTermOperator := (Kind = tkStar) or (Kind = tkDiv) or
    (Kind = tkMod) or (Kind = tkAnd) or
    (Kind = tkShl) or (Kind = tkShr);
end;

function IsSimpleOperator(Kind: TTokenKind): Boolean;
begin
  IsSimpleOperator := (Kind = tkPlus) or (Kind = tkMinus) or
    (Kind = tkOr) or (Kind = tkXor);
end;

function IsRelationalOperator(Kind: TTokenKind): Boolean;
begin
  IsRelationalOperator := (Kind = tkEqual) or (Kind = tkNotEqual) or
    (Kind = tkLess) or (Kind = tkLessEqual) or
    (Kind = tkGreater) or (Kind = tkGreaterEqual);
end;

function ParseExpression(var P: TExpressionParser): TAstNodeId; forward;
function ParseFactor(var P: TExpressionParser): TAstNodeId; forward;
function ParseSetLiteral(var P: TExpressionParser): TAstNodeId; forward;
function ParseDesignator(var P: TExpressionParser): TAstNodeId; forward;
function ParseSelectorsFrom(var P: TExpressionParser; Base: TAstNodeId): TAstNodeId; forward;
function ParseTermRest(var P: TExpressionParser;
  LeftId: TAstNodeId): TAstNodeId; forward;

function ParseCallSuffix(var P: TExpressionParser;
  Callee: TAstNodeId): TAstNodeId;
var
  OpenToken, CloseToken: TToken;
  ArgumentId: TAstNodeId;
begin
  ParseCallSuffix := KISTOCHKA_AST_NO_NODE;
  if P.Failed then
    Exit;

  OpenToken := P.Current;
  if OpenToken.Kind <> tkLParen then
  begin
    SetFailure(P, epeUnexpectedToken);
    Exit;
  end;
  Advance(P);

  ParseCallSuffix := NewNode(P, akCallExpression,
    P.Arena^.Nodes[Callee].StartOffset - P.BaseOffset, TokenEnd(OpenToken), 0, 0);
  AppendChild(P, ParseCallSuffix, Callee);

  if P.Current.Kind <> tkRParen then
  begin
    ArgumentId := ParseExpression(P);
    AppendChild(P, ParseCallSuffix, ArgumentId);

    while not P.Failed and (P.Current.Kind = tkComma) do
    begin
      Advance(P);
      ArgumentId := ParseExpression(P);
      AppendChild(P, ParseCallSuffix, ArgumentId);
    end;
  end;

  if P.Current.Kind <> tkRParen then
  begin
    SetFailure(P, epeUnexpectedToken);
    Exit;
  end;

  CloseToken := P.Current;
  P.Arena^.Nodes[ParseCallSuffix].EndOffset := TokenEnd(CloseToken) + P.BaseOffset;
  Advance(P);
end;

function ParseDesignator(var P: TExpressionParser): TAstNodeId;
var
  { ô¦ÌÏ ÂÕÄÕ¤ ÌÉÛÅ ¦Í'Ñ Ê ÂÁÚÕ: ÒÅÛÔÕ ÓÅÌÅËÔÏÒ¦× ÒÏÚÂÉÒÁ¤
    ParseSelectorsFrom, ÔÏÖ ÚÁÊ×ÉÈ ¦ÍÅÎ ÔÕÔ ÎÅ ÔÒÉÍÁ¤ÍÏ. }
  NameToken: TToken;
  BaseId: TAstNodeId;
begin
  ParseDesignator := KISTOCHKA_AST_NO_NODE;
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
  ParseDesignator := ParseSelectorsFrom(P, BaseId);
end;

{ óÅÌÅËÔÏÒÉ .ÐÏÌÅ, [¦ÎÄÅËÓ], ^ Ð¦ÓÌÑ ×ÖÅ ÒÏÚ¦ÂÒÁÎÏ§ ÂÁÚÉ. }
function ParseSelectorsFrom(var P: TExpressionParser; Base: TAstNodeId): TAstNodeId;
var
  NameToken, OpenToken, CloseToken, CaretToken: TToken;
  BaseId, FieldId, IndexId, IndexNodeId: TAstNodeId;
begin
  ParseSelectorsFrom := KISTOCHKA_AST_NO_NODE;
  if P.Failed then
    Exit;
  BaseId := Base;

  while not P.Failed do
  begin
    case P.Current.Kind of
      tkDot:
        begin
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
            P.Arena^.Nodes[BaseId].StartOffset - P.BaseOffset,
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
            P.Arena^.Nodes[BaseId].StartOffset - P.BaseOffset,
            TokenEnd(OpenToken), 0, 0);
          AppendChild(P, IndexNodeId, BaseId);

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
          P.Arena^.Nodes[IndexNodeId].EndOffset := TokenEnd(CloseToken) + P.BaseOffset;
          Advance(P);
          BaseId := IndexNodeId;
        end;

      tkCaret:
        begin
          CaretToken := P.Current;
          Advance(P);
          IndexNodeId := NewNode(P, akDereferenceExpression,
            P.Arena^.Nodes[BaseId].StartOffset - P.BaseOffset,
            TokenEnd(CaretToken), 0, Ord(CaretToken.Kind));
          AppendChild(P, IndexNodeId, BaseId);
          BaseId := IndexNodeId;
        end;

    else
      Break;
    end;
  end;

  ParseSelectorsFrom := BaseId;
end;

{ òÏÚ¦ÍÅÎÕ×ÁÎÎÑ ÒÅÚÕÌØÔÁÔÕ ×ÉËÌÉËÕ ÞÉ ÐÒÉ×ÅÄÅÎÎÑ: PByte(X)^. }
function ParseDerefSuffix(var P: TExpressionParser; Base: TAstNodeId): TAstNodeId;
var
  CaretToken: TToken;
  NodeId: TAstNodeId;
begin
  ParseDerefSuffix := Base;
  while not P.Failed and (P.Current.Kind = tkCaret) do
  begin
    CaretToken := P.Current;
    Advance(P);
    NodeId := NewNode(P, akDereferenceExpression,
      P.Arena^.Nodes[ParseDerefSuffix].StartOffset - P.BaseOffset,
      TokenEnd(CaretToken), 0, Ord(CaretToken.Kind));
    AppendChild(P, NodeId, ParseDerefSuffix);
    ParseDerefSuffix := NodeId;
  end;
  { PHw(X)^.ðÏÌÅ, PByte(X)[I]: Ð¦ÓÌÑ ÒÏÚ¦ÍÅÎÕ×ÁÎÎÑ ÓÅÌÅËÔÏÒÉ ÔÒÉ×ÁÀÔØ. }
  if (not P.Failed) and ((P.Current.Kind = tkDot) or
     (P.Current.Kind = tkLBracket)) then
    ParseDerefSuffix := ParseSelectorsFrom(P, ParseDerefSuffix);
end;

function ParseFactorBody(var P: TExpressionParser): TAstNodeId;
var
  Token, OpenToken: TToken;
  ChildId: TAstNodeId;
  NodeKind: TAstNodeKind;
  NodeValue: QWord;
begin
  ParseFactorBody := KISTOCHKA_AST_NO_NODE;
  if P.Failed then
    Exit;

  Token := P.Current;
  case Token.Kind of
    tkLBracket:
      { íÎÏÖÉÎÁ ÑË ÚÎÁÞÅÎÎÑ: [a, b] ÐÒÁ×ÏÒÕÞ ×¦Ä ÐÒÉÓ×Ï¤ÎÎÑ. }
      ParseFactorBody := ParseSetLiteral(P);

    tkNot, tkMinus, tkPlus:
      begin
        Advance(P);
        ChildId := ParseFactor(P);
        if P.Failed then
          Exit;
        ParseFactorBody := NewNode(P, akUnaryExpression, Token.Offset,
          P.Arena^.Nodes[ChildId].EndOffset - P.BaseOffset, 0, Ord(Token.Kind));
        AppendChild(P, ParseFactorBody, ChildId);
      end;

    tkAt:
      begin
        Advance(P);
        ChildId := ParseDesignator(P);
        if P.Failed then
          Exit;
        if P.Current.Kind = tkLParen then
        begin
          ChildId := ParseCallSuffix(P, ChildId);
          ChildId := ParseDerefSuffix(P, ChildId);   { @PHw(X)^.ðÏÌÅ }
        end;
        if P.Failed then
          Exit;
        ParseFactorBody := NewNode(P, akUnaryExpression, Token.Offset,
          P.Arena^.Nodes[ChildId].EndOffset - P.BaseOffset, 0, Ord(Token.Kind));
        AppendChild(P, ParseFactorBody, ChildId);
      end;

    tkIdentifier:
      begin
        ParseFactorBody := ParseDesignator(P);
        if P.Failed then
          Exit;
        if P.Current.Kind = tkLParen then
        begin
          ParseFactorBody := ParseCallSuffix(P, ParseFactorBody);
          ParseFactorBody := ParseDerefSuffix(P, ParseFactorBody);
        end;
      end;

    tkByte, tkWord, tkLongWord, tkQWord, tkLongInt, tkInt64,
    tkBoolean, tkChar, tkPointer, tkPtrUInt, tkStringType:
      begin
        ParseFactorBody := NewNode(P, akNamedType, Token.Offset,
          TokenEnd(Token), 0, Ord(Token.Kind));
        Advance(P);
        if P.Failed then
          Exit;
        if P.Current.Kind = tkLParen then
        begin
          ParseFactorBody := ParseCallSuffix(P, ParseFactorBody);
          ParseFactorBody := ParseDerefSuffix(P, ParseFactorBody);
        end
        else if P.Current.Kind <> tkRParen then
        begin
          SetFailure(P, epeUnexpectedToken);
          Exit;
        end;
      end;

    tkInteger:
      begin
        ParseFactorBody := NewNode(P, akIntegerLiteral, Token.Offset,
          TokenEnd(Token), Token.NumberValue, 0);
        Advance(P);
      end;

    tkCharacter:
      begin
        ParseFactorBody := NewNode(P, akCharacterLiteral, Token.Offset,
          TokenEnd(Token), Token.NumberValue, 0);
        Advance(P);
        { 'ab'#10 ¦ #13#10: ÐÏÒÕÞ ÚÁÐÉÓÁÎ¦ Ì¦ÔÅÒÁÌÉ ÓËÌÅÀÀÔØÓÑ × ÒÑÄÏË. }
        if (P.Current.Kind = tkString) or (P.Current.Kind = tkCharacter) then
        begin
          P.Arena^.Nodes[ParseFactorBody].Kind := akStringLiteral;
          while (P.Current.Kind = tkString) or (P.Current.Kind = tkCharacter) do
          begin
            P.Arena^.Nodes[ParseFactorBody].EndOffset := TokenEnd(P.Current) + P.BaseOffset;
            Advance(P);
          end;
        end;
      end;

    tkString:
      begin
        ParseFactorBody := NewNode(P, akStringLiteral, Token.Offset,
          TokenEnd(Token), 0, 0);
        Advance(P);
        while (P.Current.Kind = tkString) or (P.Current.Kind = tkCharacter) do
        begin
          P.Arena^.Nodes[ParseFactorBody].EndOffset := TokenEnd(P.Current) + P.BaseOffset;
          Advance(P);
        end;
      end;

    tkTrue, tkFalse:
      begin
        NodeKind := akBooleanLiteral;
        if Token.Kind = tkTrue then
          NodeValue := 1
        else
          NodeValue := 0;
        ParseFactorBody := NewNode(P, NodeKind, Token.Offset,
          TokenEnd(Token), NodeValue, 0);
        Advance(P);
      end;

    tkNil:
      begin
        ParseFactorBody := NewNode(P, akNilLiteral, Token.Offset,
          TokenEnd(Token), 0, 0);
        Advance(P);
      end;

    tkLParen:
      begin
        OpenToken := P.Current;
        Advance(P);
        ParseFactorBody := ParseExpression(P);
        if P.Failed then
          Exit;
        if P.Current.Kind <> tkRParen then
        begin
          SetFailure(P, epeUnexpectedToken);
          Exit;
        end;
        Token := P.Current;
        P.Arena^.Nodes[ParseFactorBody].StartOffset := OpenToken.Offset + P.BaseOffset;
        P.Arena^.Nodes[ParseFactorBody].EndOffset := TokenEnd(Token) + P.BaseOffset;
        Advance(P);
        ParseFactorBody := ParseDerefSuffix(P, ParseFactorBody);     { (Base + Offset)^ }
      end;

  else
    SetFailure(P, epeUnexpectedToken);
  end;
end;

function ParseFactor(var P: TExpressionParser): TAstNodeId;
const
  MaxExpressionDepth = 128;
begin
  ParseFactor := KISTOCHKA_AST_NO_NODE;
  if P.Failed then
    Exit;
  if P.Depth >= MaxExpressionDepth then
  begin
    SetFailure(P, epeNestingLimit);
    Exit;
  end;
  Inc(P.Depth);
  ParseFactor := ParseFactorBody(P);
  Dec(P.Depth);
end;

function ParseTermRest(var P: TExpressionParser;
  LeftId: TAstNodeId): TAstNodeId;
var
  RightId, ParentId: TAstNodeId;
  OperatorToken: TToken;
begin
  ParseTermRest := KISTOCHKA_AST_NO_NODE;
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
      P.Arena^.Nodes[LeftId].StartOffset - P.BaseOffset,
      P.Arena^.Nodes[RightId].EndOffset - P.BaseOffset, 0, Ord(OperatorToken.Kind));
    AppendChild(P, ParentId, LeftId);
    AppendChild(P, ParentId, RightId);
    LeftId := ParentId;
  end;
  ParseTermRest := LeftId;
end;

function ParseTerm(var P: TExpressionParser): TAstNodeId;
var
  LeftId: TAstNodeId;
begin
  ParseTerm := KISTOCHKA_AST_NO_NODE;
  if P.Failed then
    Exit;

  LeftId := ParseFactor(P);
  if P.Failed then
    Exit;
  ParseTerm := ParseTermRest(P, LeftId);
end;

function ParseSimpleExpression(var P: TExpressionParser): TAstNodeId;
var
  LeftId, RightId, ParentId: TAstNodeId;
  OperatorToken: TToken;
  HasUnary: Boolean;
begin
  ParseSimpleExpression := KISTOCHKA_AST_NO_NODE;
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
      OperatorToken.Offset, P.Arena^.Nodes[LeftId].EndOffset - P.BaseOffset,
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
      P.Arena^.Nodes[LeftId].StartOffset - P.BaseOffset,
      P.Arena^.Nodes[RightId].EndOffset - P.BaseOffset, 0, Ord(OperatorToken.Kind));
    AppendChild(P, ParentId, LeftId);
    AppendChild(P, ParentId, RightId);
    LeftId := ParentId;
  end;
  ParseSimpleExpression := LeftId;
end;

{ [a, b, lo..hi]: akExpression Ú OperatorCode tkLBracket; ÅÌÅÍÅÎÔÉ - ×ÉÒÁÚÉ
  ÁÂÏ akBinaryExpression Ú OperatorCode tkRange (Ä¦ÁÐÁÚÏÎ). }
function ParseSetLiteral(var P: TExpressionParser): TAstNodeId;
var
  SetId, ItemId, HighId, RangeId: TAstNodeId;
  StartAt: LongInt;
  First: Boolean;
begin
  ParseSetLiteral := KISTOCHKA_AST_NO_NODE;
  if P.Failed then
    Exit;
  if P.Current.Kind <> tkLBracket then
  begin
    SetFailure(P, epeUnexpectedToken);
    Exit;
  end;
  StartAt := P.Current.Offset;
  SetId := NewNode(P, akExpression, StartAt, TokenEnd(P.Current), 0, Ord(tkLBracket));
  Advance(P);
  First := True;
  while not P.Failed and (P.Current.Kind <> tkRBracket) do
  begin
    if not First then
    begin
      if P.Current.Kind <> tkComma then
      begin
        SetFailure(P, epeUnexpectedToken);
        Exit;
      end;
      Advance(P);
    end;
    First := False;
    ItemId := ParseSimpleExpression(P);
    if P.Failed then
      Exit;
    if P.Current.Kind = tkRange then
    begin
      Advance(P);
      HighId := ParseSimpleExpression(P);
      if P.Failed then
        Exit;
      RangeId := NewNode(P, akBinaryExpression,
        P.Arena^.Nodes[ItemId].StartOffset - P.BaseOffset,
        P.Arena^.Nodes[HighId].EndOffset - P.BaseOffset, 0, Ord(tkRange));
      AppendChild(P, RangeId, ItemId);
      AppendChild(P, RangeId, HighId);
      ItemId := RangeId;
    end;
    AppendChild(P, SetId, ItemId);
  end;
  if P.Failed or (P.Current.Kind <> tkRBracket) then
  begin
    SetFailure(P, epeUnexpectedToken);
    Exit;
  end;
  P.Arena^.Nodes[SetId].EndOffset := TokenEnd(P.Current) + P.BaseOffset;
  Advance(P);
  ParseSetLiteral := SetId;
end;

function ParseExpression(var P: TExpressionParser): TAstNodeId;
var
  LeftId, RightId, ParentId: TAstNodeId;
  OperatorToken: TToken;
begin
  ParseExpression := KISTOCHKA_AST_NO_NODE;
  if P.Failed then
    Exit;

  LeftId := ParseSimpleExpression(P);
  if P.Failed then
    Exit;
  if P.Current.Kind = tkIn then
  begin
    OperatorToken := P.Current;
    Advance(P);
    { ðÒÁ×ÏÒÕÞ - ÁÂÏ Ì¦ÔÅÒÁÌ [a, b, lo..hi], ÁÂÏ ÍÎÏÖÉÎÁ-ÚÎÁÞÅÎÎÑ
      (ÚÍ¦ÎÎÁ ÔÉÐÕ set of T ÞÉ ×ÉÒÁÚ). }
    if P.Current.Kind = tkLBracket then
      RightId := ParseSetLiteral(P)
    else
      RightId := ParseSimpleExpression(P);
    if P.Failed then
      Exit;
    ParentId := NewNode(P, akBinaryExpression,
      P.Arena^.Nodes[LeftId].StartOffset - P.BaseOffset,
      P.Arena^.Nodes[RightId].EndOffset - P.BaseOffset, 0, Ord(OperatorToken.Kind));
    AppendChild(P, ParentId, LeftId);
    AppendChild(P, ParentId, RightId);
    LeftId := ParentId;
  end
  else if IsRelationalOperator(P.Current.Kind) then
  begin
    OperatorToken := P.Current;
    Advance(P);
    RightId := ParseSimpleExpression(P);
    if P.Failed then
      Exit;
    ParentId := NewNode(P, akBinaryExpression,
      P.Arena^.Nodes[LeftId].StartOffset - P.BaseOffset,
      P.Arena^.Nodes[RightId].EndOffset - P.BaseOffset, 0, Ord(OperatorToken.Kind));
    AppendChild(P, ParentId, LeftId);
    AppendChild(P, ParentId, RightId);
    LeftId := ParentId;
  end;
  ParseExpression := LeftId;
end;

function ParseExpressionAstInternal(Source: PChar; SourceLength: LongInt;
  var Arena: TAstArena; ParentId, BaseOffset: LongInt;
  var Root: TAstNodeId; var Error: TExpressionError): Boolean;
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

  if (SourceLength < 0) or (BaseOffset < 0) or
     (Arena.SourceLength < 0) or
     (BaseOffset > Arena.SourceLength) or
     (SourceLength > Arena.SourceLength - BaseOffset) then
  begin
    Error.Code := epeAstFailure;
    Error.AstError := aeInvalidSpan;
    ParseExpressionAstInternal := False;
    Exit;
  end;

  P.Failed := False;
  P.Arena := @Arena;
  P.BaseOffset := BaseOffset;
  P.Depth := 0;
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

  if not P.Failed and (ParentId <> KISTOCHKA_AST_NO_NODE) then
    if not AstAppendChild(Arena, ParentId, Root) then
      SetAstFailure(P);

  { áÒÅÎÁ ÓÐ¦ÌØÎÁ Ú ÐÁÒÓÅÒÏÍ: ÄÌÑ ×ÉÒÁÚÕ ×ÓÅÒÅÄÉÎ¦ ÄÅÒÅ×Á (ParentId ÚÁÄÁÎÏ) ÐÏ×ÎÕ
    ÐÅÒÅ×¦ÒËÕ ÒÏÂÉÔØ ÐÁÒÓÅÒ ÏÄÉÎ ÒÁÚ Õ Ë¦ÎÃ¦. ðÅÒÅ×¦ÒËÁ ÎÁ ËÏÖÅÎ ×ÉÒÁÚ ÂÕÌÁ O(n)
    ÐÏ ×Ó¦Ê ÁÒÅÎ¦, ÔÏÂÔÏ Ë×ÁÄÒÁÔÉÞÎÏÀ ÚÁ ÒÏÚÍ¦ÒÏÍ ÆÁÊÌÁ. }
  if not P.Failed and (ParentId = KISTOCHKA_AST_NO_NODE) and
     not AstValidate(Arena) then
    SetAstFailure(P);

  if P.Failed then
    Root := KISTOCHKA_AST_NO_NODE;

  Error := P.Error;
  ParseExpressionAstInternal := not P.Failed;
end;

function ParseExpressionAst(Source: PChar; SourceLength: LongInt;
  var Arena: TAstArena; var Root: TAstNodeId;
  var Error: TExpressionError): Boolean;
begin
  AstInit(Arena, SourceLength);
  ParseExpressionAst := ParseExpressionAstInternal(Source, SourceLength, Arena,
    KISTOCHKA_AST_NO_NODE, 0, Root, Error);
end;

function ParseExpressionAstInto(Source: PChar; SourceLength: LongInt;
  var Arena: TAstArena; ParentId: TAstNodeId; BaseOffset: LongInt;
  var Root: TAstNodeId; var Error: TExpressionError): Boolean;
begin
  ParseExpressionAstInto := ParseExpressionAstInternal(Source, SourceLength, Arena,
    ParentId, BaseOffset, Root, Error);
end;

end.
