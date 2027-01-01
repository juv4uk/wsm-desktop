{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Кісточка: parser виразів, який будує справжнє AST.

  Його можна викликати самостійно над окремим джерелом або продовжити з
  активного лексера головного parser-а. Другий шлях не перечитує джерело.
}
unit kistochka_expression_parser;

{$mode fpc}{$H-}{$J-}{$CODEPAGE UTF8}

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

{ Додає вираз до вже наявної арени як дитину ParentId.
  BaseOffset переводить локальні межі зрізу у межі повного файла.
  Арену ініціалізує викликач і перевіряє її цілісність після завершення. }
function ParseExpressionAstInto(Source: PChar; SourceLength: LongInt;
  var Arena: TAstArena; ParentId: TAstNodeId; BaseOffset: LongInt;
  var Root: TAstNodeId; var Error: TExpressionError): Boolean;

{ Продовжує розбір із чинного лексера основного parser-а.
  Current - поточна вже прочитана лексема; Lexer.Offset стоїть після неї.
  Парсер повертає наступну лексему та позицію того самого лексера. }
function ParseExpressionAstFromLexer(var Lexer: TLexer; var Current: TToken;
  var Arena: TAstArena; ParentId: TAstNodeId;
  var Root: TAstNodeId; var Error: TExpressionError): Boolean;

implementation

type
  { Лексер і поточна лексема тут - вказівники на стан викликача, а не копії
    записів. Раніше ParseExpressionAstFromLexer копіював TLexer і TToken
    усередину TExpressionParser і назад на кожен найзовнішній вираз
    (270 викликів на файл корпусу); за gprof ці копії разом із самою
    функцією давали близько 14 % часу розбору. Вказівник адресує той самий
    запис: поки триває розбір виразу, ніхто інший його не читає й не пише,
    тож семантика та сама, що з копією до й після виклику. }
  PLexer = ^TLexer;
  PToken = ^TToken;

  TExpressionParser = record
    Lexer: PLexer;
    Current: PToken;
    Arena: PAstArena;
    Error: TExpressionError;
    Failed: Boolean;
    BaseOffset: LongInt;
    Depth: LongInt;
  end;

function TokenEnd(const Token: TToken): LongInt; inline;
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
  P.Error.LexError := P.Lexer^.Error;
  P.Error.AstError := aeNone;
  P.Error.TokenKind := P.Current^.Kind;
  P.Error.Offset := P.Current^.Offset + P.BaseOffset;
  P.Error.Line := P.Current^.Line;
  P.Error.Column := P.Current^.Column;

  if P.Lexer^.Error <> leNone then
  begin
    P.Error.Offset := P.Lexer^.ErrorOffset + P.BaseOffset;
    P.Error.Line := P.Lexer^.ErrorLine;
    P.Error.Column := P.Lexer^.ErrorColumn;
  end;
end;

procedure SetAstFailure(var P: TExpressionParser);
begin
  if P.Failed then
    Exit;
  P.Failed := True;
  P.Error.Code := epeAstFailure;
  P.Error.LexError := P.Lexer^.Error;
  P.Error.AstError := P.Arena^.Error;
  if P.Error.AstError = aeNone then
    P.Error.AstError := aeCorruptTree;
  P.Error.TokenKind := P.Current^.Kind;
  P.Error.Offset := P.Current^.Offset + P.BaseOffset;
  P.Error.Line := P.Current^.Line;
  P.Error.Column := P.Current^.Column;
end;

procedure Advance(var P: TExpressionParser);
begin
  if P.Failed then
    Exit;

  { Те саме, що й у kistochka_parser.pas (Advance): лексер пише лексему
    просто в P.Current^ через LexerNextTo, без стекового тимчасового
    буфера й копії 32 байт. Ті самі шість полів у тому самому порядку. }
  LexerNextTo(P.Lexer^, P.Current^);
  if P.Current^.Kind = tkInvalid then
    SetFailure(P, epeLexical)
  else if P.Current^.Kind = tkForbidden then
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

function IsTermOperator(Kind: TTokenKind): Boolean; inline;
begin
  { tkSlash - ділення `/`. Розбір його приймає (FPC-синтаксис), а
    цілочисельний кодогенератор відмовляє ceUnsupported. }
  IsTermOperator := (Kind = tkStar) or (Kind = tkSlash) or (Kind = tkDiv) or
    (Kind = tkMod) or (Kind = tkAnd) or
    (Kind = tkShl) or (Kind = tkShr);
end;

function IsSimpleOperator(Kind: TTokenKind): Boolean; inline;
begin
  IsSimpleOperator := (Kind = tkPlus) or (Kind = tkMinus) or
    (Kind = tkOr) or (Kind = tkXor);
end;

function IsRelationalOperator(Kind: TTokenKind): Boolean; inline;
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

  OpenToken := P.Current^;
  if OpenToken.Kind <> tkLParen then
  begin
    SetFailure(P, epeUnexpectedToken);
    Exit;
  end;
  Advance(P);

  ParseCallSuffix := NewNode(P, akCallExpression,
    P.Arena^.Nodes[Callee].StartOffset - P.BaseOffset, TokenEnd(OpenToken), 0, 0);
  AppendChild(P, ParseCallSuffix, Callee);

  if P.Current^.Kind <> tkRParen then
  begin
    ArgumentId := ParseExpression(P);
    AppendChild(P, ParseCallSuffix, ArgumentId);

    while not P.Failed and (P.Current^.Kind = tkComma) do
    begin
      Advance(P);
      ArgumentId := ParseExpression(P);
      AppendChild(P, ParseCallSuffix, ArgumentId);
    end;
  end;

  if P.Current^.Kind <> tkRParen then
  begin
    SetFailure(P, epeUnexpectedToken);
    Exit;
  end;

  CloseToken := P.Current^;
  P.Arena^.Nodes[ParseCallSuffix].EndOffset := TokenEnd(CloseToken) + P.BaseOffset;
  Advance(P);
end;

function ParseDesignator(var P: TExpressionParser): TAstNodeId;
var
  { Тіло будує лише ім'я й базу: решту селекторів розбирає
    ParseSelectorsFrom, тож зайвих імен тут не тримаємо. }
  NameToken: TToken;
  BaseId: TAstNodeId;
begin
  ParseDesignator := KISTOCHKA_AST_NO_NODE;
  if P.Failed then
    Exit;

  if P.Current^.Kind <> tkIdentifier then
  begin
    SetFailure(P, epeUnexpectedToken);
    Exit;
  end;

  NameToken := P.Current^;
  BaseId := NewNode(P, akIdentifier, NameToken.Offset,
    TokenEnd(NameToken), 0, 0);
  Advance(P);
  if P.Failed then
    Exit;
  ParseDesignator := ParseSelectorsFrom(P, BaseId);
end;

{ Селектори .поле, [індекс], ^ після вже розібраної бази. }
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
    case P.Current^.Kind of
      tkDot:
        begin
          Advance(P);
          if P.Current^.Kind <> tkIdentifier then
          begin
            SetFailure(P, epeUnexpectedToken);
            Exit;
          end;
          NameToken := P.Current^;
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
          OpenToken := P.Current^;
          Advance(P);
          IndexNodeId := NewNode(P, akIndexExpression,
            P.Arena^.Nodes[BaseId].StartOffset - P.BaseOffset,
            TokenEnd(OpenToken), 0, 0);
          AppendChild(P, IndexNodeId, BaseId);

          if P.Current^.Kind = tkRBracket then
          begin
            SetFailure(P, epeUnexpectedToken);
            Exit;
          end;

          IndexId := ParseExpression(P);
          AppendChild(P, IndexNodeId, IndexId);

          while not P.Failed and (P.Current^.Kind = tkComma) do
          begin
            Advance(P);
            IndexId := ParseExpression(P);
            AppendChild(P, IndexNodeId, IndexId);
          end;

          if P.Current^.Kind <> tkRBracket then
          begin
            SetFailure(P, epeUnexpectedToken);
            Exit;
          end;
          CloseToken := P.Current^;
          P.Arena^.Nodes[IndexNodeId].EndOffset := TokenEnd(CloseToken) + P.BaseOffset;
          Advance(P);
          BaseId := IndexNodeId;
        end;

      tkCaret:
        begin
          CaretToken := P.Current^;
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

{ Розіменування результату виклику чи приведення: PByte(X)^. }
function ParseDerefSuffix(var P: TExpressionParser; Base: TAstNodeId): TAstNodeId;
var
  CaretToken: TToken;
  NodeId: TAstNodeId;
begin
  ParseDerefSuffix := Base;
  while not P.Failed and (P.Current^.Kind = tkCaret) do
  begin
    CaretToken := P.Current^;
    Advance(P);
    NodeId := NewNode(P, akDereferenceExpression,
      P.Arena^.Nodes[ParseDerefSuffix].StartOffset - P.BaseOffset,
      TokenEnd(CaretToken), 0, Ord(CaretToken.Kind));
    AppendChild(P, NodeId, ParseDerefSuffix);
    ParseDerefSuffix := NodeId;
  end;
  { PHw(X)^.Поле, PByte(X)[I]: після розіменування селектори тривають. }
  if (not P.Failed) and ((P.Current^.Kind = tkDot) or
     (P.Current^.Kind = tkLBracket)) then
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

  { Токен читаємо просто з P.Current^: усі гілки, крім унарних і '@',
    беруть його поля ДО Advance, тож копія запису TToken (32 байти,
    rep movsq на кожен виклик) там нікому не потрібна. Копія лишилася
    тільки в тих трьох гілках, де Token.Offset/Token.Kind читаються вже
    після Advance. Значення ті самі, порядок викликів і перевірок той
    самий: у гілках без Advance P.Current^ — це той самий запис, що й
    Token до зміни. }
  case P.Current^.Kind of
    tkLBracket:
      { Множина як значення: [a, b] праворуч від присвоєння. }
      ParseFactorBody := ParseSetLiteral(P);

    tkNot, tkMinus, tkPlus:
      begin
        Token := P.Current^;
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
        Token := P.Current^;
        Advance(P);
        ChildId := ParseDesignator(P);
        if P.Failed then
          Exit;
        if P.Current^.Kind = tkLParen then
        begin
          ChildId := ParseCallSuffix(P, ChildId);
          ChildId := ParseDerefSuffix(P, ChildId);   { @PHw(X)^.Поле }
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
        if P.Current^.Kind = tkLParen then
        begin
          ParseFactorBody := ParseCallSuffix(P, ParseFactorBody);
          ParseFactorBody := ParseDerefSuffix(P, ParseFactorBody);
        end;
      end;

    tkByte, tkWord, tkLongWord, tkQWord, tkLongInt, tkInt64,
    tkBoolean, tkChar, tkPointer, tkPtrUInt, tkStringType:
      begin
        ParseFactorBody := NewNode(P, akNamedType, P.Current^.Offset,
          TokenEnd(P.Current^), 0, Ord(P.Current^.Kind));
        Advance(P);
        if P.Failed then
          Exit;
        if P.Current^.Kind = tkLParen then
        begin
          ParseFactorBody := ParseCallSuffix(P, ParseFactorBody);
          ParseFactorBody := ParseDerefSuffix(P, ParseFactorBody);
        end
        else if P.Current^.Kind <> tkRParen then
        begin
          SetFailure(P, epeUnexpectedToken);
          Exit;
        end;
      end;

    tkInteger:
      begin
        ParseFactorBody := NewNode(P, akIntegerLiteral, P.Current^.Offset,
          TokenEnd(P.Current^), P.Current^.NumberValue, 0);
        Advance(P);
      end;

    { Дійсний літерал: вузол із тим самим діапазоном тексту, що й цілий,
      але без значення - Double Кісточка ще не знає, тож число лишається
      в тексті, а кодогенератор відмовляє ceUnsupported. }
    tkReal:
      begin
        ParseFactorBody := NewNode(P, akRealLiteral, P.Current^.Offset,
          TokenEnd(P.Current^), 0, 0);
        Advance(P);
      end;

    tkCharacter:
      begin
        ParseFactorBody := NewNode(P, akCharacterLiteral, P.Current^.Offset,
          TokenEnd(P.Current^), P.Current^.NumberValue, 0);
        Advance(P);
        { 'ab'#10 і #13#10: поруч записані літерали склеюються в рядок. }
        if (P.Current^.Kind = tkString) or (P.Current^.Kind = tkCharacter) then
        begin
          P.Arena^.Nodes[ParseFactorBody].Kind := akStringLiteral;
          while (P.Current^.Kind = tkString) or (P.Current^.Kind = tkCharacter) do
          begin
            P.Arena^.Nodes[ParseFactorBody].EndOffset := TokenEnd(P.Current^) + P.BaseOffset;
            Advance(P);
          end;
        end;
      end;

    tkString:
      begin
        ParseFactorBody := NewNode(P, akStringLiteral, P.Current^.Offset,
          TokenEnd(P.Current^), 0, 0);
        Advance(P);
        while (P.Current^.Kind = tkString) or (P.Current^.Kind = tkCharacter) do
        begin
          P.Arena^.Nodes[ParseFactorBody].EndOffset := TokenEnd(P.Current^) + P.BaseOffset;
          Advance(P);
        end;
      end;

    tkTrue, tkFalse:
      begin
        NodeKind := akBooleanLiteral;
        if P.Current^.Kind = tkTrue then
          NodeValue := 1
        else
          NodeValue := 0;
        ParseFactorBody := NewNode(P, NodeKind, P.Current^.Offset,
          TokenEnd(P.Current^), NodeValue, 0);
        Advance(P);
      end;

    tkNil:
      begin
        ParseFactorBody := NewNode(P, akNilLiteral, P.Current^.Offset,
          TokenEnd(P.Current^), 0, 0);
        Advance(P);
      end;

    tkLParen:
      begin
        OpenToken := P.Current^;
        Advance(P);
        ParseFactorBody := ParseExpression(P);
        if P.Failed then
          Exit;
        if P.Current^.Kind <> tkRParen then
        begin
          SetFailure(P, epeUnexpectedToken);
          Exit;
        end;
        Token := P.Current^;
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

  while not P.Failed and IsTermOperator(P.Current^.Kind) do
  begin
    OperatorToken := P.Current^;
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

  HasUnary := (P.Current^.Kind = tkPlus) or (P.Current^.Kind = tkMinus);
  if HasUnary then
    OperatorToken := P.Current^;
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

  while not P.Failed and IsSimpleOperator(P.Current^.Kind) do
  begin
    OperatorToken := P.Current^;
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

{ [a, b, lo..hi]: akExpression з OperatorCode tkLBracket; елементи - вирази
  або akBinaryExpression з OperatorCode tkRange (діапазон). }
function ParseSetLiteral(var P: TExpressionParser): TAstNodeId;
var
  SetId, ItemId, HighId, RangeId: TAstNodeId;
  StartAt: LongInt;
  First: Boolean;
begin
  ParseSetLiteral := KISTOCHKA_AST_NO_NODE;
  if P.Failed then
    Exit;
  if P.Current^.Kind <> tkLBracket then
  begin
    SetFailure(P, epeUnexpectedToken);
    Exit;
  end;
  StartAt := P.Current^.Offset;
  SetId := NewNode(P, akExpression, StartAt, TokenEnd(P.Current^), 0, Ord(tkLBracket));
  Advance(P);
  First := True;
  while not P.Failed and (P.Current^.Kind <> tkRBracket) do
  begin
    if not First then
    begin
      if P.Current^.Kind <> tkComma then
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
    if P.Current^.Kind = tkRange then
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
  if P.Failed or (P.Current^.Kind <> tkRBracket) then
  begin
    SetFailure(P, epeUnexpectedToken);
    Exit;
  end;
  P.Arena^.Nodes[SetId].EndOffset := TokenEnd(P.Current^) + P.BaseOffset;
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
  if P.Current^.Kind = tkIn then
  begin
    OperatorToken := P.Current^;
    Advance(P);
    { Праворуч - або літерал [a, b, lo..hi], або множина-значення
      (змінна типу set of T чи вираз). }
    if P.Current^.Kind = tkLBracket then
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
  else if IsRelationalOperator(P.Current^.Kind) then
  begin
    OperatorToken := P.Current^;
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
  Lexer: TLexer;
  Current: TToken;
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
  P.Lexer := @Lexer;
  P.Current := @Current;
  LexerInit(P.Lexer^, Source, SourceLength);
  P.Current^.Kind := tkInvalid;
  P.Current^.Offset := 0;
  P.Current^.Length := 0;
  P.Current^.Line := 1;
  P.Current^.Column := 1;
  P.Current^.NumberValue := 0;

  Advance(P);
  if not P.Failed then
    Root := ParseExpression(P);

  if not P.Failed and (P.Current^.Kind <> tkEof) then
    SetFailure(P, epeTrailingInput);

  if not P.Failed and (Arena.Error <> aeNone) then
    SetAstFailure(P);

  if not P.Failed and (ParentId <> KISTOCHKA_AST_NO_NODE) then
    if not AstAppendChild(Arena, ParentId, Root) then
      SetAstFailure(P);

  { Арена спільна з парсером: для виразу всередині дерева (ParentId задано) повну
    перевірку робить парсер один раз у кінці. Перевірка на кожен вираз була O(n)
    по всій арені, тобто квадратичною за розміром файла. }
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

function ParseExpressionAstFromLexer(var Lexer: TLexer; var Current: TToken;
  var Arena: TAstArena; ParentId: TAstNodeId;
  var Root: TAstNodeId; var Error: TExpressionError): Boolean;
var
  P: TExpressionParser;
begin
  Root := KISTOCHKA_AST_NO_NODE;
  { Початкові поля пишемо просто в P.Error, а не в Error з наступною
    копією P.Error := Error: у кінці Error := P.Error однаково перезаписує
    весь запис, тож сім записів у Error і копія 28 байт у P.Error були
    мертвою роботою на кожен вираз (6 794 виклики на прохід корпусу).
    Набір полів, їхні значення й порядок ті самі. }
  P.Error.Code := epeNone;
  P.Error.LexError := leNone;
  P.Error.AstError := aeNone;
  P.Error.TokenKind := Current.Kind;
  P.Error.Offset := Current.Offset;
  P.Error.Line := Current.Line;
  P.Error.Column := Current.Column;

  P.Failed := False;
  P.Arena := @Arena;
  P.BaseOffset := 0;
  P.Depth := 0;
  P.Lexer := @Lexer;
  P.Current := @Current;

  if Arena.Error <> aeNone then
    SetAstFailure(P)
  else
    Root := ParseExpression(P);

  if not P.Failed and (Arena.Error <> aeNone) then
    SetAstFailure(P);
  if not P.Failed and (ParentId <> KISTOCHKA_AST_NO_NODE) then
    if not AstAppendChild(Arena, ParentId, Root) then
      SetAstFailure(P);
  if P.Failed then
    Root := KISTOCHKA_AST_NO_NODE;

  Error := P.Error;
  ParseExpressionAstFromLexer := not P.Failed;
end;

end.
