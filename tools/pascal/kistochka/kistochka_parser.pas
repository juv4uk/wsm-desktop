{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Кісточка: fail-closed синтаксичний аналізатор strict Pascal nucleus.
  Парсер не будує машинний код і не додає семантику FPC. }

unit kistochka_parser;

{$mode objfpc}{$H-}{$J-}

interface

uses
  kistochka_lexer, kistochka_ast;

type
  TParseErrorCode = (
    peNone,
    peLexical,
    peForbiddenConstruct,
    peUnexpectedToken,
    peExpectedIdentifier,
    peExpectedType,
    peExpectedStatement,
    peTrailingInput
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
{ Той самий розбір, але з деревом назовні — щоб його можна було
  перевірити, а не вірити на слово. }
function ParseSourceWithAst(Source: PChar; SourceLength: LongInt;
  var Error: TParseError; out Ast: TAst): Boolean;

{ Розібрати юніт у ВЖЕ НАЯВНЕ дерево і повернути ланцюжок оголошень
  його секції interface. Потрібне для «uses»: підключений юніт додає
  у дерево лише свій контракт, без тіл. }
{ Позначити вузол і все, що під ним, як чуже. }
procedure MarkForeign(var A: TAst; Id: TNodeId);

function ParseUnitInterfaceInto(Source: PChar; SourceLength: LongInt;
  var Error: TParseError; var Ast: TAst; BaseOffset: LongInt;
  out InterfaceDecls: TNodeId): Boolean;

implementation

type
  TParser = record
    Lexer: TLexer;
    Current: TToken;
    Error: TParseError;
    Failed: Boolean;
    Ast: TAst;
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

procedure Advance(var P: TParser);
begin
  if P.Failed then
    Exit;
  P.Current := LexerNext(P.Lexer);
  if P.Current.Kind = tkInvalid then
    SetFailure(P, peLexical)
  else if P.Current.Kind = tkForbidden then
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

function ParseExpression(var P: TParser): TNodeId; forward;
function ParseStatement(var P: TParser): TNodeId; forward;
function ParseAssemblerStatement(var P: TParser): TNodeId; forward;
function ParseStatementSequence(var P: TParser; Terminator: TTokenKind): TNodeId; forward;
function ParseTypeSpec(var P: TParser): TNodeId; forward;
function ParseDeclarations(var P: TParser; BodyAllowed: Boolean): TNodeId; forward;

procedure ParseQualifiedName(var P: TParser);
begin
  ExpectIdentifier(P);
  while not P.Failed and (P.Current.Kind = tkDot) do
  begin
    Advance(P);
    ExpectIdentifier(P);
  end;
end;

{ Розібрати «uses A, B;» і ПОВЕРНУТИ імена — раніше вони викидались. }
function ParseUses(var P: TParser): TNodeId;
var
  Tok: TToken;
  Head, Tail, Node: TNodeId;
begin
  Result := NoNode;
  if not Accept(P, tkUses) then
    Exit;
  Head := NoNode;
  Tail := NoNode;
  repeat
    Tok := P.Current;
    if Tok.Kind <> tkIdentifier then
    begin
      SetFailure(P, peExpectedIdentifier);
      Exit;
    end;
    Node := AstAddName(P.Ast, nkIdentifier, Tok.Offset, Tok.Length,
      Tok.Line, Tok.Column);
    if Head = NoNode then
      Head := Node
    else
      P.Ast.Nodes[Tail - 1].Next := Node;
    Tail := Node;
    ParseQualifiedName(P);
  until P.Failed or not Accept(P, tkComma);
  Expect(P, tkSemicolon);
  Result := Head;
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

function ParseCaseConstant(var P: TParser): TNodeId;
var
  Tok: TToken;
  Neg: Boolean;
begin
  Result := NoNode;
  if P.Failed then
    Exit;
  Tok := P.Current;
  Neg := False;
  if (P.Current.Kind = tkPlus) or (P.Current.Kind = tkMinus) then
  begin
    Neg := P.Current.Kind = tkMinus;
    Advance(P);
  end;
  if P.Failed then
    Exit;
  case P.Current.Kind of
    tkInteger:
      begin
        Result := AstAdd(P.Ast, nkInteger, NoNode, NoNode, P.Current.NumberValue,
          Tok.Line, Tok.Column);
        Advance(P);
        if Neg then
          Result := AstAdd(P.Ast, nkUnaryMinus, Result, NoNode, 0,
            Tok.Line, Tok.Column);
      end;
    tkCharacter:
      begin
        Result := AstAdd(P.Ast, nkCharacter, NoNode, NoNode, P.Current.NumberValue,
          Tok.Line, Tok.Column);
        Advance(P);
      end;
    tkTrue, tkFalse:
      begin
        if P.Current.Kind = tkTrue then
          Result := AstAdd(P.Ast, nkTrue, NoNode, NoNode, 0, Tok.Line, Tok.Column)
        else
          Result := AstAdd(P.Ast, nkFalse, NoNode, NoNode, 0, Tok.Line, Tok.Column);
        Advance(P);
      end;
    tkIdentifier:
      begin
        Result := AstAddName(P.Ast, nkIdentifier, P.Current.Offset,
          P.Current.Length, Tok.Line, Tok.Column);
        Advance(P);
      end;
  else
    SetFailure(P, peUnexpectedToken);
  end;
end;

{ Межі масиву — ланцюжок nkBound (низ, верх). Без них масив знав тип
  елемента, але не знав, скільки їх: «array[0..7] of Byte» і
  «array[0..70000] of Byte» були в дереві однакові. }
function ParseArrayBounds(var P: TParser): TNodeId;
var
  Tok: TToken;
  Lo, Hi, Node: TNodeId;
begin
  Result := NoNode;
  repeat
    Tok := P.Current;
    Lo := ParseExpression(P);
    Expect(P, tkRange);
    Hi := ParseExpression(P);
    Node := AstAdd(P.Ast, nkBound, Lo, Hi, 0, Tok.Line, Tok.Column);
    Result := AstAppend(P.Ast, Result, Node);
  until P.Failed or not Accept(P, tkComma);
end;

{ Поля запису — ланцюжок nkFieldDecl через Next. Без них запис знав
  лише, що він запис, і не знав, з чого складається. }
function ParseRecordFields(var P: TParser): TNodeId;
var
  FieldCount: LongInt;
  Tok: TToken;
  Names, Head, Last, NameNode, Spec, Node: TNodeId;
begin
  Result := NoNode;
  FieldCount := 0;
  while not P.Failed and (P.Current.Kind = tkIdentifier) do
  begin
    Tok := P.Current;
    Names := NoNode;
    Last := NoNode;
    repeat
      NameNode := AstAddName(P.Ast, nkIdentifier, P.Current.Offset, P.Current.Length,
        P.Current.Line, P.Current.Column);
      ExpectIdentifier(P);
      if Last = NoNode then Names := NameNode
      else P.Ast.Nodes[Last - 1].Next := NameNode;
      Last := NameNode;
    until P.Failed or not Accept(P, tkComma);
    Expect(P, tkColon);
    Spec := ParseTypeSpec(P);
    Node := AstAdd(P.Ast, nkFieldDecl, Names, Spec, 0, Tok.Line, Tok.Column);
    Result := AstAppend(P.Ast, Result, Node);
    Expect(P, tkSemicolon);
    FieldCount := FieldCount + 1;
  end;
  if (not P.Failed) and (FieldCount = 0) then
    SetFailure(P, peExpectedType);
end;

function ParseTypeSpec(var P: TParser): TNodeId;
var
  Tok: TToken;
  Target, Elem, Fields, Head, Last, NameNode, Lo, Hi, Bounds: TNodeId;
begin
  Result := NoNode;
  if P.Failed then
    Exit;
  Tok := P.Current;

  case Tok.Kind of
    tkCaret:
      begin
        Advance(P);
        Target := ParseTypeSpec(P);
        Result := AstAdd(P.Ast, nkTypePointer, Target, NoNode, 0, Tok.Line, Tok.Column);
      end;

    tkArray:
      begin
        Advance(P);
        Expect(P, tkLBracket);
        Bounds := ParseArrayBounds(P);
        Expect(P, tkRBracket);
        Expect(P, tkOf);
        Elem := ParseTypeSpec(P);
        Result := AstAdd(P.Ast, nkTypeArray, Elem, Bounds, 0, Tok.Line, Tok.Column);
      end;

    tkRecord:
      begin
        Advance(P);
        Fields := ParseRecordFields(P);
        Expect(P, tkEnd);
        Result := AstAdd(P.Ast, nkTypeRecord, Fields, NoNode, 0, Tok.Line, Tok.Column);
      end;

    tkLParen:
      begin
        Advance(P);
        Head := NoNode;
        Last := NoNode;
        repeat
          NameNode := AstAddName(P.Ast, nkIdentifier, P.Current.Offset, P.Current.Length,
            P.Current.Line, P.Current.Column);
          ExpectIdentifier(P);
          if Last = NoNode then Head := NameNode
          else P.Ast.Nodes[Last - 1].Next := NameNode;
          Last := NameNode;
        until P.Failed or not Accept(P, tkComma);
        Expect(P, tkRParen);
        Result := AstAdd(P.Ast, nkTypeEnum, Head, NoNode, 0, Tok.Line, Tok.Column);
      end;

    tkIdentifier:
      begin
        Result := AstAddName(P.Ast, nkTypeNamed, Tok.Offset, Tok.Length,
          Tok.Line, Tok.Column);
        Advance(P);
      end;

    tkByte, tkWord, tkLongWord, tkQWord, tkLongInt, tkInt64,
    tkBoolean, tkChar, tkPointer, tkPtrUInt:
      begin
        Advance(P);
        Result := AstAdd(P.Ast, nkTypeNamed, NoNode, NoNode, Ord(Tok.Kind),
          Tok.Line, Tok.Column);
      end;
  else
    SetFailure(P, peExpectedType);
  end;
end;

function ParseConstSection(var P: TParser): TNodeId;
var
  Tok: TToken;
  Name, Value, Node: TNodeId;
begin
  Result := NoNode;
  Advance(P);
  while not P.Failed and (P.Current.Kind = tkIdentifier) do
  begin
    Tok := P.Current;
    Name := AstAddName(P.Ast, nkIdentifier, Tok.Offset, Tok.Length, Tok.Line, Tok.Column);
    Advance(P);
    Expect(P, tkEqual);
    Value := ParseExpression(P);
    Node := AstAdd(P.Ast, nkConstDecl, Name, Value, 0, Tok.Line, Tok.Column);
    Result := AstAppend(P.Ast, Result, Node);
    Expect(P, tkSemicolon);
  end;
end;

function ParseTypeSection(var P: TParser): TNodeId;
var
  Tok: TToken;
  Name, Spec, Node: TNodeId;
begin
  Result := NoNode;
  Advance(P);
  while not P.Failed and (P.Current.Kind = tkIdentifier) do
  begin
    Tok := P.Current;
    Name := AstAddName(P.Ast, nkIdentifier, Tok.Offset, Tok.Length, Tok.Line, Tok.Column);
    Advance(P);
    Expect(P, tkEqual);
    Spec := ParseTypeSpec(P);
    Node := AstAdd(P.Ast, nkTypeDecl, Name, Spec, 0, Tok.Line, Tok.Column);
    Result := AstAppend(P.Ast, Result, Node);
    Expect(P, tkSemicolon);
  end;
end;

function CurrentWordIs(const P: TParser; Word: PChar): Boolean;
var
  I, WordLength: LongInt;
  A, B: Char;
begin
  Result := False;
  WordLength := 0;
  while Word[WordLength] <> #0 do
    Inc(WordLength);
  if P.Current.Length <> WordLength then
    Exit;
  for I := 0 to WordLength - 1 do
  begin
    A := P.Lexer.Source[P.Current.Offset + I];
    B := Word[I];
    if (A >= 'A') and (A <= 'Z') then
      A := Chr(Ord(A) + 32);
    if (B >= 'A') and (B <= 'Z') then
      B := Chr(Ord(B) + 32);
    if A <> B then
      Exit;
  end;
  Result := True;
end;

function IsAssemblerAtom(const P: TParser): Boolean;
begin
  Result := (P.Current.Kind = tkIdentifier) or
    (P.Current.Kind = tkInteger) or (P.Current.Kind = tkOut);
end;

procedure ParseAssemblerAtom(var P: TParser);
begin
  if IsAssemblerAtom(P) then
    Advance(P)
  else
    SetFailure(P, peUnexpectedToken);
end;

function ParseAssemblerStatement(var P: TParser): TNodeId;
var
  StartTok, InstrTok, EndTok: TToken;
  Node, InstructionCount, PreviousLine, InstrLine: LongInt;
  IsNoOperand: Boolean;
begin
  Result := NoNode;
  if P.Current.Kind <> tkAsm then
  begin
    SetFailure(P, peUnexpectedToken);
    Exit;
  end;
  StartTok := P.Current;
  Advance(P);
  PreviousLine := StartTok.Line;
  InstructionCount := 0;

  while not P.Failed and (P.Current.Kind <> tkEnd) do
  begin
    InstrTok := P.Current;
    InstrLine := InstrTok.Line;
    if InstrLine <= PreviousLine then
    begin
      SetFailure(P, peUnexpectedToken);
      Exit;
    end;

    if P.Current.Kind = tkAt then
    begin
      { Local label: @name: on its own source line. }
      Advance(P);
      ExpectIdentifier(P);
      Expect(P, tkColon);
    end
    else
    begin
      if (P.Current.Kind <> tkIdentifier) and (P.Current.Kind <> tkOut) then
      begin
        SetFailure(P, peUnexpectedToken);
        Exit;
      end;

      IsNoOperand := CurrentWordIs(P, 'cli') or
        CurrentWordIs(P, 'sti') or CurrentWordIs(P, 'hlt') or
        CurrentWordIs(P, 'pause') or CurrentWordIs(P, 'cld') or
        CurrentWordIs(P, 'ret') or CurrentWordIs(P, 'iretq') or
        CurrentWordIs(P, 'cpuid') or CurrentWordIs(P, 'xgetbv') or
        CurrentWordIs(P, 'rdtsc') or CurrentWordIs(P, 'rdtscp');

      if IsNoOperand then
        Advance(P)
      else if CurrentWordIs(P, 'jmp') then
      begin
        Advance(P);
        Expect(P, tkAt);
        ExpectIdentifier(P);
      end
      else if CurrentWordIs(P, 'mov') or CurrentWordIs(P, 'in') or
              CurrentWordIs(P, 'out') then
      begin
        Advance(P);
        ParseAssemblerAtom(P);
        Expect(P, tkComma);
        ParseAssemblerAtom(P);
      end
      else
        SetFailure(P, peUnexpectedToken);
    end;

    if P.Failed then
      Exit;
    if (P.Current.Kind <> tkEnd) and (P.Current.Line <= InstrLine) then
    begin
      SetFailure(P, peUnexpectedToken);
      Exit;
    end;
    PreviousLine := InstrLine;
    Inc(InstructionCount);
  end;

  if P.Failed then
    Exit;
  if InstructionCount = 0 then
  begin
    SetFailure(P, peUnexpectedToken);
    Exit;
  end;
  EndTok := P.Current;
  Expect(P, tkEnd);
  if P.Failed then
    Exit;

  Node := AstAdd(P.Ast, nkAssemblerStatement, NoNode, NoNode, 0,
    StartTok.Line, StartTok.Column);
  if Node <> NoNode then
  begin
    P.Ast.Nodes[Node - 1].NameOff := StartTok.Offset;
    P.Ast.Nodes[Node - 1].NameLen :=
      EndTok.Offset + EndTok.Length - StartTok.Offset;
  end;
  Result := Node;
end;

function ParseVarSection(var P: TParser): TNodeId;
var
  Tok: TToken;
  Names, Head, Last, NameNode, Spec, Node, InitExpr: TNodeId;
  NameCount: LongInt;
begin
  Result := NoNode;
  Advance(P);
  while not P.Failed and (P.Current.Kind = tkIdentifier) do
  begin
    Tok := P.Current;
    Head := NoNode;
    Last := NoNode;
    NameCount := 0;
    repeat
      NameNode := AstAddName(P.Ast, nkIdentifier, P.Current.Offset, P.Current.Length,
        P.Current.Line, P.Current.Column);
      ExpectIdentifier(P);
      Inc(NameCount);
      if Last = NoNode then Head := NameNode
      else P.Ast.Nodes[Last - 1].Next := NameNode;
      Last := NameNode;
    until P.Failed or not Accept(P, tkComma);
    Names := Head;
    Expect(P, tkColon);
    Spec := ParseTypeSpec(P);
    InitExpr := NoNode;
    if Accept(P, tkEqual) then
    begin
      if NameCount <> 1 then
        SetFailure(P, peUnexpectedToken)
      else
        InitExpr := ParseExpression(P);
    end;
    Node := AstAdd(P.Ast, nkVarDecl, Names, Spec, 0, Tok.Line, Tok.Column);
    if Node <> NoNode then
      P.Ast.Nodes[Node - 1].InitExpr := InitExpr;
    Result := AstAppend(P.Ast, Result, Node);
    Expect(P, tkSemicolon);
  end;
end;

{ Параметри — ланцюжок вузлів nkParam через Next. Без них підпис
  функції втрачав аргументи: «function Add: LongInt» замість
  «function Add(A, B: LongInt): LongInt», і згенероване не збиралось. }
function ParseParameters(var P: TParser): TNodeId;
var
  ContinueParameters: Boolean;
  Tok: TToken;
  Names, Head, Last, NameNode, Spec, ParamNode: TNodeId;
begin
  Result := NoNode;
  if not Accept(P, tkLParen) then
    Exit;
  ContinueParameters := P.Current.Kind <> tkRParen;
  while ContinueParameters and not P.Failed do
  begin
    Tok := P.Current;
    if (P.Current.Kind = tkConst) or (P.Current.Kind = tkVar) or
       (P.Current.Kind = tkOut) then
      Advance(P);
    Names := NoNode;
    Last := NoNode;
    repeat
      NameNode := AstAddName(P.Ast, nkIdentifier, P.Current.Offset, P.Current.Length,
        P.Current.Line, P.Current.Column);
      ExpectIdentifier(P);
      if Last = NoNode then Names := NameNode
      else P.Ast.Nodes[Last - 1].Next := NameNode;
      Last := NameNode;
    until P.Failed or not Accept(P, tkComma);
    Expect(P, tkColon);
    Spec := ParseTypeSpec(P);
    ParamNode := AstAdd(P.Ast, nkParam, Names, Spec, 0, Tok.Line, Tok.Column);
    Result := AstAppend(P.Ast, Result, ParamNode);
    if P.Current.Kind = tkSemicolon then
      Advance(P)
    else
      ContinueParameters := False;
  end;
  Expect(P, tkRParen);
end;

function ParseCompound(var P: TParser): TNodeId;
var
  Tok: TToken;
begin
  Tok := P.Current;
  Expect(P, tkBegin);
  Result := ParseStatementSequence(P, tkEnd);
  Expect(P, tkEnd);
  { Обгортка потрібна навіть для одного оператора: інакше `begin x end`
    і `x` дали б однакове дерево, і зникла б межа блоку. }
  Result := AstAdd(P.Ast, nkCompound, Result, NoNode, 0, Tok.Line, Tok.Column);
end;

function ParseRoutine(var P: TParser; BodyAllowed: Boolean): TNodeId;
var
  IsFunction, HasAssembler, HasNoStackFrame: Boolean;
  Tok: TToken;
  Name, Ret, Decls, Body, Node, Params: TNodeId;
begin
  Result := NoNode;
  Tok := P.Current;
  IsFunction := Tok.Kind = tkFunction;
  Advance(P);
  Name := AstAddName(P.Ast, nkIdentifier, P.Current.Offset, P.Current.Length,
    P.Current.Line, P.Current.Column);
  ExpectIdentifier(P);
  Params := ParseParameters(P);
  Ret := NoNode;
  if IsFunction then
  begin
    Expect(P, tkColon);
    Ret := ParseTypeSpec(P);
  end;
  Expect(P, tkSemicolon);

  HasAssembler := False;
  HasNoStackFrame := False;
  while not P.Failed and
    ((P.Current.Kind = tkAssembler) or (P.Current.Kind = tkNoStackFrame)) do
  begin
    if P.Current.Kind = tkAssembler then
      HasAssembler := True
    else
      HasNoStackFrame := True;
    Advance(P);
    Expect(P, tkSemicolon);
  end;

  Decls := NoNode;
  Body := NoNode;
  if BodyAllowed and not P.Failed then
  begin
    if HasAssembler or HasNoStackFrame then
    begin
      if not (HasAssembler and HasNoStackFrame) then
        SetFailure(P, peUnexpectedToken)
      else if P.Current.Kind <> tkAsm then
        SetFailure(P, peUnexpectedToken)
      else
      begin
        Body := ParseAssemblerStatement(P);
        Expect(P, tkSemicolon);
      end;
    end
    else
    begin
      Decls := ParseDeclarations(P, True);
      Body := ParseCompound(P);
      Expect(P, tkSemicolon);
    end;
  end;

  { Value = 1 для function, 0 для procedure; Left = ім'я, Right = тип
    результату; ланцюжок оголошень і тіло — через Next на імені. }
  Node := AstAdd(P.Ast, nkRoutineDecl, Name, Ret, Ord(IsFunction),
    Tok.Line, Tok.Column);
  if Node <> NoNode then
  begin
    P.Ast.Nodes[Node - 1].Params := Params;
    P.Ast.Nodes[Name - 1].Next := Decls;
    if Decls <> NoNode then
    begin
      { тіло чіпляємо в кінець ланцюжка оголошень }
      while P.Ast.Nodes[Decls - 1].Next <> NoNode do
        Decls := P.Ast.Nodes[Decls - 1].Next;
      P.Ast.Nodes[Decls - 1].Next := Body;
    end
    else
      P.Ast.Nodes[Name - 1].Next := Body;
  end;
  Result := Node;
end;

function ParseDeclarations(var P: TParser; BodyAllowed: Boolean): TNodeId;
var
  Again: Boolean;
begin
  Result := NoNode;
  Again := True;
  while Again and not P.Failed do
  begin
    Again := False;
    if P.Current.Kind = tkConst then
    begin
      Again := True;
      Result := AstAppend(P.Ast, Result, ParseConstSection(P));
    end
    else if P.Current.Kind = tkType then
    begin
      Again := True;
      Result := AstAppend(P.Ast, Result, ParseTypeSection(P));
    end
    else if P.Current.Kind = tkVar then
    begin
      Again := True;
      Result := AstAppend(P.Ast, Result, ParseVarSection(P));
    end
    else if (P.Current.Kind = tkProcedure) or
            (P.Current.Kind = tkFunction) then
    begin
      Again := True;
      Result := AstAppend(P.Ast, Result, ParseRoutine(P, BodyAllowed));
    end;
  end;
end;

{ Хвіст десигнатора: усе після першого імені. Винесено окремо, бо
  ParseFactor уже з'їв перше ім'я в вузол і йому потрібен лише хвіст. }
{ Хвіст десигнатора БУДУЄ вузли: «a.b» стає nkField(a, ім'я b),
  «a[i]» — nkIndex(a, i). Раніше він лише перевіряв, і тому «r.x» у
  дереві виглядало як саме «r». }
function ParseDesignatorTail(var P: TParser; Base: TNodeId): TNodeId;
var
  Tok: TToken;
  NameId, IndexExpr: TNodeId;
begin
  Result := Base;
  while not P.Failed do
  begin
    if P.Current.Kind = tkDot then
    begin
      Advance(P);
      Tok := P.Current;
      NameId := AstAddName(P.Ast, nkIdentifier, Tok.Offset, Tok.Length,
        Tok.Line, Tok.Column);
      ExpectIdentifier(P);
      Result := AstAdd(P.Ast, nkField, Result, NameId, 0, Tok.Line, Tok.Column);
    end
    else if P.Current.Kind = tkLBracket then
    begin
      { Tok тут не присвоювався в цій гілці — AstAdd нижче брав
        неініціалізовані Line/Column, і діагностика «індекс за межами»
        вказувала в нікуди. }
      Tok := P.Current;
      Advance(P);
      IndexExpr := ParseExpression(P);
      while not P.Failed and (P.Current.Kind = tkComma) do
      begin
        Advance(P);
        { Багатовимірний індекс поки не тримаємо: другий вимір губиться
          в дереві, і краще це визнати, ніж змовчати. }
        IndexExpr := ParseExpression(P);
      end;
      Expect(P, tkRBracket);
      Result := AstAdd(P.Ast, nkIndex, Result, IndexExpr, 0, Tok.Line, Tok.Column);
    end
    else if P.Current.Kind = tkCaret then
      Advance(P)
    else
      Exit;
  end;
end;

function ParseDesignator(var P: TParser): TNodeId;
var
  Tok: TToken;
begin
  Tok := P.Current;
  Result := AstAddName(P.Ast, nkIdentifier, Tok.Offset, Tok.Length, Tok.Line, Tok.Column);
  ExpectIdentifier(P);
  Result := ParseDesignatorTail(P, Result);
end;

{ Аргументи виклику — ланцюжок через Next, як імена у var. Без цього
  кодогенерація не могла надрукувати нічого, крім порожніх дужок. }
function ParseCallArguments(var P: TParser): TNodeId;
var
  Arg, Head, Last: TNodeId;
begin
  Result := NoNode;
  Head := NoNode;
  Last := NoNode;
  Expect(P, tkLParen);
  if P.Current.Kind <> tkRParen then
  begin
    repeat
      Arg := ParseExpression(P);
      if Last = NoNode then
        Head := Arg
      else
        P.Ast.Nodes[Last - 1].Next := Arg;
      Last := Arg;
    until P.Failed or not Accept(P, tkComma);
  end;
  Expect(P, tkRParen);
  Result := Head;
end;

function ParseFactor(var P: TParser): TNodeId;
var
  Tok: TToken;
  Inner: TNodeId;
begin
  Result := NoNode;
  if P.Failed then
    Exit;

  Tok := P.Current;
  { Приведення типу: Тип(вираз). Ключове слово типу — окремий токен,
    тому відрізнити від виклику просто. }
  if (Tok.Kind in [tkByte, tkWord, tkLongWord, tkQWord, tkLongInt,
       tkInt64, tkPointer, tkPtrUInt, tkChar, tkBoolean]) and
     (P.Lexer.Source[P.Current.Offset + P.Current.Length] = '(') then
  begin
    Advance(P);
    Expect(P, tkLParen);
    Inner := ParseExpression(P);
    Expect(P, tkRParen);
    Result := AstAdd(P.Ast, nkCast, Inner, NoNode, Ord(Tok.Kind),
      Tok.Line, Tok.Column);
    Exit;
  end;
  case Tok.Kind of
    tkNot:
      begin
        Advance(P);
        Result := AstAdd(P.Ast, nkUnaryNot, ParseFactor(P), NoNode, 0,
          Tok.Line, Tok.Column);
      end;

    tkAt:
      begin
        { Операнд @ раніше ВИКИДАВСЯ: ParseDesignator був procedure, і
          вузол nkUnaryAt створювався з NoNode. «p := @x» ставало
          «p := {?}» — зламаний рядок без жодного попередження. }
        Advance(P);
        Result := AstAdd(P.Ast, nkUnaryAt, ParseDesignator(P), NoNode, 0,
          Tok.Line, Tok.Column);
      end;

    tkIdentifier:
      begin
        Result := AstAddName(P.Ast, nkIdentifier, Tok.Offset, Tok.Length,
          Tok.Line, Tok.Column);
        { Ім'я вже в вузлі — токен мусить піти далі, інакше хвіст
          десигнатора побачить те саме ім'я й спиниться на ньому. }
        Advance(P);
        Result := ParseDesignatorTail(P, Result);
        if P.Current.Kind = tkLParen then
          Result := AstAdd(P.Ast, nkCall, Result, ParseCallArguments(P), 0,
            Tok.Line, Tok.Column);
      end;

    tkInteger:
      begin
        Advance(P);
        Result := AstAdd(P.Ast, nkInteger, NoNode, NoNode, Tok.NumberValue,
          Tok.Line, Tok.Column);
      end;

    tkCharacter:
      begin
        Advance(P);
        Result := AstAdd(P.Ast, nkCharacter, NoNode, NoNode, Tok.NumberValue,
          Tok.Line, Tok.Column);
      end;

    tkTrue:
      begin
        Advance(P);
        Result := AstAdd(P.Ast, nkTrue, NoNode, NoNode, 0, Tok.Line, Tok.Column);
      end;

    tkFalse:
      begin
        Advance(P);
        Result := AstAdd(P.Ast, nkFalse, NoNode, NoNode, 0, Tok.Line, Tok.Column);
      end;

    tkNil:
      begin
        Advance(P);
        Result := AstAdd(P.Ast, nkNil, NoNode, NoNode, 0, Tok.Line, Tok.Column);
      end;

    tkLParen:
      begin
        Advance(P);
        Inner := ParseExpression(P);
        Expect(P, tkRParen);
        Result := Inner;
      end;
  else
    SetFailure(P, peUnexpectedToken);
  end;
end;

function ParseTerm(var P: TParser): TNodeId;
var
  Op: TNodeKind;
  Line, Col: LongInt;
begin
  Result := ParseFactor(P);
  if P.Failed then
    Exit;
  while (P.Current.Kind = tkStar) or
        (P.Current.Kind = tkDiv) or (P.Current.Kind = tkMod) or
        (P.Current.Kind = tkAnd) or (P.Current.Kind = tkShl) or
        (P.Current.Kind = tkShr) do
  begin
    Line := P.Current.Line;
    Col := P.Current.Column;
    case P.Current.Kind of
      tkStar: Op := nkMul;
      tkDiv: Op := nkIntDiv;
      tkMod: Op := nkMod;
      tkAnd: Op := nkAnd;
      tkShl: Op := nkShl;
    else
      Op := nkShr;
    end;
    Advance(P);
    Result := AstAdd(P.Ast, Op, Result, ParseFactor(P), 0, Line, Col);
  end;
end;

function ParseSimpleExpression(var P: TParser): TNodeId;
var
  Op: TNodeKind;
  Unary: TNodeKind;
  Line, Col: LongInt;
begin
  Unary := nkNone;
  Line := P.Current.Line;
  Col := P.Current.Column;
  if (P.Current.Kind = tkPlus) or (P.Current.Kind = tkMinus) then
  begin
    if P.Current.Kind = tkPlus then Unary := nkUnaryPlus else Unary := nkUnaryMinus;
    Advance(P);
  end;
  Result := ParseTerm(P);
  if Unary <> nkNone then
    Result := AstAdd(P.Ast, Unary, Result, NoNode, 0, Line, Col);
  if P.Failed then
    Exit;
  while (P.Current.Kind = tkPlus) or (P.Current.Kind = tkMinus) or
        (P.Current.Kind = tkOr) or (P.Current.Kind = tkXor) do
  begin
    Line := P.Current.Line;
    Col := P.Current.Column;
    case P.Current.Kind of
      tkPlus: Op := nkAdd;
      tkMinus: Op := nkSub;
      tkOr: Op := nkOr;
    else
      Op := nkXor;
    end;
    Advance(P);
    Result := AstAdd(P.Ast, Op, Result, ParseTerm(P), 0, Line, Col);
  end;
end;

function ParseExpression(var P: TParser): TNodeId;
var
  L: TNodeId;
  Op: TNodeKind;
  Line, Col: LongInt;
begin
  L := ParseSimpleExpression(P);
  Result := L;
  if P.Failed then
    Exit;
  while (P.Current.Kind = tkEqual) or (P.Current.Kind = tkNotEqual) or
        (P.Current.Kind = tkLess) or (P.Current.Kind = tkLessEqual) or
        (P.Current.Kind = tkGreater) or (P.Current.Kind = tkGreaterEqual) do
  begin
    Line := P.Current.Line;
    Col := P.Current.Column;
    case P.Current.Kind of
      tkEqual: Op := nkEq;
      tkNotEqual: Op := nkNe;
      tkLess: Op := nkLt;
      tkLessEqual: Op := nkLe;
      tkGreater: Op := nkGt;
    else
      Op := nkGe;
    end;
    Advance(P);
    Result := AstAdd(P.Ast, Op, Result, ParseSimpleExpression(P), 0, Line, Col);
  end;
end;

function ParseStatementSequence(var P: TParser; Terminator: TTokenKind): TNodeId;
var
  Stmt: TNodeId;
begin
  Result := NoNode;
  while not P.Failed and (P.Current.Kind <> Terminator) do
  begin
    if P.Current.Kind = tkSemicolon then
      Advance(P)
    else
    begin
      Stmt := ParseStatement(P);
      Result := AstAppend(P.Ast, Result, Stmt);
      if P.Current.Kind = tkSemicolon then
        Advance(P)
      else if (not P.Failed) and (P.Current.Kind <> Terminator) then
        SetFailure(P, peUnexpectedToken);
    end;
  end;
end;

{ Гілки case будуються в дереві: nkCaseBranch, де Left — ланцюжок
  сталих через Next, Right — оператор гілки. Раніше ParseCaseStatement
  лише перевіряв, і «case» у дереві був порожньою обгорткою. }
function ParseCaseStatement(var P: TParser): TNodeId;
var
  Tok: TToken;
  Selector, Consts, ConstNode, HiNode, Body, BranchNode, ElseBody: TNodeId;
begin
  Result := NoNode;
  Tok := P.Current;
  Advance(P);
  Selector := ParseExpression(P);
  Expect(P, tkOf);

  Consts := NoNode;
  ElseBody := NoNode;
  while not P.Failed and (P.Current.Kind <> tkEnd) and
    (P.Current.Kind <> tkElse) do
  begin
    Consts := NoNode;
    repeat
      ConstNode := ParseCaseConstant(P);
      { Діапазон «1..3» — ОДИН вузол із двома кінцями. Раніше друга
        межа губилась, і «1..3:» ставало «1:» — гілка спрацьовувала
        вужче, ніж написано. Це мовчазна зміна семантики. }
      if (not P.Failed) and (P.Current.Kind = tkRange) then
      begin
        Advance(P);
        HiNode := ParseCaseConstant(P);
        ConstNode := AstAdd(P.Ast, nkCaseRange, ConstNode, HiNode, 0,
          Tok.Line, Tok.Column);
      end;
      Consts := AstAppend(P.Ast, Consts, ConstNode);
    until P.Failed or not Accept(P, tkComma);
    Expect(P, tkColon);
    Body := ParseStatement(P);
    BranchNode := AstAdd(P.Ast, nkCaseBranch, Consts, Body, 0,
      Tok.Line, Tok.Column);
    if Result = NoNode then
      Result := BranchNode
    else
      Result := AstAppend(P.Ast, Result, BranchNode);
    if P.Current.Kind = tkSemicolon then
      Advance(P)
    else if (not P.Failed) and (P.Current.Kind <> tkEnd) and
      (P.Current.Kind <> tkElse) then
      SetFailure(P, peUnexpectedToken);
  end;

  if Accept(P, tkElse) then
    ElseBody := ParseStatementSequence(P, tkEnd);
  Expect(P, tkEnd);

  { Обгортка: Left — селектор, Right — ланцюжок гілок, ElseBody — else. }
  Result := AstAdd(P.Ast, nkCase, Selector, Result, 0, Tok.Line, Tok.Column);
  if (Result <> NoNode) and (ElseBody <> NoNode) then
    P.Ast.Nodes[Result - 1].ElseBody := ElseBody;
end;

function ParseStatement(var P: TParser): TNodeId;
var
  Tok: TToken;
  Target, Value, Body: TNodeId;
  Cond, From, To_: TNodeId;
  Down: Boolean;
begin
  Result := NoNode;
  if P.Failed then
    Exit;
  Tok := P.Current;

  case Tok.Kind of
    tkBegin:
      Result := ParseCompound(P);

    tkAsm:
      Result := ParseAssemblerStatement(P);

    tkIdentifier:
      begin
        Target := AstAddName(P.Ast, nkIdentifier, Tok.Offset, Tok.Length,
          Tok.Line, Tok.Column);
        Advance(P);
        Target := ParseDesignatorTail(P, Target);
        if Accept(P, tkAssign) then
        begin
          Value := ParseExpression(P);
          Result := AstAdd(P.Ast, nkAssign, Target, Value, 0, Tok.Line, Tok.Column);
        end
        else
        begin
          Result := AstAdd(P.Ast, nkCallStmt, Target, NoNode, 0, Tok.Line, Tok.Column);
          if P.Current.Kind = tkLParen then
            P.Ast.Nodes[Result - 1].Right := ParseCallArguments(P);
        end;
      end;

    tkIf:
      begin
        Advance(P);
        Cond := ParseExpression(P);
        Expect(P, tkThen);
        Body := ParseStatement(P);
        { Гілка else — ОКРЕМЕ поле, а не другий елемент складеного
          оператора. Раніше вона загорталась у nkCompound, і
          кодогенерація, обходячи ланцюжок тіла, губила її зовсім:
          «if c then a else b» давало «if c then begin a end», і це
          компілювалось і працювало неправильно. }
        Result := AstAdd(P.Ast, nkIf, Cond, Body, 0, Tok.Line, Tok.Column);
        if P.Current.Kind = tkElse then
        begin
          Advance(P);
          P.Ast.Nodes[Result - 1].ElseBody := ParseStatement(P);
        end;
      end;

    tkWhile:
      begin
        Advance(P);
        Cond := ParseExpression(P);
        Expect(P, tkDo);
        Body := ParseStatement(P);
        Result := AstAdd(P.Ast, nkWhile, Cond, Body, 0, Tok.Line, Tok.Column);
      end;

    tkFor:
      begin
        Advance(P);
        Target := AstAddName(P.Ast, nkIdentifier, P.Current.Offset, P.Current.Length,
          P.Current.Line, P.Current.Column);
        ExpectIdentifier(P);
        Expect(P, tkAssign);
        From := ParseExpression(P);
        Down := P.Current.Kind = tkDownto;
        if (P.Current.Kind = tkTo) or Down then
          Advance(P)
        else
          SetFailure(P, peUnexpectedToken);
        To_ := ParseExpression(P);
        Expect(P, tkDo);
        Body := ParseStatement(P);
        { Раніше тут Left перезаписувався на From, і змінна циклу
          ЗНИКАЛА: «for i := 1 to 3» у дереві не мав жодного «i».
          Тепер межі — окремі поля, а Left лишається змінною циклу. }
        Result := AstAdd(P.Ast, nkFor, Target, Body, Ord(Down),
          Tok.Line, Tok.Column);
        if Result <> NoNode then
        begin
          P.Ast.Nodes[Result - 1].FromNode := From;
          P.Ast.Nodes[Result - 1].ToNode := To_;
        end;
      end;

    tkRepeat:
      begin
        Advance(P);
        Body := ParseStatementSequence(P, tkUntil);
        Expect(P, tkUntil);
        Cond := ParseExpression(P);
        Result := AstAdd(P.Ast, nkRepeat, Body, Cond, 0, Tok.Line, Tok.Column);
      end;

    tkCase:
      Result := ParseCaseStatement(P);
  else
    SetFailure(P, peExpectedStatement);
  end;
end;

procedure ParseProgram(var P: TParser);
begin
  Expect(P, tkProgram);
  ExpectIdentifier(P);
  Expect(P, tkSemicolon);
  { Результат «uses» мусить бути ЗБЕРЕЖЕНИЙ: саме звідси CLI бере
    імена юнітів, щоб підтягнути їхні interface. }
  P.Ast.UsesList := ParseUses(P);
  { Оголошення верхнього рівня чіпляємо в дерево: раніше результат
    ParseDeclarations просто відкидався, і вони зникали. }
  P.Ast.Root := ParseDeclarations(P, True);
  P.Ast.Root := AstAppend(P.Ast, P.Ast.Root, ParseCompound(P));
  Expect(P, tkDot);
end;

procedure ParseUnit(var P: TParser);
var
  InterfaceDecls: TNodeId;
begin
  Expect(P, tkUnit);
  ParseQualifiedName(P);
  Expect(P, tkSemicolon);
  Expect(P, tkInterface);
  P.Ast.UsesList := ParseUses(P);
  { Оголошення секції interface раніше ВИКИДАЛИСЬ: ParseDeclarations
    викликався і результат нікуди не йшов. Через це юніт не бачив
    власних типів, констант і сигнатур — тобто юніти були непридатні. }
  InterfaceDecls := ParseDeclarations(P, False);
  Expect(P, tkImplementation);
  ParseUses(P);
  P.Ast.Root := AstAppend(P.Ast, InterfaceDecls, ParseDeclarations(P, True));
  Expect(P, tkEnd);
  Expect(P, tkDot);
end;

function ParseSourceWithAst(Source: PChar; SourceLength: LongInt;
  var Error: TParseError; out Ast: TAst): Boolean;
var
  P: TParser;
begin
  P.Failed := False;
  P.Error.Code := peNone;
  P.Error.LexError := leNone;
  P.Error.TokenKind := tkEof;
  P.Error.Offset := 0;
  P.Error.Line := 1;
  P.Error.Column := 1;
  AstClear(P.Ast);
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

  Error := P.Error;
  Ast := P.Ast;
  Result := not P.Failed;
end;

function ParseSource(Source: PChar; SourceLength: LongInt;
  var Error: TParseError): Boolean;
var
  Ignored: TAst;
begin
  Result := ParseSourceWithAst(Source, SourceLength, Error, Ignored);
end;


function ParseUnitInterfaceInto(Source: PChar; SourceLength: LongInt;
  var Error: TParseError; var Ast: TAst; BaseOffset: LongInt;
  out InterfaceDecls: TNodeId): Boolean;
var
  P: TParser;
  SavedRoot: TNodeId;
  BeforeCount, I: LongInt;
  Walk: TNodeId;
  SavedUses: TNodeId;
begin
  Result := False;
  InterfaceDecls := NoNode;
  Error.Code := peNone;
  Error.Line := 0;
  Error.Column := 0;
  { Дерево НЕ чистимо: юніт дописується в те саме дерево, що й
    програма, інакше вузли довелось би копіювати між двома масивами. }
  SavedRoot := Ast.Root;
  { UsesList програми НЕ МОЖНА затирати списком юніта: Ast := P.Ast
    копіює весь запис, і кодогенерація потім не бачить «uses» програми. }
  SavedUses := Ast.UsesList;
  BeforeCount := AstCount(Ast);
  { Ініціалізація мусить бути ТОЧНО така, як у ParseSourceWithAst:
    без неї Current лишається сміттям, і перший же Expect читає не те.
    AstClear НЕ викликаємо — юніт дописується в наявне дерево. }
  P.Error.Code := peNone;
  P.Error.LexError := leNone;
  P.Error.TokenKind := tkInvalid;
  P.Error.Offset := 0;
  P.Error.Line := 1;
  P.Error.Column := 1;
  P.Failed := False;
  P.Ast := Ast;
  LexerInit(P.Lexer, Source, SourceLength);
  P.Current.Kind := tkInvalid;
  P.Current.Offset := 0;
  P.Current.Length := 0;
  P.Current.Line := 1;
  P.Current.Column := 1;
  P.Current.NumberValue := 0;
  Advance(P);
  { Expect, а не перевірка: перевірка лишала «unit» поточним токеном,
    і ParseQualifiedName нижче читав саме його замість імені юніта. }
  Expect(P, tkUnit);
  ParseQualifiedName(P);
  Expect(P, tkSemicolon);
  Expect(P, tkInterface);
  P.Ast.UsesList := ParseUses(P);
  InterfaceDecls := ParseDeclarations(P, False);
  Ast := P.Ast;
  { Зсуви імен робимо ГЛОБАЛЬНИМИ тут, де точно відомий діапазон
    нових вузлів. Раніше це робилось у CLI — і не спрацьовувало. }
  if BaseOffset > 0 then
  begin
    { Зсуви — для ВСІХ нових вузлів (щоб імена читались із спільного
      буфера). }
    for I := BeforeCount + 1 to AstCount(Ast) do
      Ast.Nodes[I - 1].NameOff := Ast.Nodes[I - 1].NameOff + BaseOffset;
    { А прапорець «чужий» — на самі оголошення й усе під ними.
      Діапазоном це не працювало: вузол оголошення лишався своїм, і
      Decl друкував «const K = ;». }
    Walk := InterfaceDecls;
    while Walk <> NoNode do
    begin
      MarkForeign(Ast, Walk);
      Walk := Ast.Nodes[Walk - 1].Next;
    end;
  end;
  Ast.Root := SavedRoot;
  Ast.UsesList := SavedUses;
  if P.Failed then
  begin
    Error := P.Error;
    Exit;
  end;
  Result := True;
end;

{ Позначити вузол і все під ним як «з юніта». }
procedure MarkForeign(var A: TAst; Id: TNodeId);
var
  N: TNode;
begin
  if (Id = NoNode) or (Id < 1) or (Id > AstCount(A)) then
    Exit;
  N := AstNode(A, Id);
  if N.Foreign then
    Exit;   { вже позначено — далі не йдемо, щоб не зациклитись }
  A.Nodes[Id - 1].Foreign := True;
  MarkForeign(A, N.Left);
  MarkForeign(A, N.Right);
  MarkForeign(A, N.Params);
  MarkForeign(A, N.FromNode);
  MarkForeign(A, N.ToNode);
  MarkForeign(A, N.InitExpr);
  MarkForeign(A, N.ElseBody);
  MarkForeign(A, N.Next);
end;

end.
