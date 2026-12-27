{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Кісточка: fail-closed синтаксичний аналізатор strict Pascal nucleus.
  Парсер не будує машинний код і не додає семантику FPC. }

unit kistochka_parser;

{$mode fpc}{$H-}{$J-}{$CODEPAGE UTF8}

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
    peAstFailure,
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

function ParseSourceWithAst(Source: PChar; SourceLength: LongInt;
  var Arena: TAstArena; var RootId: TAstNodeId;
  var Error: TParseError): Boolean;

implementation

const
  MaxParserDepth = 128;

type
  PAstArena = ^TAstArena;

  TParser = record
    Lexer: TLexer;
    Current: TToken;
    Error: TParseError;
    Failed: Boolean;
    Depth: LongInt;
    Ast: PAstArena;
    AstParent: TAstNodeId;
    AstRoot: TAstNodeId;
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


procedure AstEnter(var P: TParser; Kind: TAstNodeKind;
  var NodeId, PreviousParent: TAstNodeId); inline;
begin
  PreviousParent := P.AstParent;
  NodeId := KISTOCHKA_AST_NO_NODE;

  if (P.Ast = nil) or P.Failed then
    Exit;

  NodeId := AstNewNode(P.Ast^, Kind, P.Current.Offset,
    P.Current.Offset + P.Current.Length, P.Current.NumberValue,
    Ord(P.Current.Kind));
  if NodeId = KISTOCHKA_AST_NO_NODE then
  begin
    SetFailure(P, peAstFailure);
    Exit;
  end;

  if PreviousParent <> KISTOCHKA_AST_NO_NODE then
  begin
    if not AstAppendChild(P.Ast^, PreviousParent, NodeId) then
    begin
      SetFailure(P, peAstFailure);
      Exit;
    end;
  end
  else
    P.AstRoot := NodeId;

  P.AstParent := NodeId;
end;

procedure AstLeave(var P: TParser; NodeId, PreviousParent: TAstNodeId); inline;
begin
  if (NodeId <> KISTOCHKA_AST_NO_NODE) and (P.Ast <> nil) then
    P.Ast^.Nodes[NodeId].EndOffset := P.Current.Offset;
  P.AstParent := PreviousParent;
end;

procedure AstAddToken(var P: TParser; Kind: TAstNodeKind;
  const Token: TToken);
var
  NodeId: TAstNodeId;
begin
  if (P.Ast = nil) or P.Failed or
     (P.AstParent = KISTOCHKA_AST_NO_NODE) then
    Exit;

  NodeId := AstNewNode(P.Ast^, Kind, Token.Offset,
    Token.Offset + Token.Length, Token.NumberValue, Ord(Token.Kind));
  if (NodeId = KISTOCHKA_AST_NO_NODE) or
     not AstAppendChild(P.Ast^, P.AstParent, NodeId) then
    SetFailure(P, peAstFailure);
end;

procedure Advance(var P: TParser); inline; { inline: 39 млн викликів на 10 200 розборів корпусу (gprof), усі 123 сайти в модулі вбудовано; тіло те саме }
begin
  if P.Failed then
    Exit;
  { Лексер пише лексему просто в P.Current: LexerNextTo бере TToken за
    var-параметром. Раніше LexerNext повертав запис за значенням у
    стековий тимчасовий буфер, а сюди йшли шість копій по полях (або
    rep movsq, якщо присвоїти запис цілком). Ті самі шість полів у тому
    самому порядку, жодної перевірки не змінено. }
  LexerNextTo(P.Lexer, P.Current);
  if P.Current.Kind = tkInvalid then
    SetFailure(P, peLexical)
  else if P.Current.Kind = tkForbidden then
    SetFailure(P, peForbiddenConstruct);
end;

function Accept(var P: TParser; Kind: TTokenKind): Boolean;
begin
  Accept := False;
  if P.Failed then
    Exit;
  if P.Current.Kind = Kind then
  begin
    Advance(P);
    Accept := True;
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
  { P.Current іде в const-параметр AstAddToken за посиланням: копія
    запису TToken (32 байти, rep movsq) тут не потрібна, а AstAddToken
    однаково лише читає поля. Раніше стояло Token := P.Current. }
  AstAddToken(P, akIdentifier, P.Current);
  Advance(P);
end;

procedure ParseExpression(var P: TParser); forward;
procedure ParseStatement(var P: TParser); forward;
procedure ParseFactor(var P: TParser); forward;
procedure ParseTypeSpec(var P: TParser); forward;
procedure ParseParameters(var P: TParser); forward;
function AsmTokenIsWord(const P: TParser; const Token: TToken;
  Expected: PChar): Boolean; forward;
procedure ParseDeclarations(var P: TParser; BodyAllowed: Boolean); forward;
procedure ConsumeBuiltinTypeToken(var P: TParser; NodeId: TAstNodeId); forward;
procedure ParseQualifiedName(var P: TParser);
begin
  ExpectIdentifier(P);
  while not P.Failed and (P.Current.Kind = tkDot) do
  begin
    Advance(P);
    ExpectIdentifier(P);
  end;
end;

procedure ParseUses(var P: TParser);
begin
  if not Accept(P, tkUses) then
    Exit;
  ParseQualifiedName(P);
  while not P.Failed and (P.Current.Kind = tkComma) do
  begin
    Advance(P);
    ParseQualifiedName(P);
  end;
  Expect(P, tkSemicolon);
end;

procedure ParseIdentifierList(var P: TParser);
begin
  ExpectIdentifier(P);
  while not P.Failed and (P.Current.Kind = tkComma) do
  begin
    Advance(P);
    ExpectIdentifier(P);
  end;
end;

{ Межі масиву - або пари `низ..верх`, або єдиний тип-індекс
  `array[TEnum] of T` (OrdinalType). Другий випадок позначаємо в Value
  вузла масиву: межі бере кодогенератор із діапазону значень переліку.
  Індекс-тип мусить бути голим іменем; усе інше лишається відмовою. }
procedure ParseArrayBounds(var P: TParser; ArrayNode: TAstNodeId);
var
  SingleIndexType: Boolean;
begin
  SingleIndexType := P.Current.Kind = tkIdentifier;
  ParseExpression(P);
  if P.Failed then
    Exit;
  if P.Current.Kind <> tkRange then
  begin
    if not SingleIndexType then
      SetFailure(P, peUnexpectedToken)
    else if (P.Ast <> nil) and (ArrayNode <> KISTOCHKA_AST_NO_NODE) then
      P.Ast^.Nodes[ArrayNode].Value := KISTOCHKA_ARRAY_INDEX_TYPE;
    Exit;
  end;
  Advance(P);
  ParseExpression(P);
  while not P.Failed and (P.Current.Kind = tkComma) do
  begin
    Advance(P);
    ParseExpression(P);
    Expect(P, tkRange);
    ParseExpression(P);
  end;
end;

procedure ParseRecordFields(var P: TParser); forward;

{ Маркер секції видимості advancedrecords. Приймаються рівно `private` і
  `public`: це не ключові слова мови Кісточки (їх немає в таблиці лексера), а
  звичайні ідентифікатори, тому порівнюємо написання.

  Чому тільки два: у записі FPC `private` означає «приватне в межах модуля»,
  тож ззовні запису поле й далі видно, і окремої моделі видимості не треба -
  саме на цьому тримається `kernel/wsm_dma.pas`, який пише `Proof.F*` ззовні.
  `strict private` FPC приймає, але ховає поле від усього модуля; Кісточка
  такої видимості не має, тож приймати його означало б дозволити доступ, який
  FPC забороняє, - це відмова. `protected`, `published` і `strict protected`
  FPC у записах не приймає зовсім (перевірено 3.3.1) - теж відмова. }
function IsRecordSectionMarker(const P: TParser): Boolean;
begin
  IsRecordSectionMarker :=
    AsmTokenIsWord(P, P.Current, 'private') or
    AsmTokenIsWord(P, P.Current, 'public');
end;

{ `property Name: Type read Field;` - read-only властивість над полем того
  самого запису. Це єдина форма, яку вживає ядро (`kernel/wsm_dma.pas:37-40`).
  Getter-функція, `write`, `index`, `default` і `stored` лишаються відмовою:
  вони вимагають методів у записі, яких у підмножині немає. }
procedure ParseRecordProperty(var P: TParser);
var
  NodeId, PreviousParent: TAstNodeId;
begin
  AstEnter(P, akPropertyDeclaration, NodeId, PreviousParent);
  Expect(P, tkProperty);
  ExpectIdentifier(P);
  Expect(P, tkColon);
  ParseTypeSpec(P);
  if not AsmTokenIsWord(P, P.Current, 'read') then
    SetFailure(P, peForbiddenConstruct)
  else
  begin
    Advance(P);
    ExpectIdentifier(P);
    Expect(P, tkSemicolon);
  end;
  AstLeave(P, NodeId, PreviousParent);
end;

procedure ParseRecordFields(var P: TParser);
var
  FieldCount: LongInt;
  NodeId, PreviousParent: TAstNodeId;
begin
  FieldCount := 0;
  while not P.Failed do
  begin
    if IsRecordSectionMarker(P) then
    begin
      Advance(P);
      Continue;
    end;
    if AsmTokenIsWord(P, P.Current, 'strict') or
       AsmTokenIsWord(P, P.Current, 'protected') or
       AsmTokenIsWord(P, P.Current, 'published') then
    begin
      SetFailure(P, peForbiddenConstruct);
      Break;
    end;
    if P.Current.Kind = tkProperty then
    begin
      ParseRecordProperty(P);
      FieldCount := FieldCount + 1;
      Continue;
    end;
    if P.Current.Kind <> tkIdentifier then
      Break;
    AstEnter(P, akVariableDeclaration, NodeId, PreviousParent);
    ParseIdentifierList(P);
    Expect(P, tkColon);
    ParseTypeSpec(P);
    Expect(P, tkSemicolon);
    AstLeave(P, NodeId, PreviousParent);
    FieldCount := FieldCount + 1;
  end;
  if (not P.Failed) and (FieldCount = 0) then
    SetFailure(P, peExpectedType);
end;

procedure ParseTypeSpec(var P: TParser);
var
  NodeId, PreviousParent: TAstNodeId;
  NodeKind: TAstNodeKind;
  PackedOffset: LongInt;
  IsPacked, IsFunctionType: Boolean;
begin
  if P.Failed then
    Exit;
  if P.Depth >= MaxParserDepth then
  begin
    SetFailure(P, peNestingLimit);
    Exit;
  end;
  Inc(P.Depth);
  IsFunctionType := False;

  IsPacked := P.Current.Kind = tkPacked;
  PackedOffset := P.Current.Offset;
  if IsPacked then
  begin
    Advance(P);
    if not (P.Current.Kind in [tkArray, tkRecord]) then
    begin
      SetFailure(P, peExpectedType);
      Dec(P.Depth);
      Exit;
    end;
  end;

  case P.Current.Kind of
    tkCaret: NodeKind := akPointerType;
    tkArray: NodeKind := akArrayType;
    tkRecord, tkPacked: NodeKind := akRecordType;
    tkLParen: NodeKind := akEnumerationType;
    tkSet: NodeKind := akSetType;
    tkProcedure, tkFunction: NodeKind := akProceduralType;
  else
    NodeKind := akNamedType;
  end;
  AstEnter(P, NodeKind, NodeId, PreviousParent);
  if (NodeKind = akEnumerationType) and (P.Ast <> nil) and
     (NodeId <> KISTOCHKA_AST_NO_NODE) then
    P.Ast^.Nodes[NodeId].Value := Ord(P.Lexer.EnumSizeOne);
  { Стеля вирівнювання запису: 0 - природне (як $PACKRECORDS 8/DEFAULT),
    1/2/4 - з активної директиви. `packed record` - це завжди 1. }
  if (NodeKind = akRecordType) and (P.Ast <> nil) and
     (NodeId <> KISTOCHKA_AST_NO_NODE) then
    P.Ast^.Nodes[NodeId].Value := P.Lexer.PackRecords;
  if IsPacked and (P.Ast <> nil) and
     (NodeId <> KISTOCHKA_AST_NO_NODE) then
    P.Ast^.Nodes[NodeId].Value := 1;
  if IsPacked and (P.Ast <> nil) and
     (NodeId <> KISTOCHKA_AST_NO_NODE) then
  begin
    { Retain the layout modifier in the syntax tree; consumers must not
      silently treat a packed ABI type as an ordinary record/array. }
    P.Ast^.Nodes[NodeId].StartOffset := PackedOffset;
    P.Ast^.Nodes[NodeId].OperatorCode := Ord(tkPacked);
  end;

  case P.Current.Kind of
    tkCaret:
      begin
        Advance(P);
        ParseTypeSpec(P);
      end;

    tkArray:
      begin
        Advance(P);
        if P.Current.Kind = tkOf then
        begin
          { Відкритий масив `array of T` (параметр): кодогенератор відхиляє. }
          if (P.Ast <> nil) and (NodeId <> KISTOCHKA_AST_NO_NODE) then
            P.Ast^.Nodes[NodeId].Value := KISTOCHKA_ARRAY_OPEN;
          Advance(P);
          ParseTypeSpec(P);
        end
        else
        begin
          Expect(P, tkLBracket);
          ParseArrayBounds(P, NodeId);
          Expect(P, tkRBracket);
          Expect(P, tkOf);
          ParseTypeSpec(P);
        end;
      end;

    tkRecord:
      begin
        Advance(P);
        ParseRecordFields(P);
        Expect(P, tkEnd);
      end;

    { Packed layout is a distinct source property, retained in the AST node's
      OperatorCode (tkPacked) rather than silently degrading to a normal record. }
    tkPacked:
      begin
        Advance(P);
        Expect(P, tkRecord);
        ParseRecordFields(P);
        Expect(P, tkEnd);
      end;

    tkSet:
      begin
        Advance(P);
        Expect(P, tkOf);
        ParseTypeSpec(P);
      end;

    tkLParen:
      begin
        Advance(P);
        ExpectIdentifier(P);
        while not P.Failed and (P.Current.Kind = tkComma) do
        begin
          Advance(P);
          ExpectIdentifier(P);
        end;
        Expect(P, tkRParen);
      end;

    { Тип-підпрограма: function(...): T; procedure(...). Змінні й поля такого типу
      кодогенератор поки відхиляє. }
    tkProcedure, tkFunction:
      begin
        IsFunctionType := P.Current.Kind = tkFunction;
        Advance(P);
        ParseParameters(P);
        if IsFunctionType then
        begin
          Expect(P, tkColon);
          ParseTypeSpec(P);
        end;
        { Конвенція виклику в процедурному типі: `T = function(...): B; cdecl;`
          Тіло не генерується, тож директива лише позначає підпис -
          межу сумісності перевіряє ProceduralDesc. }
        if (P.Ast <> nil) and (NodeId <> KISTOCHKA_AST_NO_NODE) and
           (AsmTokenIsWord(P, P.Current, 'cdecl') or
            AsmTokenIsWord(P, P.Current, 'ms_abi_default') or
            AsmTokenIsWord(P, P.Current, 'ms_abi_cdecl')) then
        begin
          if AsmTokenIsWord(P, P.Current, 'cdecl') then
            P.Ast^.Nodes[NodeId].Value :=
              P.Ast^.Nodes[NodeId].Value or KISTOCHKA_ROUTINE_CDECL
          else
            P.Ast^.Nodes[NodeId].Value :=
              P.Ast^.Nodes[NodeId].Value or KISTOCHKA_ROUTINE_MS_ABI;
          Advance(P);
        end;
      end;

    tkIdentifier:
      ExpectIdentifier(P);

    tkByte, tkWord, tkLongWord, tkQWord, tkLongInt,
    tkInt64, tkBoolean, tkChar, tkPointer, tkPtrUInt, tkStringType:
      ConsumeBuiltinTypeToken(P, NodeId);
  else
    SetFailure(P, peExpectedType);
  end;

  AstLeave(P, NodeId, PreviousParent);
  Dec(P.Depth);
end;

{ initialization/finalization - слова секцій модуля, а не імена оголошень. }
function IsUnitSectionWord(const P: TParser): Boolean;
begin
  IsUnitSectionWord := AsmTokenIsWord(P, P.Current, 'initialization') or
    AsmTokenIsWord(P, P.Current, 'finalization');
end;

{ Чи всередині дужок, що починаються з поточної '(' , є кома верхнього
  рівня. Потрібно, щоб відрізнити список елементів сталого масиву
  `(a, b, c)` від звичайного виразу в дужках `(a + b) * c`, коли тип
  записано іменем, а не `array[..]` inline. }
function ParenHoldsComma(const P: TParser): Boolean;
var
  I, Depth: LongInt;
  C: Char;
  InString: Boolean;
begin
  ParenHoldsComma := False;
  if P.Current.Kind <> tkLParen then
    Exit;
  I := P.Current.Offset;
  Depth := 0;
  InString := False;
  while I < P.Lexer.SourceLength do
  begin
    C := P.Lexer.Source[I];
    if InString then
    begin
      if C = '''' then
        InString := False;
    end
    else if C = '''' then
      InString := True
    else if C = '(' then
      Inc(Depth)
    else if C = ')' then
    begin
      Dec(Depth);
      if Depth = 0 then
        Exit;
    end
    else if (C = ',') and (Depth = 1) then
    begin
      ParenHoldsComma := True;
      Exit;
    end;
    Inc(I);
  end;
end;

{ Чи в дужках, що починаються з поточної `(`, запис-стала: перший
  елемент має вигляд `ім'я :`. Скануємо текст так само, як ParenHoldsComma:
  на глибині 1 шукаємо перше, що не є пробілом, - якщо це ідентификатор,
  а за ним (крізь пробіли) `:`, то це поле запису.
  `(Code: $2500; L: 1)` - так, `(a + b)` і `(1, 2)` - ні. }
function ParenHoldsFieldColon(const P: TParser): Boolean;
var
  I: LongInt;
  C: Char;
begin
  ParenHoldsFieldColon := False;
  if P.Current.Kind <> tkLParen then
    Exit;
  I := P.Current.Offset + 1;
  while (I < P.Lexer.SourceLength) and (P.Lexer.Source[I] in [' ', #9, #10, #13]) do
    Inc(I);
  if I >= P.Lexer.SourceLength then
    Exit;
  C := P.Lexer.Source[I];
  if not (C in ['A'..'Z', 'a'..'z', '_']) then
    Exit;
  while (I < P.Lexer.SourceLength) and
        (P.Lexer.Source[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
    Inc(I);
  while (I < P.Lexer.SourceLength) and (P.Lexer.Source[I] in [' ', #9, #10, #13]) do
    Inc(I);
  ParenHoldsFieldColon := (I < P.Lexer.SourceLength) and
    (P.Lexer.Source[I] = ':');
end;

{ Елемент сталої-масиву: звичайний вираз або запис-стала
  `(Поле: вираз; Поле: вираз)`.

  Стіна: ui/src/vy_cells.pas:133 - `BoxDefs: array[0..43] of TBoxDef =
  ((Code: $2500; L: 1; ...), ...)`. До цього дужки в сталій розумілися лише
  як вираз або список елементів масиву, тож `Code:` після `(` давало
  peUnexpectedToken.

  Запис-стала - вузол akExpression, діти якого - пари akConstDeclaration:
  ім'я поля й вираз значення. Розкладку запису знає кодогенератор, тож
  парсер лише зберігає імена. }
procedure ParseConstArrayElement(var P: TParser);
var
  NodeId, PreviousParent, FieldId, FieldPreviousParent: TAstNodeId;
begin
  if (P.Current.Kind = tkLParen) and ParenHoldsFieldColon(P) then
  begin
    AstEnter(P, akExpression, NodeId, PreviousParent);
    Advance(P);
    while not P.Failed and (P.Current.Kind = tkIdentifier) do
    begin
      AstEnter(P, akConstDeclaration, FieldId, FieldPreviousParent);
      ExpectIdentifier(P);
      Expect(P, tkColon);
      ParseExpression(P);
      AstLeave(P, FieldId, FieldPreviousParent);
      { Крапка з комою після останнього поля не обов'язкова. }
      if not Accept(P, tkSemicolon) then
        Break;
    end;
    Expect(P, tkRParen);
    AstLeave(P, NodeId, PreviousParent);
  end
  else if (P.Current.Kind = tkLParen) and ParenHoldsComma(P) then
  begin
    { Вкладений сталий масив: ((0, 32, ...), (...)) - багатовимірна стала.
      Вузол той самий akExpression, що й у зовнішнього масиву, тож
      розкладку знає кодогенератор. }
    AstEnter(P, akExpression, NodeId, PreviousParent);
    Advance(P);
    ParseConstArrayElement(P);
    while not P.Failed and (P.Current.Kind = tkComma) do
    begin
      Advance(P);
      ParseConstArrayElement(P);
    end;
    Expect(P, tkRParen);
    AstLeave(P, NodeId, PreviousParent);
  end
  else
    ParseExpression(P);
end;

procedure ParseConstSection(var P: TParser);
var
  NodeId, PreviousParent, DeclId, DeclPreviousParent: TAstNodeId;
  IsArrayType: Boolean;
begin
  AstEnter(P, akConstSection, NodeId, PreviousParent);
  Advance(P);
  while not P.Failed and (P.Current.Kind = tkIdentifier) and
        not IsUnitSectionWord(P) do
  begin
    AstEnter(P, akConstDeclaration, DeclId, DeclPreviousParent);
    ExpectIdentifier(P);
    { Типізована константа `C: T = v`: тип стає дочірнім вузлом, кодогенератор відмовляє. }
    IsArrayType := False;
    if Accept(P, tkColon) then
    begin
      IsArrayType := P.Current.Kind = tkArray;
      ParseTypeSpec(P);
    end;
    Expect(P, tkEqual);
    { Іменований тип, що виявиться масивом: `TPattern = array[..]`.
      Без цього `const X: TPattern = (0, 0, ...)` падало на комі.
      Розгляд - уже після `=`, коли поточна лексема справді `(`. }
    if not IsArrayType then
      IsArrayType := ParenHoldsComma(P);
    if IsArrayType and (P.Current.Kind = tkLParen) then
    begin
      { Сталий масив: (e1, e2, ...) - кожен елемент окремим виразом після типу. }
      Advance(P);
      ParseConstArrayElement(P);
      while not P.Failed and (P.Current.Kind = tkComma) do
      begin
        Advance(P);
        ParseConstArrayElement(P);
      end;
      Expect(P, tkRParen);
    end
    else
      ParseExpression(P);
    Expect(P, tkSemicolon);
    AstLeave(P, DeclId, DeclPreviousParent);
  end;
  AstLeave(P, NodeId, PreviousParent);
end;

procedure ParseTypeSection(var P: TParser);
var
  NodeId, PreviousParent, DeclId, DeclPreviousParent: TAstNodeId;
begin
  AstEnter(P, akTypeSection, NodeId, PreviousParent);
  Advance(P);
  while not P.Failed and (P.Current.Kind = tkIdentifier) and
        not IsUnitSectionWord(P) do
  begin
    AstEnter(P, akTypeDeclaration, DeclId, DeclPreviousParent);
    ExpectIdentifier(P);
    Expect(P, tkEqual);
    { `T = type Byte;` - окремий тип з тим самим представленням. }
    if P.Current.Kind = tkType then
      Advance(P);
    ParseTypeSpec(P);
    Expect(P, tkSemicolon);
    { `T = function(...): B; cdecl;` - конвенція після крапки з комою,
      як пише FPC. Позначаємо вузол типу; межу сумісності перевіряє
      ProceduralDesc. }
    if (not P.Failed) and (P.Ast <> nil) and
       (AsmTokenIsWord(P, P.Current, 'cdecl') or
        AsmTokenIsWord(P, P.Current, 'ms_abi_default') or
        AsmTokenIsWord(P, P.Current, 'ms_abi_cdecl')) and
       (P.Ast^.Nodes[DeclId].LastChild >= 0) then
    begin
      if AsmTokenIsWord(P, P.Current, 'cdecl') then
        P.Ast^.Nodes[P.Ast^.Nodes[DeclId].LastChild].Value :=
          P.Ast^.Nodes[P.Ast^.Nodes[DeclId].LastChild].Value or
          KISTOCHKA_ROUTINE_CDECL
      else
        P.Ast^.Nodes[P.Ast^.Nodes[DeclId].LastChild].Value :=
          P.Ast^.Nodes[P.Ast^.Nodes[DeclId].LastChild].Value or
          KISTOCHKA_ROUTINE_MS_ABI;
      Advance(P);
      Expect(P, tkSemicolon);
    end;
    AstLeave(P, DeclId, DeclPreviousParent);
  end;
  AstLeave(P, NodeId, PreviousParent);
end;

procedure ParseVarSection(var P: TParser);
var
  NodeId, PreviousParent, DeclId, DeclPreviousParent: TAstNodeId;
begin
  AstEnter(P, akVarSection, NodeId, PreviousParent);
  Advance(P);
  while not P.Failed and (P.Current.Kind = tkIdentifier) and
        not IsUnitSectionWord(P) do
  begin
    AstEnter(P, akVariableDeclaration, DeclId, DeclPreviousParent);
    ParseIdentifierList(P);
    Expect(P, tkColon);
    ParseTypeSpec(P);
    { Global initializers run at startup; local ones run on each
      routine entry. Preserve each expression as a normal AST child. }
    if Accept(P, tkEqual) then
      ParseExpression(P);
    Expect(P, tkSemicolon);
    if not P.Failed and (AsmTokenIsWord(P, P.Current, 'export') or
       AsmTokenIsWord(P, P.Current, 'public')) then
    begin
      if (P.Ast <> nil) and (DeclId <> KISTOCHKA_AST_NO_NODE) then
        P.Ast^.Nodes[DeclId].Value := KISTOCHKA_VAR_EXPORT;
      Advance(P);
      if AsmTokenIsWord(P, P.Current, 'name') then
      begin
        Advance(P);
        Expect(P, tkString);
      end;
      Expect(P, tkSemicolon);
    end;
    AstLeave(P, DeclId, DeclPreviousParent);
  end;
  AstLeave(P, NodeId, PreviousParent);
end;
procedure ParseParameters(var P: TParser);
var
  ContinueParameters, Untyped: Boolean;
  NodeId, PreviousParent: TAstNodeId;
begin
  if not Accept(P, tkLParen) then
    Exit;
  ContinueParameters := P.Current.Kind <> tkRParen;
  while ContinueParameters and not P.Failed do
  begin
    AstEnter(P, akParameter, NodeId, PreviousParent);
    Untyped := (P.Current.Kind = tkVar) or (P.Current.Kind = tkConst) or
      (P.Current.Kind = tkOut);
    if (P.Current.Kind = tkConst) or (P.Current.Kind = tkVar) or
       (P.Current.Kind = tkOut) then
      Advance(P);
    ParseIdentifierList(P);
    { var X без типу: нетипізований параметр; кодогенератор його відхиляє. }
    if Untyped and (P.Current.Kind <> tkColon) then
    begin
      if (P.Ast <> nil) and (NodeId <> KISTOCHKA_AST_NO_NODE) then
        P.Ast^.Nodes[NodeId].Value := KISTOCHKA_PARAM_UNTYPED;
    end
    else
    begin
      Expect(P, tkColon);
      ParseTypeSpec(P);
    end;
    AstLeave(P, NodeId, PreviousParent);
    if P.Current.Kind = tkSemicolon then
      Advance(P)
    else
      ContinueParameters := False;
  end;
  Expect(P, tkRParen);
end;

function AsmTokenIsWord(const P: TParser; const Token: TToken;
  Expected: PChar): Boolean;
var
  I, ExpectedLength: LongInt;
  A, B: Char;
begin
  AsmTokenIsWord := False;
  { Швидка відмова за першою літерою - той самий прийом, що й у
    WordIsAt лексера. Ланцюжки IsAsmNoOperandInstruction та
    IsAsmBinaryInstruction перебирають до 48 кандидатів на кожен токен
    асемблера, і кожен кандидат спершу сканував свій літерал до #0, щоб
    дізнатися довжину (2 939 200 викликів на 400 розборів
    kernel/src/wsm.kernel_irq.pas, 14 % часу розбору за gprof). Перша
    літера збігається у ~1/26 кандидатів, тож для решти скан літерала не
    потрібен зовсім: одне завантаження байта джерела й одне порівняння.
    Тіло нижче не змінене: перша літера в циклі перевіряється ще раз, і
    на тих кандидатах, що дожили, це те саме порівняння, що й раніше.
    Token.Length > 0 - щоб читати байт джерела лише тоді, коли він
    справді належить лексемі: порожня лексема йде старим шляхом і
    повертає те саме, що й доти. }
  if Token.Length > 0 then
  begin
    if (Token.Offset < 0) or
       (Token.Offset + Token.Length > P.Lexer.SourceLength) then
      Exit;
    A := P.Lexer.Source[Token.Offset];
    B := Expected[0];
    if (A >= 'A') and (A <= 'Z') then
      A := Chr(Ord(A) + 32);
    if (B >= 'A') and (B <= 'Z') then
      B := Chr(Ord(B) + 32);
    if A <> B then
      Exit;
  end;
  ExpectedLength := 0;
  while Expected[ExpectedLength] <> #0 do
    Inc(ExpectedLength);
  if (Token.Length <> ExpectedLength) or
     (Token.Offset < 0) or
     (Token.Offset + Token.Length > P.Lexer.SourceLength) then
    Exit;
  for I := 0 to ExpectedLength - 1 do
  begin
    A := P.Lexer.Source[Token.Offset + I];
    B := Expected[I];
    if (A >= 'A') and (A <= 'Z') then
      A := Chr(Ord(A) + 32);
    if (B >= 'A') and (B <= 'Z') then
      B := Chr(Ord(B) + 32);
    if A <> B then
      Exit;
  end;
  AsmTokenIsWord := True;
end;

function IsAsmOperandAtom(const P: TParser): Boolean;
begin
  IsAsmOperandAtom := (P.Current.Kind = tkIdentifier) or
    (P.Current.Kind = tkInteger);
end;

function IsAsmNoOperandInstruction(const P: TParser): Boolean;
begin
  IsAsmNoOperandInstruction :=
    AsmTokenIsWord(P, P.Current, 'cli') or
    AsmTokenIsWord(P, P.Current, 'sti') or
    AsmTokenIsWord(P, P.Current, 'hlt') or
    AsmTokenIsWord(P, P.Current, 'pause') or
    AsmTokenIsWord(P, P.Current, 'cld') or
    AsmTokenIsWord(P, P.Current, 'ret') or
    AsmTokenIsWord(P, P.Current, 'iretq') or
    AsmTokenIsWord(P, P.Current, 'cpuid') or
    AsmTokenIsWord(P, P.Current, 'xgetbv') or
    AsmTokenIsWord(P, P.Current, 'rdtsc') or
    AsmTokenIsWord(P, P.Current, 'rdtscp') or
    AsmTokenIsWord(P, P.Current, 'syscall') or
    AsmTokenIsWord(P, P.Current, 'rdmsr') or
    AsmTokenIsWord(P, P.Current, 'wrmsr') or
    AsmTokenIsWord(P, P.Current, 'wbinvd') or
    AsmTokenIsWord(P, P.Current, 'vmlaunch') or
    AsmTokenIsWord(P, P.Current, 'vmresume') or
    AsmTokenIsWord(P, P.Current, 'vmxoff');
end;

{ Пам'ятевий операнд Intel: [rax], [rip + Символ], [rbx + 8]. Лише розбір:
  кодогенератор поки відмовляє для lea/lidt/lgdt. }
procedure ParseAsmMemoryOperand(var P: TParser; Line: LongInt);
begin
  Expect(P, tkLBracket);
  while not P.Failed and (P.Current.Kind <> tkRBracket) do
  begin
    if (P.Current.Line = Line) and
       (P.Current.Kind in [tkIdentifier, tkInteger, tkPlus, tkMinus, tkStar, tkAt]) then
      Advance(P)
    else
      SetFailure(P, peUnexpectedToken);
  end;
  Expect(P, tkRBracket);
end;

function IsAsmGenericInstruction(const P: TParser): Boolean;
begin
  IsAsmGenericInstruction :=
    AsmTokenIsWord(P, P.Current, 'push') or AsmTokenIsWord(P, P.Current, 'pop') or
    AsmTokenIsWord(P, P.Current, 'add') or AsmTokenIsWord(P, P.Current, 'sub') or
    AsmTokenIsWord(P, P.Current, 'or') or AsmTokenIsWord(P, P.Current, 'test') or
    AsmTokenIsWord(P, P.Current, 'inc') or AsmTokenIsWord(P, P.Current, 'dec') or
    AsmTokenIsWord(P, P.Current, 'cmp') or AsmTokenIsWord(P, P.Current, 'movzx') or
    AsmTokenIsWord(P, P.Current, 'movsx') or AsmTokenIsWord(P, P.Current, 'jz') or
    AsmTokenIsWord(P, P.Current, 'jnz') or AsmTokenIsWord(P, P.Current, 'je') or
    AsmTokenIsWord(P, P.Current, 'jne') or AsmTokenIsWord(P, P.Current, 'jae') or
    AsmTokenIsWord(P, P.Current, 'jb') or AsmTokenIsWord(P, P.Current, 'jbe') or
    AsmTokenIsWord(P, P.Current, 'ja') or AsmTokenIsWord(P, P.Current, 'jl') or
    AsmTokenIsWord(P, P.Current, 'jg') or AsmTokenIsWord(P, P.Current, 'jle') or
    AsmTokenIsWord(P, P.Current, 'jge') or AsmTokenIsWord(P, P.Current, 'pushfq') or
    AsmTokenIsWord(P, P.Current, 'popfq') or AsmTokenIsWord(P, P.Current, 'shl') or
    AsmTokenIsWord(P, P.Current, 'shr') or AsmTokenIsWord(P, P.Current, 'not') or
    AsmTokenIsWord(P, P.Current, 'neg') or AsmTokenIsWord(P, P.Current, 'nop') or
    AsmTokenIsWord(P, P.Current, 'ltr') or AsmTokenIsWord(P, P.Current, 'seta') or
    AsmTokenIsWord(P, P.Current, 'vmxon') or AsmTokenIsWord(P, P.Current, 'vmclear') or
    AsmTokenIsWord(P, P.Current, 'vmptrld');
end;

{ Один Intel-операнд: [-]число/ім'я, @мітка, [пам'ять], qword ptr [пам'ять]. }
procedure ParseAsmOperand(var P: TParser; Line: LongInt);
begin
  if P.Failed then
    Exit;
  if P.Current.Line <> Line then
  begin
    SetFailure(P, peUnexpectedToken);
    Exit;
  end;
  if P.Current.Kind = tkMinus then
    Advance(P);
  while not P.Failed and (P.Current.Line = Line) and
    ((P.Current.Kind in [tkByte, tkWord, tkLongWord, tkQWord]) or
     AsmTokenIsWord(P, P.Current, 'dword') or
     AsmTokenIsWord(P, P.Current, 'ptr')) do
    Advance(P);
  if P.Failed then
    Exit;
  if P.Current.Kind = tkLBracket then
    ParseAsmMemoryOperand(P, Line)
  else if P.Current.Kind = tkAt then
  begin
    Advance(P);
    if (P.Current.Kind <> tkIdentifier) or (P.Current.Line <> Line) then
      SetFailure(P, peUnexpectedToken)
    else
      Advance(P);
  end
  else if IsAsmOperandAtom(P) then
    Advance(P)
  else
    SetFailure(P, peUnexpectedToken);
end;

procedure ParseAssemblerStatement(var P: TParser);
var
  NodeId, PreviousParent: TAstNodeId;
  InstructionLine, InstructionCount: LongInt;
begin
  AstEnter(P, akAssemblerStatement, NodeId, PreviousParent);
  Expect(P, tkAsm);
  InstructionCount := 0;

  while not P.Failed and (P.Current.Kind <> tkEnd) do
  begin
    InstructionLine := P.Current.Line;

    { Local labels are deliberately limited to a standalone @name: line. }
    if P.Current.Kind = tkAt then
    begin
      Advance(P);
      if (P.Current.Kind <> tkIdentifier) or
         (P.Current.Line <> InstructionLine) then
        SetFailure(P, peUnexpectedToken)
      else
        Advance(P);
      if not P.Failed then
      begin
        if (P.Current.Kind <> tkColon) or
           (P.Current.Line <> InstructionLine) then
          SetFailure(P, peUnexpectedToken)
        else
          Advance(P);
      end;
      if not P.Failed and (P.Current.Kind <> tkEnd) and
         (P.Current.Line = InstructionLine) then
        SetFailure(P, peUnexpectedToken);
    end
    else if (P.Current.Kind = tkIdentifier) or (P.Current.Kind = tkAnd) or
            (P.Current.Kind = tkOut) or (P.Current.Kind = tkIn) or (P.Current.Kind = tkXor) or
            (P.Current.Kind = tkOr) or (P.Current.Kind = tkShl) or
            (P.Current.Kind = tkShr) or (P.Current.Kind = tkNot) then
    begin
      if AsmTokenIsWord(P, P.Current, 'jmp') then
      begin
        Advance(P);
        if (P.Current.Kind = tkIdentifier) and
           (P.Current.Line = InstructionLine) then
          Advance(P)             { jmp Символ }
        else if (P.Current.Kind <> tkAt) or
           (P.Current.Line <> InstructionLine) then
          SetFailure(P, peUnexpectedToken)
        else
        begin
          Advance(P);
          if (P.Current.Kind <> tkIdentifier) or
             (P.Current.Line <> InstructionLine) then
            SetFailure(P, peUnexpectedToken)
          else
            Advance(P);
        end;
      end
      else if AsmTokenIsWord(P, P.Current, 'call') then
      begin
        Advance(P);
        if (P.Current.Kind <> tkIdentifier) or
           (P.Current.Line <> InstructionLine) then
          SetFailure(P, peUnexpectedToken)
        else
          Advance(P);
      end
      else if AsmTokenIsWord(P, P.Current, 'mov') or
              AsmTokenIsWord(P, P.Current, 'xor') or
              AsmTokenIsWord(P, P.Current, 'and') or
              AsmTokenIsWord(P, P.Current, 'in') or
              AsmTokenIsWord(P, P.Current, 'out') then
      begin
        { Intel-операнди: регістр/ім'я, число (в т.ч. від'ємне), [пам'ять],
          qword ptr [пам'ять]. Кодогенератор приймає вужче й відмовляє решті. }
        Advance(P);
        ParseAsmOperand(P, InstructionLine);
        if not P.Failed then
        begin
          if (P.Current.Kind <> tkComma) or
             (P.Current.Line <> InstructionLine) then
            SetFailure(P, peUnexpectedToken)
          else
            Advance(P);
        end;
        if not P.Failed then
          ParseAsmOperand(P, InstructionLine);
      end
      else if AsmTokenIsWord(P, P.Current, 'lea') then
      begin
        Advance(P);
        if not IsAsmOperandAtom(P) or (P.Current.Line <> InstructionLine) then
          SetFailure(P, peUnexpectedToken)
        else
          Advance(P);
        if not P.Failed then
          Expect(P, tkComma);
        if not P.Failed then
          ParseAsmMemoryOperand(P, InstructionLine);
      end
      else if AsmTokenIsWord(P, P.Current, 'db') then
      begin
        { Байти інструкції напряму: db $0F, $79, $FE }
        repeat
          Advance(P);
          if (P.Current.Kind <> tkInteger) or (P.Current.Line <> InstructionLine) then
            SetFailure(P, peUnexpectedToken)
          else
            Advance(P);
        until P.Failed or (P.Current.Kind <> tkComma) or
          (P.Current.Line <> InstructionLine);
      end
      else if AsmTokenIsWord(P, P.Current, 'lidt') or
              AsmTokenIsWord(P, P.Current, 'lgdt') or
              AsmTokenIsWord(P, P.Current, 'sidt') or
              AsmTokenIsWord(P, P.Current, 'sgdt') then
      begin
        Advance(P);
        ParseAsmMemoryOperand(P, InstructionLine);
      end
      else if IsAsmGenericInstruction(P) then
      begin
        { Решта мнемонік kernel/src: до двох операндів. }
        Advance(P);
        if (P.Current.Line = InstructionLine) and (P.Current.Kind <> tkEnd) then
        begin
          ParseAsmOperand(P, InstructionLine);
          if not P.Failed and (P.Current.Kind = tkComma) and
             (P.Current.Line = InstructionLine) then
          begin
            Advance(P);
            ParseAsmOperand(P, InstructionLine);
          end;
        end;
      end
      else if IsAsmNoOperandInstruction(P) then
        Advance(P)
      else
        SetFailure(P, peUnexpectedToken);

      if not P.Failed and (P.Current.Kind <> tkEnd) and
         (P.Current.Line = InstructionLine) then
        SetFailure(P, peUnexpectedToken);
    end
    else
      SetFailure(P, peUnexpectedToken);

    Inc(InstructionCount);
  end;

  if not P.Failed and (InstructionCount = 0) and not P.Lexer.AsmModeAtt then
    SetFailure(P, peExpectedStatement);
  Expect(P, tkEnd);
  { Список зіпсованих регістрів `end ['EAX', ...]` потрібен лише розподільнику
    регістрів FPC; Кісточка не тримає значень у регістрах поза асемблером. }
  if not P.Failed and (P.Current.Kind = tkLBracket) then
  begin
    Advance(P);
    while not P.Failed and (P.Current.Kind = tkString) do
    begin
      Advance(P);
      if P.Current.Kind = tkComma then
        Advance(P);
    end;
    Expect(P, tkRBracket);
  end;
  AstLeave(P, NodeId, PreviousParent);
end;

procedure ParseCompound(var P: TParser);
var
  NodeId, PreviousParent: TAstNodeId;
begin
  AstEnter(P, akCompoundStatement, NodeId, PreviousParent);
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
  AstLeave(P, NodeId, PreviousParent);
end;

procedure ParseRoutine(var P: TParser; BodyAllowed: Boolean);
var
  IsFunction, IsExternal, IsPublic: Boolean;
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
  IsExternal := False;

  AstEnter(P, akRoutineDeclaration, NodeId, PreviousParent);
  IsFunction := P.Current.Kind = tkFunction;
  Advance(P);
  ExpectIdentifier(P);
  ParseParameters(P);
  if IsFunction then
  begin
    Expect(P, tkColon);
    ParseTypeSpec(P);
  end;
  { `inline` буває й перед крапкою з комою: `function F: Char inline;`. FPC
    приймає обидві форми, тож приймаємо теж - семантично модифікатор
    нічого не міняє, кодогенератор його й далі ігнорує. }
  if not P.Failed and AsmTokenIsWord(P, P.Current, 'inline') then
    Advance(P);
  Expect(P, tkSemicolon);

  { Конвенції виклику й inline: парсер їх приймає й записує, а кодогенератор
    відмовляє для cdecl/stdcall (ABI ще не реалізовано) і ігнорує inline. }
  while not P.Failed and
    (AsmTokenIsWord(P, P.Current, 'cdecl') or
     AsmTokenIsWord(P, P.Current, 'stdcall') or
     AsmTokenIsWord(P, P.Current, 'ms_abi_default') or
     AsmTokenIsWord(P, P.Current, 'ms_abi_cdecl') or
     AsmTokenIsWord(P, P.Current, 'inline') or
     AsmTokenIsWord(P, P.Current, 'public') or
     AsmTokenIsWord(P, P.Current, 'export') or
     AsmTokenIsWord(P, P.Current, 'external') or
     AsmTokenIsWord(P, P.Current, 'forward') or
     AsmTokenIsWord(P, P.Current, 'assembler') or
     AsmTokenIsWord(P, P.Current, 'nostackframe') or
     (P.Current.Kind = tkLBracket)) do
  begin
    if AsmTokenIsWord(P, P.Current, 'assembler') or
       AsmTokenIsWord(P, P.Current, 'nostackframe') then
    begin
      { Порядок модифікаторів вільний: assembler; nostackframe; public name '..'; }
      if not (P.Lexer.AsmModeIntel or P.Lexer.AsmModeAtt) then
        SetFailure(P, peForbiddenConstruct)
      else
      begin
        Advance(P);
        Expect(P, tkSemicolon);
      end;
      Continue;
    end;
    if P.Current.Kind = tkLBracket then
    begin
      { [public, alias: 'sym']: той самий символ для лінкера. }
      if (P.Ast <> nil) and (NodeId <> KISTOCHKA_AST_NO_NODE) then
        P.Ast^.Nodes[NodeId].Value :=
          P.Ast^.Nodes[NodeId].Value or KISTOCHKA_ROUTINE_EXPORT;
      Advance(P);
      while not P.Failed and (P.Current.Kind <> tkRBracket) do
      begin
        if AsmTokenIsWord(P, P.Current, 'alias') then
        begin
          { alias дає підпрограмі друге ім'я символом для лінкера, як
            public name, але не замінює її власне ім'я виклику. }
          Advance(P);
          if P.Current.Kind = tkColon then
            Advance(P);
          if P.Current.Kind <> tkString then
            SetFailure(P, peUnexpectedToken)
          else
          begin
            if (P.Ast <> nil) and (NodeId <> KISTOCHKA_AST_NO_NODE) then
            begin
              P.Ast^.Nodes[NodeId].Value :=
                P.Ast^.Nodes[NodeId].Value or KISTOCHKA_ROUTINE_PUBLIC_NAME or
                KISTOCHKA_ROUTINE_ALIAS;
              P.Ast^.Nodes[NodeId].ExportNameOffset := P.Current.Offset;
              P.Ast^.Nodes[NodeId].ExportNameLength := Word(P.Current.Length);
            end;
            Advance(P);
          end;
        end
        else if (P.Current.Kind = tkIdentifier) or (P.Current.Kind = tkString) or
           (P.Current.Kind = tkComma) or (P.Current.Kind = tkColon) then
          Advance(P)
        else
          SetFailure(P, peUnexpectedToken);
      end;
      Expect(P, tkRBracket);
      Expect(P, tkSemicolon);
      Continue;
    end;
    if AsmTokenIsWord(P, P.Current, 'forward') then
    begin
      { forward: заголовок зараз, тіло далі; виклики до тіла виправляються. }
      if (P.Ast <> nil) and (NodeId <> KISTOCHKA_AST_NO_NODE) then
        P.Ast^.Nodes[NodeId].Value :=
          P.Ast^.Nodes[NodeId].Value or KISTOCHKA_ROUTINE_FORWARD;
      IsExternal := True;
      Advance(P);
      Expect(P, tkSemicolon);
      Continue;
    end;
    if AsmTokenIsWord(P, P.Current, 'external') then
    begin
      { external name 'sym': підпрограма без тіла, символ дає лінкер. }
      if (P.Ast <> nil) and (NodeId <> KISTOCHKA_AST_NO_NODE) then
        P.Ast^.Nodes[NodeId].Value :=
          P.Ast^.Nodes[NodeId].Value or KISTOCHKA_ROUTINE_EXTERNAL;
      IsExternal := True;
      Advance(P);
      { external 'c' name 'time': перед name може стояти ім'я бібліотеки
        рядком (external 'c'). Власний образ зовнішніх бібліотек не лінкує,
        тож ім'я лише приймається, а виклик відхилить кодогенератор. }
      { Ім'я бібліотеки буває з одного символа (external 'c'): лексер дає
        його токеном символьного літерала, а не рядка. }
      if (P.Current.Kind = tkString) or (P.Current.Kind = tkCharacter) then
        Advance(P);
      if AsmTokenIsWord(P, P.Current, 'name') then
      begin
        Advance(P);
        if P.Current.Kind <> tkString then
          SetFailure(P, peUnexpectedToken)
        else
        begin
          { Той самий span, що й у public name: кодогенератор звіряє
            символ, бо зовнішніх символів власний образ не лінкує. }
          if (P.Ast <> nil) and (NodeId <> KISTOCHKA_AST_NO_NODE) then
          begin
            P.Ast^.Nodes[NodeId].ExportNameOffset := P.Current.Offset;
            P.Ast^.Nodes[NodeId].ExportNameLength := Word(P.Current.Length);
          end;
          Advance(P);
        end;
      end;
      Expect(P, tkSemicolon);
      Continue;
    end;
    if AsmTokenIsWord(P, P.Current, 'public') or
       AsmTokenIsWord(P, P.Current, 'export') then
    begin
      IsPublic := AsmTokenIsWord(P, P.Current, 'public');
      if (P.Ast <> nil) and (NodeId <> KISTOCHKA_AST_NO_NODE) then
        P.Ast^.Nodes[NodeId].Value :=
          P.Ast^.Nodes[NodeId].Value or KISTOCHKA_ROUTINE_EXPORT;
      Advance(P);
      if AsmTokenIsWord(P, P.Current, 'name') then
      begin
        Advance(P);
        if P.Current.Kind <> tkString then
          SetFailure(P, peUnexpectedToken)
        else
        begin
          if IsPublic and (P.Ast <> nil) and
             (NodeId <> KISTOCHKA_AST_NO_NODE) then
          begin
            P.Ast^.Nodes[NodeId].Value :=
              P.Ast^.Nodes[NodeId].Value or KISTOCHKA_ROUTINE_PUBLIC_NAME;
            P.Ast^.Nodes[NodeId].ExportNameOffset := P.Current.Offset;
            P.Ast^.Nodes[NodeId].ExportNameLength := Word(P.Current.Length);
          end;
          Advance(P);
        end;
      end;
      Expect(P, tkSemicolon);
      Continue;
    end;
    if P.Ast <> nil then
    begin
      if AsmTokenIsWord(P, P.Current, 'cdecl') then
        P.Ast^.Nodes[NodeId].Value :=
          P.Ast^.Nodes[NodeId].Value or KISTOCHKA_ROUTINE_CDECL
      else if AsmTokenIsWord(P, P.Current, 'stdcall') then
        P.Ast^.Nodes[NodeId].Value :=
          P.Ast^.Nodes[NodeId].Value or KISTOCHKA_ROUTINE_STDCALL
      else if AsmTokenIsWord(P, P.Current, 'ms_abi_default') or
              AsmTokenIsWord(P, P.Current, 'ms_abi_cdecl') then
        P.Ast^.Nodes[NodeId].Value :=
          P.Ast^.Nodes[NodeId].Value or KISTOCHKA_ROUTINE_MS_ABI
      else
        P.Ast^.Nodes[NodeId].Value :=
          P.Ast^.Nodes[NodeId].Value or KISTOCHKA_ROUTINE_INLINE;
    end;
    Advance(P);
    Expect(P, tkSemicolon);
  end;


  if BodyAllowed and not IsExternal and not P.Failed then
  begin
    if P.Current.Kind = tkAsm then
    begin
      ParseAssemblerStatement(P);
      Expect(P, tkSemicolon);
    end
    else
    begin
      ParseDeclarations(P, True);
      ParseCompound(P);
      Expect(P, tkSemicolon);
    end;
  end;
  AstLeave(P, NodeId, PreviousParent);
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

{ Селектори після імені чи виклику: .поле, [індекс], ^ }
procedure ParseSelectors(var P: TParser);
begin
  while not P.Failed do
  begin
    if P.Current.Kind = tkDot then
    begin
      Advance(P);
      ExpectIdentifier(P);
    end
    else if P.Current.Kind = tkLBracket then
    begin
      Advance(P);
      ParseExpression(P);
      while not P.Failed and (P.Current.Kind = tkComma) do
      begin
        Advance(P);
        ParseExpression(P);
      end;
      Expect(P, tkRBracket);
    end
    else if P.Current.Kind = tkCaret then
      Advance(P)
    else
      Exit;
  end;
end;

procedure ParseDesignator(var P: TParser);
begin
  ExpectIdentifier(P);
  ParseSelectors(P);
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

procedure ParseFactorBody(var P: TParser);
var
  NodeId, PreviousParent: TAstNodeId;
begin
  if P.Failed then
    Exit;

  case P.Current.Kind of
    tkLBracket:
      begin
        { Конструктор множини: [a, b, c], [lo..hi] або []. }
        PreviousParent := P.AstParent;
        AstEnter(P, akSetLiteral, NodeId, PreviousParent);
        Advance(P);
        while not P.Failed and (P.Current.Kind <> tkRBracket) do
        begin
          ParseExpression(P);
          if not P.Failed and (P.Current.Kind = tkRange) then
          begin
            Advance(P);
            ParseExpression(P);
          end;
          if not P.Failed and (P.Current.Kind = tkComma) then
          begin
            Advance(P);
            if not P.Failed and (P.Current.Kind = tkRBracket) then
              SetFailure(P, peUnexpectedToken);
          end
          else if not P.Failed and (P.Current.Kind <> tkRBracket) then
            SetFailure(P, peUnexpectedToken);
        end;
        Expect(P, tkRBracket);
        AstLeave(P, NodeId, PreviousParent);
      end;

    tkNot, tkMinus, tkPlus:
      begin
        Advance(P);
        ParseFactor(P);
      end;

    tkAt:
      begin
        Advance(P);
        ParseDesignator(P);
        if P.Current.Kind = tkLParen then
        begin
          ParseCallArguments(P);
          while not P.Failed and (P.Current.Kind = tkCaret) do
            Advance(P);
          ParseSelectors(P);         { @PHw(X)^.Поле }
        end;
      end;

    tkIdentifier:
      begin
        ParseDesignator(P);
        if P.Current.Kind = tkLParen then
        begin
          ParseCallArguments(P);
          while not P.Failed and (P.Current.Kind = tkCaret) do
            Advance(P);              { PByte(X)^ }
          ParseSelectors(P);         { PHw(X)^.Поле }
        end;
      end;

    { Приведення типу LongWord(X) або тип аргументом: High(QWord). }
    tkByte, tkWord, tkLongWord, tkQWord, tkLongInt, tkInt64,
    tkBoolean, tkChar, tkPointer, tkPtrUInt, tkStringType:
      begin
        Advance(P);
        if P.Failed then
          Exit;
        if P.Current.Kind = tkLParen then
        begin
          ParseCallArguments(P);
          while not P.Failed and (P.Current.Kind = tkCaret) do
            Advance(P);
          ParseSelectors(P);
        end
        else if P.Current.Kind <> tkRParen then
          SetFailure(P, peUnexpectedToken);
      end;

    tkInteger, tkReal, tkCharacter, tkString, tkTrue, tkFalse, tkNil:
      begin
        Advance(P);
        while (P.Current.Kind = tkString) or (P.Current.Kind = tkCharacter) do
          Advance(P);              { 'ab'#10: літерали поруч склеюються }
      end;

    tkLParen:
      begin
        Advance(P);
        ParseExpression(P);
        Expect(P, tkRParen);
        while not P.Failed and (P.Current.Kind = tkCaret) do
          Advance(P);              { (Base + Offset)^ }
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
    ((P.Current.Kind = tkStar) or (P.Current.Kind = tkSlash) or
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

procedure SetExpressionFailure(var P: TParser;
  const Error: TExpressionError);
begin
  if P.Failed then
    Exit;
  P.Failed := True;
  case Error.Code of
    epeLexical: P.Error.Code := peLexical;
    epeAstFailure: P.Error.Code := peAstFailure;
    epeNestingLimit: P.Error.Code := peNestingLimit;
  else
    P.Error.Code := peUnexpectedToken;
  end;
  P.Error.LexError := Error.LexError;
  P.Error.TokenKind := Error.TokenKind;
  P.Error.Offset := Error.Offset;
  P.Error.Line := Error.Line;
  P.Error.Column := Error.Column;
end;

procedure ParseExpression(var P: TParser);
var
  NodeId, PreviousParent, ExpressionRoot: TAstNodeId;
  ExpressionError: TExpressionError;
begin
  if P.Failed then
    Exit;

  if P.Ast <> nil then
  begin
    { AST path: continue from the current lexer state. One pass creates the
      expression tree; no source slice is lexed a second time. }
    PreviousParent := P.AstParent;
    AstEnter(P, akExpression, NodeId, PreviousParent);
    if NodeId <> KISTOCHKA_AST_NO_NODE then
      P.Ast^.Nodes[NodeId].OperatorCode := 0;
    if not P.Failed and
       not ParseExpressionAstFromLexer(P.Lexer, P.Current, P.Ast^,
         NodeId, ExpressionRoot, ExpressionError) then
      SetExpressionFailure(P, ExpressionError);
    if NodeId <> KISTOCHKA_AST_NO_NODE then
      AstLeave(P, NodeId, PreviousParent);
    Exit;
  end;

  { Syntax-only path remains allocation-free. }
  ParseSimpleExpression(P);
  if not P.Failed and (P.Current.Kind = tkIn) then
  begin
    Advance(P);
    if P.Current.Kind = tkLBracket then
    begin
      Expect(P, tkLBracket);
      while not P.Failed and (P.Current.Kind <> tkRBracket) do
      begin
        ParseSimpleExpression(P);
        if not P.Failed and (P.Current.Kind = tkRange) then
        begin
          Advance(P);
          ParseSimpleExpression(P);
        end;
        if not P.Failed and (P.Current.Kind = tkComma) then
        begin
          Advance(P);
          if not P.Failed and (P.Current.Kind = tkRBracket) then
            SetFailure(P, peUnexpectedToken);
        end
        else if not P.Failed and (P.Current.Kind <> tkRBracket) then
          SetFailure(P, peUnexpectedToken);
      end;
      Expect(P, tkRBracket);
    end
    else
      ParseSimpleExpression(P);
  end
  else if not P.Failed and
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

{ Послідовність операторів як один блок. Тіло try і блок "нарешті" - це
  два окремі вузли akCompoundStatement: інакше нащадки обох послідовностей
  злилися б в один список і межа "нарешті" загубилася б. Не ParseX, бо
  власного правила граматики не має - це та сама послідовність, лише
  загорнута. }
procedure SequenceAsCompound(var P: TParser; Terminator: TTokenKind);
var
  NodeId, PreviousParent: TAstNodeId;
begin
  AstEnter(P, akCompoundStatement, NodeId, PreviousParent);
  ParseStatementSequence(P, Terminator);
  AstLeave(P, NodeId, PreviousParent);
end;

{ Кожна гілка case - вузол akCaseArm: мітки (вирази; діапазон a..b - два
  вирази поспіль, між ними в тексті ".."), а останній нащадок - оператор. }
procedure ParseCaseLabel(var P: TParser);
begin
  ParseExpression(P);
  if not P.Failed and (P.Current.Kind = tkRange) then
  begin
    Advance(P);
    ParseExpression(P);
  end;
end;

procedure ParseCaseStatement(var P: TParser);
var
  ArmId, PreviousParent: TAstNodeId;
begin
  Advance(P);
  ParseExpression(P);
  Expect(P, tkOf);

  while not P.Failed and (P.Current.Kind <> tkEnd) and
    (P.Current.Kind <> tkElse) do
  begin
    AstEnter(P, akCaseArm, ArmId, PreviousParent);
    ParseCaseLabel(P);
    while not P.Failed and (P.Current.Kind = tkComma) do
    begin
      Advance(P);
      ParseCaseLabel(P);
    end;
    Expect(P, tkColon);
    ParseStatement(P);
    AstLeave(P, ArmId, PreviousParent);
    if P.Current.Kind = tkSemicolon then
      Advance(P)
    else if (not P.Failed) and (P.Current.Kind <> tkEnd) and
      (P.Current.Kind <> tkElse) then
      SetFailure(P, peUnexpectedToken);
  end;

  if Accept(P, tkElse) then
    ParseStatementSequence(P, tkEnd);
  Expect(P, tkEnd);
end;

{ try <оператори> finally <оператори> end.
  Винятків у підмножині немає, тож "нарешті" - це звичайна послідовність
  після тіла. `except` і `raise` лишаються забороненими лексемами: try ...
  except відхиляється на своєму токені, а не приймається мовчки. }
procedure ParseTryStatement(var P: TParser);
begin
  Expect(P, tkTry);
  SequenceAsCompound(P, tkFinally);
  Expect(P, tkFinally);
  SequenceAsCompound(P, tkEnd);
  Expect(P, tkEnd);
end;

procedure ParseStatementBody(var P: TParser);
var
  NodeId, PreviousParent: TAstNodeId;
  NodeKind: TAstNodeKind;
begin
  if P.Failed then
    Exit;

  { A compound statement owns its own node; do not wrap it twice. }
  if P.Current.Kind = tkBegin then
  begin
    ParseCompound(P);
    Exit;
  end;

  { Empty statement: if X then else ..., while Y do; }
  if (P.Current.Kind = tkElse) or (P.Current.Kind = tkSemicolon) or
     (P.Current.Kind = tkEnd) or (P.Current.Kind = tkUntil) then
  begin
    AstEnter(P, akEmptyStatement, NodeId, PreviousParent);
    AstLeave(P, NodeId, PreviousParent);
    Exit;
  end;

  if P.Current.Kind = tkAsm then
  begin
    ParseAssemblerStatement(P);
    Exit;
  end;

  { Break і Continue у FPC - не зарезервовані слова, а стандартні
    підпрограми, тож лексер лишає їх ідентифікаторами. Розпізнаємо їх тут, у
    позиції оператора: інакше вони розбиралися б як виклик невідомого імені.
    AsmTokenIsWord рахує довжину літерала циклом до #0 на кожен виклик, а
    першою ж перевіркою відсіює лексему іншої довжини. Тому дешевий тест
    довжини стоїть до виклику, а кожне слово перевіряється рівно один раз:
    раніше 'break' сканувався двічі, а на кожен оператор припадало
    щонайменше два сканування літералів ('break' і 'continue') навіть тоді,
    коли лексема не могла збігтися за довжиною. Порядок і поведінка ті самі:
    if A or B then (if A then ... else ...) тотожне if A then ...; if B then .... }
  if (P.Current.Length = 5) and AsmTokenIsWord(P, P.Current, 'break') then
  begin
    AstEnter(P, akBreakStatement, NodeId, PreviousParent);
    Advance(P);
    AstLeave(P, NodeId, PreviousParent);
    Exit;
  end;
  if (P.Current.Length = 8) and AsmTokenIsWord(P, P.Current, 'continue') then
  begin
    AstEnter(P, akContinueStatement, NodeId, PreviousParent);
    Advance(P);
    AstLeave(P, NodeId, PreviousParent);
    Exit;
  end;

  case P.Current.Kind of
    tkIdentifier, tkLParen: NodeKind := akAssignment;
    tkIf: NodeKind := akIfStatement;
    tkWhile: NodeKind := akWhileStatement;
    tkFor: NodeKind := akForStatement;
    tkRepeat: NodeKind := akRepeatStatement;
    tkCase: NodeKind := akCaseStatement;
    tkTry: NodeKind := akTryFinallyStatement;
  else
    SetFailure(P, peExpectedStatement);
    Exit;
  end;

  AstEnter(P, NodeKind, NodeId, PreviousParent);

  case P.Current.Kind of
    tkLParen:
      begin
        { (P + O)^ := V: ліва частина - вираз цілком. Що це справді
          розіменування, перевіряє генератор. }
        ParseExpression(P);
        Expect(P, tkAssign);
        ParseExpression(P);
      end;
    tkIdentifier:
      begin
        ParseDesignator(P);
        if Accept(P, tkAssign) then
          ParseExpression(P)
        else
        begin
          if P.Current.Kind = tkLParen then
            ParseCallArguments(P);
          if (P.Current.Kind = tkCaret) or (P.Current.Kind = tkDot) or
             (P.Current.Kind = tkLBracket) then
          begin
            { PByte(X)^ := 0: приведення типу в лівій частині присвоєння. }
            ParseSelectors(P);
            Expect(P, tkAssign);
            ParseExpression(P);
          end
          else if (P.Ast <> nil) and
             (NodeId <> KISTOCHKA_AST_NO_NODE) then
            P.Ast^.Nodes[NodeId].Kind := akCallExpression;
        end;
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

    tkCase:
      ParseCaseStatement(P);

    tkTry:
      ParseTryStatement(P);
  end;

  AstLeave(P, NodeId, PreviousParent);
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
  AstEnter(P, akProgram, NodeId, PreviousParent);
  Expect(P, tkProgram);
  ExpectIdentifier(P);
  Expect(P, tkSemicolon);
  ParseUses(P);
  ParseDeclarations(P, True);
  ParseCompound(P);
  Expect(P, tkDot);
  AstLeave(P, NodeId, PreviousParent);
end;

procedure ParseUnit(var P: TParser);
var
  NodeId, PreviousParent, SectionId, SectionParent: TAstNodeId;
begin
  AstEnter(P, akUnit, NodeId, PreviousParent);
  Expect(P, tkUnit);
  ParseQualifiedName(P);
  Expect(P, tkSemicolon);
  Expect(P, tkInterface);
  ParseUses(P);
  ParseDeclarations(P, False);
  Expect(P, tkImplementation);
  ParseUses(P);
  ParseDeclarations(P, True);
  { initialization / finalization: послідовності операторів; Value вузла
    каже, яка саме секція (KISTOCHKA_SECTION_*), щоб кодогенератор розрізнив. }
  while not P.Failed and
    (AsmTokenIsWord(P, P.Current, 'initialization') or
     AsmTokenIsWord(P, P.Current, 'finalization')) do
  begin
    AstEnter(P, akCompoundStatement, SectionId, SectionParent);
    if (P.Ast <> nil) and (SectionId <> KISTOCHKA_AST_NO_NODE) then
    begin
      if AsmTokenIsWord(P, P.Current, 'initialization') then
        P.Ast^.Nodes[SectionId].Value := KISTOCHKA_SECTION_INITIALIZATION
      else
        P.Ast^.Nodes[SectionId].Value := KISTOCHKA_SECTION_FINALIZATION;
    end;
    Advance(P);
    while not P.Failed and (P.Current.Kind <> tkEnd) and
      not AsmTokenIsWord(P, P.Current, 'finalization') do
    begin
      if P.Current.Kind = tkSemicolon then
        Advance(P)
      else
      begin
        ParseStatement(P);
        if P.Current.Kind = tkSemicolon then
          Advance(P)
        else if (not P.Failed) and (P.Current.Kind <> tkEnd) and
          not AsmTokenIsWord(P, P.Current, 'finalization') then
          SetFailure(P, peUnexpectedToken);
      end;
    end;
    AstLeave(P, SectionId, SectionParent);
  end;
  Expect(P, tkEnd);
  Expect(P, tkDot);
  AstLeave(P, NodeId, PreviousParent);
end;

function ParseSourceInternal(Source: PChar; SourceLength: LongInt;
  Ast: PAstArena; var RootId: TAstNodeId;
  var Error: TParseError): Boolean;
var
  P: TParser;
begin
  P.Failed := False;
  P.Ast := Ast;
  P.AstParent := KISTOCHKA_AST_NO_NODE;
  P.AstRoot := KISTOCHKA_AST_NO_NODE;
  P.Depth := 0;
  RootId := KISTOCHKA_AST_NO_NODE;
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
    else if P.Current.Kind = tkUnit then
      ParseUnit(P)
    else
      SetFailure(P, peUnexpectedToken);
  end;

  if not P.Failed and (P.Current.Kind <> tkEof) then
    SetFailure(P, peTrailingInput);

  if not P.Failed and (P.Ast <> nil) then
  begin
    if (P.AstRoot = KISTOCHKA_AST_NO_NODE) or not AstValidate(P.Ast^) then
      SetFailure(P, peAstFailure)
    else
      RootId := P.AstRoot;
  end;

  if P.Failed then
  begin
    { Never expose a partial AST after syntax, lexer or arena failure. }
    if P.Ast <> nil then
      P.Ast^.Count := 0;
    RootId := KISTOCHKA_AST_NO_NODE;
  end;

  Error := P.Error;
  ParseSourceInternal := not P.Failed;
end;

function ParseSource(Source: PChar; SourceLength: LongInt;
  var Error: TParseError): Boolean;
var
  RootId: TAstNodeId;
begin
  ParseSource := ParseSourceInternal(Source, SourceLength, nil, RootId, Error);
end;

function ParseSourceWithAst(Source: PChar; SourceLength: LongInt;
  var Arena: TAstArena; var RootId: TAstNodeId;
  var Error: TParseError): Boolean;
begin
  AstInit(Arena, SourceLength);
  ParseSourceWithAst := ParseSourceInternal(Source, SourceLength, @Arena, RootId, Error);
end;

{ Keep the string bound in the AST; the backend must model its exact layout. }
procedure ConsumeBuiltinTypeToken(var P: TParser; NodeId: TAstNodeId);
begin
  if (P.Current.Kind = tkStringType) and
     AsmTokenIsWord(P, P.Current, 'string') then
  begin
    Advance(P);
    if Accept(P, tkLBracket) then
    begin
      if P.Current.Kind = tkInteger then
      begin
        if (P.Current.NumberValue < 1) or (P.Current.NumberValue > 255) then
          SetFailure(P, peExpectedType)
        else
        begin
          if (P.Ast <> nil) and (NodeId <> KISTOCHKA_AST_NO_NODE) then
            P.Ast^.Nodes[NodeId].Value := P.Current.NumberValue;
          Advance(P);
          if P.Current.Kind <> tkRBracket then
            SetFailure(P, peUnexpectedToken)
          else
            Advance(P);
        end;
      end
      else
      begin
        { `string[<стала>]`: довжина приходить виразом, а не літералом. Вираз
          лишається дочірнім вузлом типу, а межу 1..255 перевіряє
          кодогенератор, коли обчислить сталу. }
        ParseExpression(P);
        if not P.Failed then
          Expect(P, tkRBracket);
      end;
    end;
  end
  else
    Advance(P);
end;

end.
