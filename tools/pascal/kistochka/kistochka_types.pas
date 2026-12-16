{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Перевірка типів Кісточки.

  Дерево каже, ЩО написано; таблиця символів — ЩО ЗНАЧИТЬ ім'я. Але
  ніхто ще не сказав, чи «x := true» при x: LongInt — це помилка. Саме
  це й робить цей юніт.

  Мова поки цілочисельна, тому перевірка проста, але чесна:

    - ціле не присвоюється булевій і навпаки;
    - покажчик не присвоюється цілому;
    - масив не присвоюється масиву іншого розміру;
    - невідоме ім'я — помилка, а не мовчазне «не знаю».

  Помилки несуть рядок і стовпець: «типи не збігаються» без місця
  коштує дорожче за відсутнє повідомлення.
}
unit kistochka_types;

{$mode objfpc}{$H+}

interface

uses
  kistochka_ast, kistochka_symbols, kistochka_lexer;

type
  TTypeKind = (
    tyUnknown, tyInteger, tyBoolean, tyChar, tyPointer,
    tyArray, tyRecord, tyEnum
  );

  TTypeId = LongInt;

  TType = record
    Kind: TTypeKind;
    Size: LongInt;
    Signed: Boolean;
    Base: TTypeId;
    Count: LongInt;
    { Нижня межа масиву. Потрібна, щоб ловити b[99] при array[0..7]:
      без неї відома лише кількість, а не звідки вона рахується. }
    LowBound: LongInt;
  end;

  TTypeErrorCode = (
    teNone, teUnknownName, teUnknownType, teTypeMismatch,
    teArgCount, teNotCallable, teIndexRange, teCaseOverlap, teNotBoolean
  );

  TTypeError = record
    Code: TTypeErrorCode;
    Line: LongInt;
    Column: LongInt;
  end;

  TTypeTable = record
    Types: array of TType;
  end;

  TTypeErrors = record
    Items: array of TTypeError;
  end;

  PSymbolTable = ^TSymbolTable;

  TCheckContext = record
    Ast: PAst;
    Symbols: PSymbolTable;
    Source: PChar;
    Types: TTypeTable;
    Errors: TTypeErrors;
    { Глибина згортки сталих. Константа може посилатись на іншу, і без
      межі «a = b; b = a» зациклило б компілятор. }
    ConstDepth: LongInt;
  end;

const
  NoType: TTypeId = 0;

procedure TypeInit(var C: TCheckContext; Ast: PAst; Symbols: PSymbolTable;
  const Source: PChar);
function TypeAdd(var C: TCheckContext; Kind: TTypeKind; Size: LongInt;
  Signed: Boolean; Base: TTypeId; Count: LongInt): TTypeId;
function TypeGet(const C: TCheckContext; Id: TTypeId): TType;
function TypeCount(const C: TCheckContext): LongInt;

function TypeFromNode(var C: TCheckContext; NodeId: TNodeId): TTypeId;
function TypeOfExpr(var C: TCheckContext; NodeId: TNodeId): TTypeId;
function TypeCheckAll(var C: TCheckContext): LongInt;

function TypeErrorCount(const C: TCheckContext): LongInt;
function TypeErrorAt(const C: TCheckContext; Index: LongInt): TTypeError;
function TypeErrorCodeName(Code: TTypeErrorCode): PChar;

implementation

procedure TypeInit(var C: TCheckContext; Ast: PAst; Symbols: PSymbolTable;
  const Source: PChar);
begin
  C.Ast := Ast;
  C.Symbols := Symbols;
  C.Source := Source;
  SetLength(C.Types.Types, 0);
  SetLength(C.Errors.Items, 0);
  C.ConstDepth := 0;
end;

function TypeAdd(var C: TCheckContext; Kind: TTypeKind; Size: LongInt;
  Signed: Boolean; Base: TTypeId; Count: LongInt): TTypeId;
var
  T: TType;
begin
  FillChar(T, SizeOf(T), 0);
  T.Kind := Kind;
  T.Size := Size;
  T.Signed := Signed;
  T.Base := Base;
  T.Count := Count;
  T.LowBound := 0;
  SetLength(C.Types.Types, Length(C.Types.Types) + 1);
  C.Types.Types[High(C.Types.Types)] := T;
  Result := Length(C.Types.Types);
end;

function TypeGet(const C: TCheckContext; Id: TTypeId): TType;
begin
  if (Id < 1) or (Id > Length(C.Types.Types)) then
  begin
    FillChar(Result, SizeOf(Result), 0);
    Result.Kind := tyUnknown;
    Exit;
  end;
  Result := C.Types.Types[Id - 1];
end;

function TypeCount(const C: TCheckContext): LongInt;
begin
  Result := Length(C.Types.Types);
end;

procedure AddError(var C: TCheckContext; Code: TTypeErrorCode;
  Line, Column: LongInt);
var
  E: TTypeError;
begin
  E.Code := Code;
  E.Line := Line;
  E.Column := Column;
  SetLength(C.Errors.Items, Length(C.Errors.Items) + 1);
  C.Errors.Items[High(C.Errors.Items)] := E;
end;

function TypeErrorCount(const C: TCheckContext): LongInt;
begin
  Result := Length(C.Errors.Items);
end;

function TypeErrorAt(const C: TCheckContext; Index: LongInt): TTypeError;
begin
  if (Index < 0) or (Index >= Length(C.Errors.Items)) then
  begin
    FillChar(Result, SizeOf(Result), 0);
    Exit;
  end;
  Result := C.Errors.Items[Index];
end;

function TypeErrorCodeName(Code: TTypeErrorCode): PChar;
begin
  case Code of
    teUnknownName: Result := 'невідоме ім''я';
    teUnknownType: Result := 'невідомий тип';
    teTypeMismatch: Result := 'типи не збігаються';
    teArgCount: Result := 'невірна кількість аргументів';
    teNotCallable: Result := 'не підпрограма';
    teIndexRange: Result := 'індекс за межами масиву';
    teCaseOverlap: Result := 'гілки case перекриваються';
    teNotBoolean: Result := 'умова не логічного типу';
  else
    Result := 'немає помилки';
  end;
end;

{ Порівнюємо з переліком, а не з числами: числові значення змінюються
  від найменшої правки лексера, і тоді LongInt мовчки став би байтом. }
function BuiltinType(var C: TCheckContext; TokenKind: LongInt): TTypeId;
begin
  case TTokenKind(TokenKind) of
    tkByte:     Result := TypeAdd(C, tyInteger, 1, False, NoType, 0);
    tkWord:     Result := TypeAdd(C, tyInteger, 2, False, NoType, 0);
    tkLongWord: Result := TypeAdd(C, tyInteger, 4, False, NoType, 0);
    tkQWord:    Result := TypeAdd(C, tyInteger, 8, False, NoType, 0);
    tkLongInt:  Result := TypeAdd(C, tyInteger, 4, True, NoType, 0);
    tkInt64:    Result := TypeAdd(C, tyInteger, 8, True, NoType, 0);
    tkBoolean:  Result := TypeAdd(C, tyBoolean, 1, False, NoType, 0);
    tkChar:     Result := TypeAdd(C, tyChar, 1, False, NoType, 0);
  else
    Result := TypeAdd(C, tyPointer, 8, False, NoType, 0);
  end;
end;

function EvalConst(var C: TCheckContext; Id: TNodeId; out V: LongInt): Boolean; forward;
function TypeSizeOf(const C: TCheckContext; Id: TTypeId): LongInt; forward;

function TypeFromNode(var C: TCheckContext; NodeId: TNodeId): TTypeId;
var
  N, B, LoN, HiN: TNode;
  Sym: TSymbol;
  SymId: TSymbolId;
  ElemType: TTypeId;
  Count, LowVal, LoVal, HiVal: LongInt;
  OkLo, OkHi: Boolean;
begin
  Result := NoType;
  if (C.Ast = nil) or (NodeId = NoNode) then
    Exit;
  N := AstNode(C.Ast^, NodeId);
  case N.Kind of
    nkTypeNamed:
      begin
        if N.NameLen > 0 then
        begin
          SymId := SymLookup(C.Symbols^, N.NameOff, N.NameLen, C.Source);
          if SymId = NoSymbol then
          begin
            AddError(C, teUnknownType, N.Line, N.Column);
            Exit;
          end;
          Sym := SymGet(C.Symbols^, SymId);
          if Sym.Kind <> skType then
          begin
            AddError(C, teUnknownType, N.Line, N.Column);
            Exit;
          end;
          Result := TypeFromNode(C, Sym.TypeNode);
        end
        else
          Result := BuiltinType(C, LongInt(N.Value));
      end;

    nkTypePointer:
      Result := TypeAdd(C, tyPointer, 8, False, TypeFromNode(C, N.Left), 0);

    nkTypeArray:
      begin
        ElemType := TypeFromNode(C, N.Left);
        Count := 0;
        LowVal := 0;
        { Кількість беремо лише зі сталих меж. Якщо межа — вираз, це
          не помилка: Count лишається 0, тобто «не знаю», і перевірка
          розмірів просто не спрацює. }
        if N.Right <> NoNode then
        begin
          B := AstNode(C.Ast^, N.Right);
          if (B.Left <> NoNode) and (B.Right <> NoNode) then
          begin
            LoN := AstNode(C.Ast^, B.Left);
            HiN := AstNode(C.Ast^, B.Right);
            OkLo := EvalConst(C, B.Left, LoVal);
            OkHi := EvalConst(C, B.Right, HiVal);
            if OkLo and OkHi and (HiVal >= LoVal) then
            begin
              Count := HiVal - LoVal + 1;
              LowVal := LoVal;
            end;
          end;
        end;
        Result := TypeAdd(C, tyArray, TypeSizeOf(C, ElemType), False,
          ElemType, Count);
        if Result <> NoType then
          C.Types.Types[Result - 1].LowBound := LowVal;
      end;

    nkTypeRecord:
      { Base запису — ланцюжок полів, а не тип. Це єдине місце, де Base
        означає не тип, і краще назвати це вголос, ніж залишити
        здогад. }
      Result := TypeAdd(C, tyRecord, 0, False, N.Left, 0);
  end;
end;

{ Тип поля запису за іменем. Порожній результат — «не знаю» або
  помилка; різницю видно з TypeErrorCount. }
function FieldTypeOf(var C: TCheckContext; RecType: TTypeId; NameNodeId: TNodeId;
  Line, Column: LongInt): TTypeId; forward;

{ Зсув поля в записі. Ok=False, якщо поля немає або тип не запис. }
procedure FieldOffsetOf(var C: TCheckContext; RecType: TTypeId;
  NameNodeId: TNodeId; out Off: LongInt; out Ok: Boolean); forward;
function AssignCompatible(const C: TCheckContext; Dst, Src: TTypeId): Boolean; forward;

{ Перевірити виклик: чи ім'я — підпрограма, чи збігається кількість
  аргументів і чи сумісний кожен із типом параметра. Без цього
  «Add(''рядок'', 2)» проходив би мовчки. }
{ Вбудовані підпрограми. Вони не оголошені в джерелі, тому в таблиці
  символів їх немає — але «WriteLn(x)» мусить бути відомим, інакше
  кожна програма з виводом отримує «невідоме ім'я».

  Порівнюємо з текстом джерела: жодних вигаданих зсувів у таблиці. }
function IsBuiltinName(const C: TCheckContext; Off, Len: LongInt): Boolean;
const
  Names: array[0..7] of string = (
    'WriteLn', 'Write', 'Halt', 'Inc', 'Dec', 'Ord', 'Chr', 'Exit');
var
  I, J: LongInt;
  Same: Boolean;
begin
  Result := False;
  for I := 0 to High(Names) do
  begin
    if Length(Names[I]) <> Len then
      Continue;
    Same := True;
    for J := 1 to Len do
      if C.Source[Off + J - 1] <> Names[I][J] then
      begin
        Same := False;
        Break;
      end;
    if Same then
      Exit(True);
  end;
end;

function CheckCall(var C: TCheckContext; CallNode: TNodeId;
  out RetType: TTypeId): Boolean;
var
  N, Param, NameNode: TNode;
  NameIdx: TNodeId;
  SymId: TSymbolId;
  Sym: TSymbol;
  Routine, ParamId, ArgId: TNodeId;
  ArgType, ParamType: TTypeId;
  Given, Wanted: LongInt;
begin
  Result := False;
  RetType := NoType;
  N := AstNode(C.Ast^, CallNode);
  NameNode := AstNode(C.Ast^, N.Left);
  SymId := SymLookup(C.Symbols^, NameNode.NameOff, NameNode.NameLen, C.Source);
  if SymId = NoSymbol then
  begin
    { Вбудовані приймаємо без перевірки аргументів: їхні підписи — не
      частина нашої мови, і вигадувати їх означало б збрехати про те,
      що ми перевірили. }
    if IsBuiltinName(C, NameNode.NameOff, NameNode.NameLen) then
    begin
      { Підписи вбудованих не перевіряємо — вони не частина нашої мови.
        Але АРГУМЕНТИ обійти мусимо: інакше WriteLn(Q.X) не типізується
        взагалі, і зсув поля не потрапляє у вузол. Саме через це поля
        запису-параметра лягали на 0. }
      ArgId := AstNode(C.Ast^, CallNode).Right;
      while ArgId <> NoNode do
      begin
        TypeOfExpr(C, ArgId);
        ArgId := AstNode(C.Ast^, ArgId).Next;
      end;
      Result := True;
      Exit;
    end;
    AddError(C, teUnknownName, NameNode.Line, NameNode.Column);
    Exit;
  end;
  Sym := SymGet(C.Symbols^, SymId);
  if (Sym.Kind <> skProcedure) and (Sym.Kind <> skFunction) then
  begin
    AddError(C, teNotCallable, NameNode.Line, NameNode.Column);
    Exit;
  end;

  Routine := Sym.DeclNode;
  if Routine = NoNode then
    Exit;
  N := AstNode(C.Ast^, Routine);
  RetType := TypeFromNode(C, N.Right);

  { Порахувати, скільки дали й скільки треба. }
  Given := 0;
  ArgId := AstNode(C.Ast^, CallNode).Right;
  while ArgId <> NoNode do
  begin
    Inc(Given);
    ArgId := AstNode(C.Ast^, ArgId).Next;
  end;
  { «A, B: LongInt» — це ОДИН вузол параметра, але ДВА аргументи.
    Рахувати треба імена, а не групи: інакше Add(1, 2) при такому
    підписі давав би «невірна кількість аргументів». }
  Wanted := 0;
  ParamId := N.Params;
  while ParamId <> NoNode do
  begin
    Param := AstNode(C.Ast^, ParamId);
    ArgId := Param.Left;
    while ArgId <> NoNode do
    begin
      Inc(Wanted);
      ArgId := AstNode(C.Ast^, ArgId).Next;
    end;
    ParamId := Param.Next;
  end;

  if Given <> Wanted then
  begin
    AddError(C, teArgCount, NameNode.Line, NameNode.Column);
    Exit;
  end;

  { Кожен аргумент зіставляємо з його іменем у групі параметрів. }
  ArgId := AstNode(C.Ast^, CallNode).Right;
  ParamId := N.Params;
  while ParamId <> NoNode do
  begin
    Param := AstNode(C.Ast^, ParamId);
    ParamType := TypeFromNode(C, Param.Right);
    NameIdx := Param.Left;
    while NameIdx <> NoNode do
    begin
      if ArgId = NoNode then
        Break;
      ArgType := TypeOfExpr(C, ArgId);
      if not AssignCompatible(C, ParamType, ArgType) then
      begin
        AddError(C, teTypeMismatch, AstNode(C.Ast^, ArgId).Line,
          AstNode(C.Ast^, ArgId).Column);
        Exit;
      end;
      ArgId := AstNode(C.Ast^, ArgId).Next;
      NameIdx := AstNode(C.Ast^, NameIdx).Next;
    end;
    ParamId := Param.Next;
  end;
  Result := True;
end;

{ Стале значення цілочисельного виразу. False означає «не сталий» —
  і це не помилка: так позначається те, що згорнути не вдалося. }
function EvalConst(var C: TCheckContext; Id: TNodeId; out V: LongInt): Boolean;
var
  N: TNode;
  A, B: LongInt;
  OkA, OkB: Boolean;
  SymId: TSymbolId;
  Sym: TSymbol;
begin
  Result := False;
  V := 0;
  if (C.Ast = nil) or (Id = NoNode) then
    Exit;
  N := AstNode(C.Ast^, Id);
  case N.Kind of
    nkInteger:
      begin
        V := LongInt(N.Value);
        Result := True;
      end;
    nkUnaryMinus:
      begin
        if EvalConst(C, N.Left, A) then
        begin
          V := -A;
          Result := True;
        end;
      end;
    nkUnaryPlus:
      Result := EvalConst(C, N.Left, V);

    nkIdentifier:
      begin
        { Стала може бути названа іменем: «case MaxRegions of». Без
          цього такі гілки не згортались і мовчки проходили повз
          перевірку перекриттів. }
        if C.ConstDepth >= 16 then
          Exit;
        SymId := SymLookup(C.Symbols^, N.NameOff, N.NameLen, C.Source);
        if SymId = NoSymbol then
          Exit;
        Sym := SymGet(C.Symbols^, SymId);
        if Sym.Kind <> skConst then
          Exit;
        Inc(C.ConstDepth);
        Result := EvalConst(C, AstNode(C.Ast^, Sym.DeclNode).Right, V);
        Dec(C.ConstDepth);
      end;
    nkAdd, nkSub, nkMul, nkIntDiv, nkMod, nkShl, nkShr:
      begin
        OkA := EvalConst(C, N.Left, A);
        OkB := EvalConst(C, N.Right, B);
        if not (OkA and OkB) then
          Exit;
        case N.Kind of
          nkAdd: V := A + B;
          nkSub: V := A - B;
          nkMul: V := A * B;
          nkIntDiv: if B = 0 then Exit else V := A div B;
          nkMod: if B = 0 then Exit else V := A mod B;
          nkShl: V := A shl B;
        else
          V := A shr B;
        end;
        Result := True;
      end;
  end;
end;

{ Розмір типу в байтах. Бекенд має свій SizeOfType, але перевірці
  типів він потрібен для nkIndex — щоб записати крок індексації у вузол. }
function TypeSizeOf(const C: TCheckContext; Id: TTypeId): LongInt;
var T: TType;
begin
  Result := 8;
  if Id = NoType then Exit;
  T := TypeGet(C, Id);
  case T.Kind of
    tyArray: Result := TypeSizeOf(C, T.Base) * T.Count;
    tyRecord: Result := T.Size;
    tyChar, tyBoolean: Result := 8;
    tyInteger: if T.Size > 0 then Result := T.Size else Result := 8;
  else
    Result := 8;
  end;
end;

function IsInt(const C: TCheckContext; Id: TTypeId): Boolean;
begin
  Result := TypeGet(C, Id).Kind = tyInteger;
end;

function TypeOfExpr(var C: TCheckContext; NodeId: TNodeId): TTypeId;
var
  N: TNode;
  LT, RT: TTypeId;
  ArrT: TType;
  IdxVal, Off: LongInt;
  OffOk: Boolean;
  SymId: TSymbolId;
  Sym: TSymbol;
begin
  Result := NoType;
  if (C.Ast = nil) or (NodeId = NoNode) then
    Exit;
  N := AstNode(C.Ast^, NodeId);

  case N.Kind of
    nkInteger:
      Result := TypeAdd(C, tyInteger, 8, True, NoType, 0);

    nkCharacter:
      Result := TypeAdd(C, tyChar, 1, False, NoType, 0);

    nkTrue, nkFalse:
      Result := TypeAdd(C, tyBoolean, 1, False, NoType, 0);

    nkNil:
      Result := TypeAdd(C, tyPointer, 8, False, NoType, 0);

    nkIdentifier:
      begin
        SymId := SymLookup(C.Symbols^, N.NameOff, N.NameLen, C.Source);
        if SymId = NoSymbol then
        begin
          AddError(C, teUnknownName, N.Line, N.Column);
          Exit;
        end;
        Sym := SymGet(C.Symbols^, SymId);
        Result := TypeFromNode(C, Sym.TypeNode);
      end;

    nkCast:
      begin
        { Тип приведення — це тип, а не «не знаю». }
        TypeOfExpr(C, N.Left);
        Result := BuiltinType(C, LongInt(N.Value));
      end;
    nkUnaryNot:
      begin
        LT := TypeOfExpr(C, N.Left);
        if TypeGet(C, LT).Kind = tyBoolean then
        begin
          Result := LT;
          C.Ast^.Nodes[NodeId - 1].Logical := True;
        end;
      end;

    nkUnaryMinus, nkUnaryPlus:
      begin
        LT := TypeOfExpr(C, N.Left);
        if IsInt(C, LT) then
          Result := LT;
      end;

    nkAdd, nkSub, nkMul, nkIntDiv, nkMod, nkShl, nkShr:
      begin
        LT := TypeOfExpr(C, N.Left);
        RT := TypeOfExpr(C, N.Right);
        if IsInt(C, LT) and IsInt(C, RT) then
          Result := LT;
      end;

    nkAnd, nkOr, nkXor:
      begin
        LT := TypeOfExpr(C, N.Left);
        RT := TypeOfExpr(C, N.Right);
        if (TypeGet(C, LT).Kind = tyBoolean) and
           (TypeGet(C, RT).Kind = tyBoolean) then
          Result := LT
        else if IsInt(C, LT) and IsInt(C, RT) then
          Result := LT;
      end;

    nkCall:
      begin
        CheckCall(C, NodeId, Result);
      end;

    nkCaseRange:
      begin
        { Обидва кінці діапазону мусять бути цілочисельними. Без цього
          «1..true» проходив би: TypeOfExpr не знав цього вузла й
          повертав «не знаю», а «не знаю» помилкою не вважається. }
        LT := TypeOfExpr(C, N.Left);
        RT := TypeOfExpr(C, N.Right);
        if (LT <> NoType) and (TypeGet(C, LT).Kind <> tyInteger) then
          AddError(C, teTypeMismatch, N.Line, N.Column);
        if (RT <> NoType) and (TypeGet(C, RT).Kind <> tyInteger) then
          AddError(C, teTypeMismatch, N.Line, N.Column);
        Result := TypeAdd(C, tyInteger, 8, True, NoType, 0);
      end;

    nkField:
      begin
        { База мусить бути записом, а ім'я — його полем. }
        LT := TypeOfExpr(C, N.Left);
        Result := FieldTypeOf(C, LT, N.Right, N.Line, N.Column);
        { Зсув ЗАПИСУЄМО у вузол: бекенд не має таблиці символів для
          параметрів і локальних, тому без цього всі поля лягали на 0. }
        FieldOffsetOf(C, LT, N.Right, Off, OffOk);
        if OffOk then
        begin
          C.Ast^.Nodes[NodeId - 1].FieldOff := Off;
          C.Ast^.Nodes[NodeId - 1].FieldSet := True;
        end;
      end;

    nkIndex:
      begin
        { База мусить бути масивом; результат — тип елемента. }
        LT := TypeOfExpr(C, N.Left);
        RT := TypeOfExpr(C, N.Right);
        if (RT <> NoType) and (TypeGet(C, RT).Kind <> tyInteger) then
          AddError(C, teTypeMismatch, N.Line, N.Column);
        if TypeGet(C, LT).Kind = tyArray then
        begin
          ArrT := TypeGet(C, LT);
          Result := ArrT.Base;
          { Розмір елемента й нижню межу ЗАПИСУЄМО у вузол: бекенд не
            має таблиці символів для локальних, тому без цього A[3] при
            array[1..3] адресувався як base+3*8 і писав у збережений
            %rbp — SIGSEGV у рекурсії. }
          C.Ast^.Nodes[NodeId - 1].ElemSize := ArrT.Size;
          C.Ast^.Nodes[NodeId - 1].LowBnd := ArrT.LowBound;
          C.Ast^.Nodes[NodeId - 1].IdxSet := True;
          { Вихід за межі ловимо ЛИШЕ для сталого індексу. Для змінного
            це питання часу виконання, і вдавати, що ми його перевірили,
            було б брехнею. }
          if (ArrT.Count > 0) and EvalConst(C, N.Right, IdxVal) then
            if (IdxVal < ArrT.LowBound) or
               (IdxVal > ArrT.LowBound + ArrT.Count - 1) then
              AddError(C, teIndexRange, N.Line, N.Column);
        end
        else if LT <> NoType then
          AddError(C, teTypeMismatch, N.Line, N.Column);
      end;

    nkEq, nkNe, nkLt, nkLe, nkGt, nkGe:
      begin
        LT := TypeOfExpr(C, N.Left);
        RT := TypeOfExpr(C, N.Right);
        if (LT <> NoType) and (RT <> NoType) and
           (TypeGet(C, LT).Kind <> TypeGet(C, RT).Kind) then
          AddError(C, teTypeMismatch, N.Line, N.Column);
        { Правило FPC: якщо ХОЧ ОДИН операнд беззнаковий, порівняння
          беззнакове. }
        if (LT <> NoType) and (RT <> NoType) and
           ((not TypeGet(C, LT).Signed) or (not TypeGet(C, RT).Signed)) then
          C.Ast^.Nodes[NodeId - 1].UnsignedCmp := True;
        Result := TypeAdd(C, tyBoolean, 1, False, NoType, 0);
      end;
  end;
end;

procedure FieldOffsetOf(var C: TCheckContext; RecType: TTypeId;
  NameNodeId: TNodeId; out Off: LongInt; out Ok: Boolean);
var
  T: TType;
  Fields, NameId: TNodeId;
  Field, NameNode, Want: TNode;
  Same: Boolean;
  I, Cur: LongInt;
begin
  Off := 0; Ok := False;
  if RecType = NoType then Exit;
  T := TypeGet(C, RecType);
  if T.Kind <> tyRecord then Exit;
  Want := AstNode(C.Ast^, NameNodeId);
  Cur := 0;
  Fields := T.Base;
  while Fields <> NoNode do
  begin
    Field := AstNode(C.Ast^, Fields);
    NameId := Field.Left;
    while NameId <> NoNode do
    begin
      NameNode := AstNode(C.Ast^, NameId);
      Same := NameNode.NameLen = Want.NameLen;
      if Same then
        for I := 0 to NameNode.NameLen - 1 do
          if C.Source[NameNode.NameOff + I] <> C.Source[Want.NameOff + I] then
          begin
            Same := False;
            Break;
          end;
      if Same then
      begin
        Off := Cur; Ok := True;
        Exit;
      end;
      Cur := Cur + 8;
      NameId := NameNode.Next;
    end;
    Fields := Field.Next;
  end;
end;

function FieldTypeOf(var C: TCheckContext; RecType: TTypeId; NameNodeId: TNodeId;
  Line, Column: LongInt): TTypeId;
var
  T: TType;
  Fields, NameId: TNodeId;
  Field, NameNode: TNode;
  Want: TNode;
  Same: Boolean;
  I: LongInt;
begin
  Result := NoType;
  if RecType = NoType then
    Exit;
  T := TypeGet(C, RecType);
  if T.Kind <> tyRecord then
  begin
    AddError(C, teTypeMismatch, Line, Column);
    Exit;
  end;
  Want := AstNode(C.Ast^, NameNodeId);
  Fields := T.Base;
  while Fields <> NoNode do
  begin
    Field := AstNode(C.Ast^, Fields);
    NameId := Field.Left;
    while NameId <> NoNode do
    begin
      NameNode := AstNode(C.Ast^, NameId);
      Same := NameNode.NameLen = Want.NameLen;
      if Same then
        for I := 0 to NameNode.NameLen - 1 do
          if C.Source[NameNode.NameOff + I] <> C.Source[Want.NameOff + I] then
          begin
            Same := False;
            Break;
          end;
      if Same then
        Exit(TypeFromNode(C, Field.Right));
      NameId := NameNode.Next;
    end;
    Fields := Field.Next;
  end;
  { Поля немає — це помилка, а не «не знаю». }
  AddError(C, teUnknownName, Line, Column);
end;

function AssignCompatible(const C: TCheckContext; Dst, Src: TTypeId): Boolean;
var
  D, S: TType;
begin
  if (Dst = NoType) or (Src = NoType) then
    Exit(True);
  D := TypeGet(C, Dst);
  S := TypeGet(C, Src);
  if D.Kind <> S.Kind then
    Exit(False);
  case D.Kind of
    tyArray: Result := (D.Base = S.Base) and (D.Count = S.Count);
    tyPointer: Result := D.Base = S.Base;
  else
    Result := True;
  end;
end;

{ Перекриття гілок case. Дві гілки, що претендують на те саме
  значення, — це помилка: яка виграє, залежить від порядку, і FPC на
  це скаржиться. Ми мусимо скаржитись раніше.

  Діапазони НЕ розгортаємо в окремі значення: «0..1000000» розгорнулось
  би в мільйон записів. Тримаємо інтервали й порівнюємо їх попарно. }
procedure CheckCaseOverlaps(var C: TCheckContext; CaseNode: TNodeId);
type
  TInterval = record Lo, Hi: LongInt; Known: Boolean; Line, Column: LongInt; end;
var
  N, Br: TNode;
  BranchId, ConstId: TNodeId;
  Bounds: array of TInterval;
  I: LongInt;
  V: LongInt;
  Ok, Ok2: Boolean;
  Lo, Hi: LongInt;
  Overlap: Boolean;
begin
  N := AstNode(C.Ast^, CaseNode);
  SetLength(Bounds, 0);
  BranchId := N.Right;
  while BranchId <> NoNode do
  begin
    Br := AstNode(C.Ast^, BranchId);
    ConstId := Br.Left;
    while ConstId <> NoNode do
    begin
      Ok := False;
      Lo := 0;
      Hi := 0;
      if AstNode(C.Ast^, ConstId).Kind = nkCaseRange then
      begin
        Ok := EvalConst(C, AstNode(C.Ast^, ConstId).Left, Lo);
        Ok2 := EvalConst(C, AstNode(C.Ast^, ConstId).Right, Hi);
        Ok := Ok and Ok2;
      end
      else
      begin
        Ok := EvalConst(C, ConstId, V);
        Lo := V;
        Hi := V;
      end;

      if Ok then
      begin
        Overlap := False;
        for I := 0 to High(Bounds) do
          if Bounds[I].Known and (Lo <= Bounds[I].Hi) and (Hi >= Bounds[I].Lo) then
            Overlap := True;
        if Overlap then
          AddError(C, teCaseOverlap, AstNode(C.Ast^, ConstId).Line,
            AstNode(C.Ast^, ConstId).Column);
        SetLength(Bounds, Length(Bounds) + 1);
        Bounds[High(Bounds)].Lo := Lo;
        Bounds[High(Bounds)].Hi := Hi;
        Bounds[High(Bounds)].Known := True;
        Bounds[High(Bounds)].Line := AstNode(C.Ast^, ConstId).Line;
        Bounds[High(Bounds)].Column := AstNode(C.Ast^, ConstId).Column;
      end;
      ConstId := AstNode(C.Ast^, ConstId).Next;
    end;
    BranchId := Br.Next;
  end;
end;

function CheckStatement(var C: TCheckContext; NodeId: TNodeId): LongInt; forward;

{ Умова мусить бути логічною. Без цього «while x do» при x <> 0 дає
  ВІЧНИЙ ЦИКЛ у нативному коді, і жодного попередження. NoType не
  вважаємо помилкою: це «не знаю», а не «неправильно». }
procedure CheckCondition(var C: TCheckContext; CondId: TNodeId;
  Line, Column: LongInt); forward;

{ Обійти ланцюжок операторів через Next. }
procedure CheckCondition(var C: TCheckContext; CondId: TNodeId;
  Line, Column: LongInt);
var T: TTypeId;
begin
  T := TypeOfExpr(C, CondId);
  if (T <> NoType) and (TypeGet(C, T).Kind <> tyBoolean) then
    AddError(C, teNotBoolean, Line, Column);
end;

function CheckChain(var C: TCheckContext; Id: TNodeId): LongInt;
var Cur: TNodeId; N: TNode;
begin
  Result := 0;
  Cur := Id;
  while Cur <> NoNode do
  begin
    N := AstNode(C.Ast^, Cur);
    Inc(Result, CheckStatement(C, Cur));
    Cur := N.Next;
  end;
end;

function CheckStatement(var C: TCheckContext; NodeId: TNodeId): LongInt;
var
  N, Cur, Br: TNode;
  DstType, SrcType, RetType: TTypeId;
  BranchId, ConstId: TNodeId;
  Walk: TNodeId;
begin
  Result := 0;
  if (C.Ast = nil) or (NodeId = NoNode) then
    Exit;
  N := AstNode(C.Ast^, NodeId);
  case N.Kind of
    nkAssign:
      begin
        DstType := TypeOfExpr(C, N.Left);
        SrcType := TypeOfExpr(C, N.Right);
        if not AssignCompatible(C, DstType, SrcType) then
        begin
          AddError(C, teTypeMismatch, N.Line, N.Column);
          Inc(Result);
        end;
      end;

    nkCompound:
      begin
        Walk := N.Left;
        while Walk <> NoNode do
        begin
          Cur := AstNode(C.Ast^, Walk);
          Inc(Result, CheckStatement(C, Walk));
          Walk := Cur.Next;
        end;
      end;

    nkCallStmt:
      begin
        { Виклик-оператор теж перевіряємо: без цього «Clear(''рядок'')»
          проходив би, хоч параметр цілочисельний. }
        RetType := NoType;
        CheckCall(C, NodeId, RetType);
        Inc(Result);
      end;

    nkIf:
      begin
        CheckCondition(C, N.Left, N.Line, N.Column);
        Inc(Result, CheckStatement(C, N.Right));
        { Гілка else теж мусить перевірятись: інакше «x := True» там
          проходить без єдиної помилки. }
        if N.ElseBody <> NoNode then
          Inc(Result, CheckStatement(C, N.ElseBody));
      end;

    nkWhile:
      begin
        CheckCondition(C, N.Left, N.Line, N.Column);
        Inc(Result, CheckStatement(C, N.Right));
      end;

    nkFor:
      begin
        { Змінна циклу мусить бути оголошена й цілочисельна, межі —
          цілочисельні. Без цього «for i := 1 to 3» при неоголошеному i
          проходив би, і згенерований код не зібрався б. }
        DstType := TypeOfExpr(C, N.Left);
        if (DstType <> NoType) and (TypeGet(C, DstType).Kind <> tyInteger) then
          AddError(C, teTypeMismatch, N.Line, N.Column);
        SrcType := TypeOfExpr(C, N.FromNode);
        if (SrcType <> NoType) and (TypeGet(C, SrcType).Kind <> tyInteger) then
          AddError(C, teTypeMismatch, N.Line, N.Column);
        SrcType := TypeOfExpr(C, N.ToNode);
        if (SrcType <> NoType) and (TypeGet(C, SrcType).Kind <> tyInteger) then
          AddError(C, teTypeMismatch, N.Line, N.Column);
        Inc(Result, CheckStatement(C, N.Right));
      end;

    nkCase:
      begin
        { Селектор мусить бути цілочисельним, і кожна гілка теж. }
        CheckCaseOverlaps(C, NodeId);
        DstType := TypeOfExpr(C, N.Left);
        if (DstType <> NoType) and (TypeGet(C, DstType).Kind <> tyInteger) then
          AddError(C, teTypeMismatch, N.Line, N.Column);
        BranchId := N.Right;
        while BranchId <> NoNode do
        begin
          Br := AstNode(C.Ast^, BranchId);
          ConstId := Br.Left;
          while ConstId <> NoNode do
          begin
            SrcType := TypeOfExpr(C, ConstId);
            if (SrcType <> NoType) and (TypeGet(C, SrcType).Kind <> tyInteger) then
              AddError(C, teTypeMismatch, AstNode(C.Ast^, ConstId).Line,
                AstNode(C.Ast^, ConstId).Column);
            ConstId := AstNode(C.Ast^, ConstId).Next;
          end;
          Inc(Result, CheckStatement(C, Br.Right));
          BranchId := Br.Next;
        end;
        if N.ElseBody <> NoNode then
          { У case ElseBody — ланцюжок, а не один вузол. }
          Inc(Result, CheckChain(C, N.ElseBody));
      end;

    nkRepeat:
      begin
        Inc(Result, CheckStatement(C, N.Left));
        CheckCondition(C, N.Right, N.Line, N.Column);
      end;
  end;
end;

{ Перевірити тіло однієї підпрограми: відкрити область, покласти
  параметри, обійти оператори, закрити область.

  Без цього «function F: LongInt; begin F := true end» проходила б
  мовчки: TypeCheckAll обходив лише тіло програми. }
procedure CheckRoutine(var C: TCheckContext; RoutineId: TNodeId);
var
  N, Param, NameNode: TNode;
  ParamId, NameId, Walk: TNodeId;
begin
  N := AstNode(C.Ast^, RoutineId);
  SymPushScope(C.Symbols^);

  ParamId := N.Params;
  while ParamId <> NoNode do
  begin
    Param := AstNode(C.Ast^, ParamId);
    NameId := Param.Left;
    while NameId <> NoNode do
    begin
      NameNode := AstNode(C.Ast^, NameId);
      if NameNode.Kind = nkIdentifier then
        SymDeclare(C.Symbols^, skParam, NameNode.NameOff, NameNode.NameLen,
          ParamId, Param.Right, C.Source);
      NameId := NameNode.Next;
    end;
    ParamId := Param.Next;
  end;

  { Локальні змінні — в ту саму область. Без них «var t: LongInt»
    усередині процедури давало «невідоме ім'я» на кожне вживання. }
  if N.Left <> NoNode then
  begin
    Walk := AstNode(C.Ast^, N.Left).Next;
    while Walk <> NoNode do
    begin
      if AstNode(C.Ast^, Walk).Kind = nkVarDecl then
      begin
        NameId := AstNode(C.Ast^, Walk).Left;
        while NameId <> NoNode do
        begin
          NameNode := AstNode(C.Ast^, NameId);
          if NameNode.Kind = nkIdentifier then
            SymDeclare(C.Symbols^, skVar, NameNode.NameOff, NameNode.NameLen,
              Walk, AstNode(C.Ast^, Walk).Right, C.Source);
          NameId := NameNode.Next;
        end;
      end;
      Walk := AstNode(C.Ast^, Walk).Next;
    end;
  end;

  { Тіло — складений оператор у ланцюжку під вузлом імені. }
  if N.Left <> NoNode then
  begin
    Walk := AstNode(C.Ast^, N.Left).Next;
    while Walk <> NoNode do
    begin
      if AstNode(C.Ast^, Walk).Kind = nkCompound then
      begin
        CheckStatement(C, Walk);
        Break;
      end;
      Walk := AstNode(C.Ast^, Walk).Next;
    end;
  end;

  SymPopScope(C.Symbols^);
end;

function TypeCheckAll(var C: TCheckContext): LongInt;
var
  Id: TNodeId;
  N: TNode;
  Body: TNodeId;
begin
  Result := 0;
  if (C.Ast = nil) or (C.Ast^.Root = NoNode) then
    Exit;
  Body := NoNode;
  Id := C.Ast^.Root;
  while Id <> NoNode do
  begin
    N := AstNode(C.Ast^, Id);
    if N.Kind = nkCompound then
      Body := Id
    else if N.Kind = nkRoutineDecl then
      CheckRoutine(C, Id);
    Id := N.Next;
  end;
  if Body <> NoNode then
    CheckStatement(C, Body);
  { Повертаємо ЗАГАЛЬНУ кількість помилок, а не лише ті, що знайшов
    CheckStatement: teUnknownName додає TypeOfExpr, і його теж треба
    порахувати, інакше «0 помилок» при наявній помилці. }
  Result := TypeErrorCount(C);
end;

end.
