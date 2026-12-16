{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Дерево розбору Кісточки.

  Навіщо окремий юніт. Досі парсер був набором procedure, які нічого не
  повертають: він перевіряв порядок токенів і йшов далі. Дерева не
  існувало, а отже не було на чому перевіряти типи й генерувати код.

  Тут — вузли й арена. Вузол несе вид, дітей, значення й місце в
  джерелі. Імена не копіюються: зберігається зсув і довжина в
  початковому буфері, як і в лексері.

  Ідентифікатор вузла — LongInt, 1-based. Нуль означає «немає вузла»,
  і це не помилка: так позначається відсутня дитина або невдалий
  розбір.
}
unit kistochka_ast;

{$mode objfpc}{$H+}

interface

type
  TNodeId = LongInt;

  TNodeKind = (
    nkNone,
    { літерали }
    nkInteger, nkCharacter, nkTrue, nkFalse, nkNil,
    { ім'я та виклик }
    nkIdentifier, nkCall, nkIndex, nkField, nkCast,
    { унарні }
    nkUnaryPlus, nkUnaryMinus, nkUnaryNot, nkUnaryAt,
    { бінарні арифметичні }
    nkAdd, nkSub, nkMul, nkIntDiv, nkMod, nkRealDiv,
    { бінарні побітові й логічні }
    nkAnd, nkOr, nkXor, nkShl, nkShr,
    { порівняння }
    nkEq, nkNe, nkLt, nkLe, nkGt, nkGe,
    { оператори }
    nkCompound, nkAssign, nkCallStmt, nkAssemblerStatement, nkIf, nkWhile, nkFor, nkRepeat, nkCase,
    nkCaseBranch, nkCaseRange,
    { типи }
    nkTypeNamed, nkTypePointer, nkTypeArray, nkTypeRecord, nkTypeEnum, nkBound,
    { оголошення }
    nkVarDecl, nkConstDecl, nkTypeDecl, nkRoutineDecl, nkParam, nkFieldDecl
  );

  TNode = record
    Kind: TNodeKind;
    Left, Right: TNodeId;
    Next: TNodeId;       { наступний оператор у ланцюжку }
    Params: TNodeId;     { для nkRoutineDecl: ланцюжок nkParam }
    ElseBody: TNodeId;   { для nkIf: гілка else, окремо від тіла }
    { Для nkField: зсув поля, обчислений ПЕРЕВІРКОЮ ТИПІВ. Бекенд не
      може знайти його сам: на час кодогенерації параметрів і локальних
      у таблиці символів уже немає. }
    FieldOff: LongInt;
    FieldSet: Boolean;
    { Для nkIndex: розмір елемента й нижня межа, обчислені перевіркою
      типів. Бекенд не може взяти їх сам: для локального масиву імені
      в таблиці символів на час кодогенерації вже немає. }
    ElemSize: LongInt;
    LowBnd: LongInt;
    IdxSet: Boolean;
    { Вузол прийшов із підключеного юніта. Кодогенерація такі
      оголошення НЕ друкує: програма бере їх через «uses». }
    Foreign: Boolean;
    { Для nkUnaryNot: операнд логічний (а не цілий). У Pascal «not»
      перевантажене, і без цього прапорця Boolean заперечувався
      побітово: not True давало -2. }
    Logical: Boolean;
    { Для порівнянь: хоч один операнд беззнаковий → setb/seta. }
    UnsignedCmp: Boolean;
    FromNode: TNodeId;   { для nkFor: початкове значення }
    ToNode: TNodeId;     { для nkFor: кінцеве значення }
    InitExpr: TNodeId;  { для nkVarDecl: ініціалізатор після типу }
    Value: QWord;        { для nkInteger і nkCharacter }
    NameOff: LongInt;    { для nkIdentifier: зсув у джерелі }
    NameLen: LongInt;
    Line, Column: LongInt;
  end;

  PAst = ^TAst;

  TAst = record
    Nodes: array of TNode;
    { Голова ланцюжка оголошень верхнього рівня; тіло програми —
      останній елемент цього ж ланцюжка. Без цього оголошення
      розбирались і зникали: вони нікуди не чіплялись. }
    Root: TNodeId;
    { Імена з усіх «uses» — ланцюжок nkIdentifier. Раніше ParseUses
      розбирав їх і ВИКИДАВ, тому підключити юніт було неможливо. }
    UsesList: TNodeId;
  end;

const
  NoNode: TNodeId = 0;

{ Арена }
procedure AstClear(var A: TAst);
function AstCount(const A: TAst): LongInt;
function AstNode(const A: TAst; Id: TNodeId): TNode;
function AstKind(const A: TAst; Id: TNodeId): TNodeKind;

{ Побудова. Повертає ідентифікатор нового вузла. }
function AstAdd(var A: TAst; Kind: TNodeKind;
  Left, Right: TNodeId; Value: QWord; Line, Column: LongInt): TNodeId;
function AstAddName(var A: TAst; Kind: TNodeKind; NameOff, NameLen: LongInt;
  Line, Column: LongInt): TNodeId;

{ Чи це лист із відомим значенням — потрібно перевірці типів. }
function AstIsLiteral(const A: TAst; Id: TNodeId): Boolean;

{ Дописати вузол у кінець ланцюжка операторів. Повертає голову. }
function AstAppend(A: TAst; Head, Node: TNodeId): TNodeId;

implementation

procedure AstClear(var A: TAst);
begin
  SetLength(A.Nodes, 0);
  A.Root := NoNode;
end;

function AstCount(const A: TAst): LongInt;
begin
  Result := Length(A.Nodes);
end;

function AstNode(const A: TAst; Id: TNodeId): TNode;
begin
  if (Id < 1) or (Id > Length(A.Nodes)) then
  begin
    FillChar(Result, SizeOf(Result), 0);
    Result.Kind := nkNone;
    Exit;
  end;
  Result := A.Nodes[Id - 1];
end;

function AstKind(const A: TAst; Id: TNodeId): TNodeKind;
begin
  Result := AstNode(A, Id).Kind;
end;

function AstAdd(var A: TAst; Kind: TNodeKind;
  Left, Right: TNodeId; Value: QWord; Line, Column: LongInt): TNodeId;
var
  N: TNode;
begin
  FillChar(N, SizeOf(N), 0);
  N.Kind := Kind;
  N.Left := Left;
  N.Right := Right;
  N.Value := Value;
  N.Line := Line;
  N.Column := Column;
  SetLength(A.Nodes, Length(A.Nodes) + 1);
  A.Nodes[High(A.Nodes)] := N;
  Result := Length(A.Nodes);
end;

function AstAddName(var A: TAst; Kind: TNodeKind; NameOff, NameLen: LongInt;
  Line, Column: LongInt): TNodeId;
var
  Id: TNodeId;
begin
  Id := AstAdd(A, Kind, NoNode, NoNode, 0, Line, Column);
  A.Nodes[Id - 1].NameOff := NameOff;
  A.Nodes[Id - 1].NameLen := NameLen;
  Result := Id;
end;

function AstAppend(A: TAst; Head, Node: TNodeId): TNodeId;
var
  Cur: TNodeId;
begin
  if Node = NoNode then
    Exit(Head);
  if Head = NoNode then
    Exit(Node);
  Cur := Head;
  while A.Nodes[Cur - 1].Next <> NoNode do
    Cur := A.Nodes[Cur - 1].Next;
  A.Nodes[Cur - 1].Next := Node;
  Result := Head;
end;

function AstIsLiteral(const A: TAst; Id: TNodeId): Boolean;
begin
  case AstKind(A, Id) of
    nkInteger, nkCharacter, nkTrue, nkFalse, nkNil: Result := True;
  else
    Result := False;
  end;
end;

end.
