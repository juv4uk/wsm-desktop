{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Кісточка: компактна фіксована арена AST.

  Вузол посилається на вихідний текст через напіввідкритий span [Start, End).
  Текст не копіюється, рядки й динамічна пам'ять не потрібні.

  Дерево - це first-child / next-sibling. Parent зберігається явно,
  щоб перевіряти єдиного власника вузла та відкидати цикли.
}
unit kistochka_ast;

{$mode fpc}{$H-}{$J-}{$CODEPAGE UTF8}

interface

const
  KISTOCHKA_AST_MAX_NODES = 65536;
  KISTOCHKA_AST_NO_NODE = -1;
  { Модифікатори підпрограми (біти у Value вузла akRoutineDeclaration). }
  KISTOCHKA_ROUTINE_CDECL = 1;
  KISTOCHKA_ROUTINE_STDCALL = 2;
  KISTOCHKA_ROUTINE_INLINE = 4;
  KISTOCHKA_ROUTINE_FORWARD = 32;     { forward; тіло далі в цьому ж модулі }
  KISTOCHKA_ROUTINE_EXTERNAL = 16;    { external name '...': тіла нема }
  KISTOCHKA_ROUTINE_EXPORT = 8;       { public/export name '...': символ для лінкера }
  { Value вузла akParameter: параметр без типу (var X, const X, out X). }
  KISTOCHKA_PARAM_UNTYPED = 1;
  { Value вузла akVariableDeclaration: змінна з export/public name. }
  KISTOCHKA_VAR_EXPORT = 1;
  { Value вузла akArrayType: відкритий масив `array of T`. }
  KISTOCHKA_ARRAY_OPEN = 1;
  { Value вузла akArrayType: єдиний тип-індекс `array[TEnum] of T`.
    Межі виміру беруться з діапазону значень переліку. }
  KISTOCHKA_ARRAY_INDEX_TYPE = 2;
  KISTOCHKA_AST_NO_RESOLVED_SYMBOL = -1;

type
  TAstNodeId = LongInt;

  TAstNodeKind = (
    akProgram,
    akUnit,
    akBlock,
    akConstSection,
    akTypeSection,
    akVarSection,
    akConstDeclaration,
    akTypeDeclaration,
    akVariableDeclaration,
    akRoutineDeclaration,
    akParameter,
    akNamedType,
    akPointerType,
    akProceduralType,
    akArrayType,
    akRecordType,
    akEnumerationType,
    akIdentifier,
    akIntegerLiteral,
    akCharacterLiteral,
    akStringLiteral,
    akBooleanLiteral,
    akNilLiteral,
    akExpression,
    akUnaryExpression,
    akBinaryExpression,
    akCallExpression,
    akFieldExpression,
    akIndexExpression,
    akDereferenceExpression,
    akAssignment,
    akCompoundStatement,
    akIfStatement,
    akWhileStatement,
    akForStatement,
    akRepeatStatement,
    akCaseStatement,
    akCaseArm,
    akEmptyStatement,
    akAssemblerStatement,
    akSetType,
    akSetLiteral,
    { try ... finally ... end: тіло й блок "нарешті" - по два нащадки-блоки. }
    akTryFinallyStatement,
    akBreakStatement,
    akContinueStatement
  );

  TAstError = (
    aeNone,
    aeBadSourceLength,
    aeInvalidSpan,
    aeCapacityExceeded,
    aeInvalidNode,
    aeAlreadyAttached,
    aeCycle,
    aeCorruptTree
  );

  TAstNode = record
    Kind: TAstNodeKind;
    StartOffset: LongInt;
    EndOffset: LongInt;
    Parent: TAstNodeId;
    FirstChild: TAstNodeId;
    LastChild: TAstNodeId;
    NextSibling: TAstNodeId;
    Value: QWord;
    OperatorCode: LongInt;
    { Semantic binding for identifier leaves; -1 = unresolved, -2 = intrinsic. }
    ResolvedSymbolId: LongInt;
  end;

  PAstArena = ^TAstArena;
  TAstArena = record
    Nodes: array[0..KISTOCHKA_AST_MAX_NODES - 1] of TAstNode;
    Count: LongInt;
    SourceLength: LongInt;
    Error: TAstError;
  end;

procedure AstInit(var Arena: TAstArena; SourceLength: LongInt);

function AstNewNode(var Arena: TAstArena; Kind: TAstNodeKind;
  StartOffset, EndOffset: LongInt; Value: QWord;
  OperatorCode: LongInt): TAstNodeId;

function AstAppendChild(var Arena: TAstArena; ParentId,
  ChildId: TAstNodeId): Boolean;

function AstValidate(const Arena: TAstArena): Boolean;

implementation

type
  PAstNode = ^TAstNode;

function IsValidNodeId(const Arena: TAstArena; NodeId: TAstNodeId): Boolean; inline;
begin
  IsValidNodeId := (NodeId >= 0) and (NodeId < Arena.Count);
end;

procedure SetAstError(var Arena: TAstArena; Error: TAstError);
begin
  if Arena.Error = aeNone then
    Arena.Error := Error;
end;

procedure AstInit(var Arena: TAstArena; SourceLength: LongInt);
begin
  { Вузли наперед не обнуляються. AstNewNode записує всі поля вузла до того,
    як зросте Count, а назовні видно лише id менші за Count: це перевіряють
    IsValidNodeId, AstAppendChild і AstValidate. Тому обнулення всіх
    KISTOCHKA_AST_MAX_NODES вузлів було сталою роботою на кожен файл, що не
    залежала від його розміру. Kind тут не обнулявся й раніше, тож
    "порожній вузол" ніколи не був контрактом цього модуля. }
  Arena.Count := 0;
  Arena.SourceLength := SourceLength;
  Arena.Error := aeNone;

  if SourceLength < 0 then
    SetAstError(Arena, aeBadSourceLength);
end;

function AstNewNode(var Arena: TAstArena; Kind: TAstNodeKind;
  StartOffset, EndOffset: LongInt; Value: QWord;
  OperatorCode: LongInt): TAstNodeId;
var
  NodeId: TAstNodeId;
  Node: PAstNode;
begin
  AstNewNode := KISTOCHKA_AST_NO_NODE;
  if Arena.Error <> aeNone then
    Exit;

  if (StartOffset < 0) or (EndOffset < StartOffset) or
     (EndOffset > Arena.SourceLength) then
  begin
    SetAstError(Arena, aeInvalidSpan);
    Exit;
  end;

  if Arena.Count >= KISTOCHKA_AST_MAX_NODES then
  begin
    SetAstError(Arena, aeCapacityExceeded);
    Exit;
  end;

  NodeId := Arena.Count;
  { NodeId < KISTOCHKA_AST_MAX_NODES вже перевірено вище, тож адресу вузла
    беремо один раз, а поля пишемо через нього. }
  Node := @Arena.Nodes[NodeId];
  Node^.Kind := Kind;
  Node^.StartOffset := StartOffset;
  Node^.EndOffset := EndOffset;
  Node^.Parent := KISTOCHKA_AST_NO_NODE;
  Node^.FirstChild := KISTOCHKA_AST_NO_NODE;
  Node^.LastChild := KISTOCHKA_AST_NO_NODE;
  Node^.NextSibling := KISTOCHKA_AST_NO_NODE;
  Node^.Value := Value;
  Node^.OperatorCode := OperatorCode;
  Node^.ResolvedSymbolId := KISTOCHKA_AST_NO_RESOLVED_SYMBOL;

  Arena.Count := Arena.Count + 1;
  AstNewNode := NodeId;
end;

function AstAppendChild(var Arena: TAstArena; ParentId,
  ChildId: TAstNodeId): Boolean;
var
  Ancestor, Steps, LastId: TAstNodeId;
begin
  AstAppendChild := False;
  if Arena.Error <> aeNone then
    Exit;

  if not IsValidNodeId(Arena, ParentId) or
     not IsValidNodeId(Arena, ChildId) then
  begin
    SetAstError(Arena, aeInvalidNode);
    Exit;
  end;

  if ParentId = ChildId then
  begin
    SetAstError(Arena, aeCycle);
    Exit;
  end;

  if (Arena.Nodes[ChildId].Parent <> KISTOCHKA_AST_NO_NODE) or
     (Arena.Nodes[ChildId].NextSibling <> KISTOCHKA_AST_NO_NODE) then
  begin
    SetAstError(Arena, aeAlreadyAttached);
    Exit;
  end;

  { A child cannot be one of its parent's ancestors. }
  { п·п╠я┘я√пЄ п╩п╟пҐя├я▌пІп╨п╟ п╠п╟я┌я▄п╨я√п╡ п©п╬я┌я─я√п╠п╣пҐ п╩п╦я┬п╣ я┌п╬пЄя√, п╨п╬п╩п╦ п╡ пЄп╦я┌п╦пҐп╦ п╡пІп╣ я■ пЄя√я┌п╦.
    п÷я─п╣пЄп╨п╬п╪ п╪п╬пІпҐп╟ я│я┌п╟я┌п╦ я┌я√п╩я▄п╨п╦ я┤п╣я─п╣пЇ AstAppendChild, п╟ п╡я√пҐ пІп╣ п╧ п╡п╦я│я┌п╟п╡п╩я▐я■
    FirstChild, я┌п╬пІ п╡я┐пЇп╬п╩ п╠п╣пЇ пЄя√я┌п╣п╧ п©я─п╣пЄп╨п╬п╪ п╠я┐я┌п╦ пҐп╣ п╪п╬пІп╣, я√ пЄп╩я▐ пЄп╣я─п╣п╡п╟,
    пЇп╠я┐пЄп╬п╡п╟пҐп╬пЁп╬ я┤п╣я─п╣пЇ я├п╣п╧ я│п╟п╪п╦п╧ API, я─п╣пЇя┐п╩я▄я┌п╟я┌ п╬п╠я┘п╬пЄя┐ пЇп╟п╡пІпЄп╦ б╚пҐп╣ п©я─п╣пЄп╬п╨б╩.
    п²п╟ я─п╬пЇп╠п╬я─я√ п╨п╬я─п©я┐я│я┐ ChildId пЇп╟п╡пІпЄп╦ я│п╡я√пІп╦п╧ (AstNewNode), я┌п╬п╪я┐ п╬п╠я┘я√пЄ
    п©я─п╬п©я┐я│п╨п╟я■я┌я▄я│я▐ я├я√п╩п╨п╬п╪: я─п╟пҐя√я┬п╣ пҐп╟ п╨п╬пІп╣пҐ п╡я┐пЇп╬п╩ я┤п╦я┌п╟п╩п╟я│я▐ п╟я─п╣пҐп╟ 3 п°п▒
    пҐп╟п╡п╪п╟пҐпҐя▐ п╡пЁп╬я─я┐ п╩п╟пҐя├я▌пІп╨п╬п╪, я√ я├п╣ п╨п╬я┬я┌я┐п╡п╟п╩п╬ п╠п╩п╦пЇя▄п╨п╬ 0,2 п╪я│ пҐп╟ п╨п╬я─п©я┐я│я√. }
  if Arena.Nodes[ChildId].FirstChild <> KISTOCHKA_AST_NO_NODE then
  begin
    Ancestor := ParentId;
    Steps := 0;
    while Ancestor <> KISTOCHKA_AST_NO_NODE do
    begin
      if not IsValidNodeId(Arena, Ancestor) or (Steps >= Arena.Count) then
      begin
        SetAstError(Arena, aeCorruptTree);
        Exit;
      end;
      if Ancestor = ChildId then
      begin
        SetAstError(Arena, aeCycle);
        Exit;
      end;
      Ancestor := Arena.Nodes[Ancestor].Parent;
      Steps := Steps + 1;
    end;
  end;

  if Arena.Nodes[ParentId].FirstChild = KISTOCHKA_AST_NO_NODE then
  begin
    if Arena.Nodes[ParentId].LastChild <> KISTOCHKA_AST_NO_NODE then
    begin
      SetAstError(Arena, aeCorruptTree);
      Exit;
    end;
    Arena.Nodes[ParentId].FirstChild := ChildId;
  end
  else
  begin
    LastId := Arena.Nodes[ParentId].LastChild;
    if not IsValidNodeId(Arena, LastId) or
       (Arena.Nodes[LastId].Parent <> ParentId) or
       (Arena.Nodes[LastId].NextSibling <> KISTOCHKA_AST_NO_NODE) then
    begin
      SetAstError(Arena, aeCorruptTree);
      Exit;
    end;
    Arena.Nodes[LastId].NextSibling := ChildId;
  end;

  Arena.Nodes[ParentId].LastChild := ChildId;
  Arena.Nodes[ChildId].Parent := ParentId;
  AstAppendChild := True;
end;

function AstValidate(const Arena: TAstArena): Boolean;
var
  ParentId, ChildId, LastSeen, Steps, I, Ancestor: LongInt;
  SeenChildren: array[0..KISTOCHKA_AST_MAX_NODES - 1] of Boolean;
  ParentState: array[0..KISTOCHKA_AST_MAX_NODES - 1] of Byte;
begin
  AstValidate := False;
  if (Arena.Error <> aeNone) or
     (Arena.Count < 0) or
     (Arena.Count > KISTOCHKA_AST_MAX_NODES) or
     (Arena.SourceLength < 0) then
    Exit;

  { Обнуляємо лише живі вузли 0..Count-1. Далі обидва масиви читаються
    тільки для індексів, які пройшли IsValidNodeId (тобто < Count), тож
    хвіст 32768-елементних масивів не потрібен - а коштував він
    65 536 записів на кожен виклик незалежно від розміру дерева. }
  for I := 0 to Arena.Count - 1 do
  begin
    SeenChildren[I] := False;
    ParentState[I] := 0;
  end;

  for I := 0 to Arena.Count - 1 do
  begin
    if (Arena.Nodes[I].StartOffset < 0) or
       (Arena.Nodes[I].EndOffset < Arena.Nodes[I].StartOffset) or
       (Arena.Nodes[I].EndOffset > Arena.SourceLength) then
      Exit;

    if (Arena.Nodes[I].Parent <> KISTOCHKA_AST_NO_NODE) and
       not IsValidNodeId(Arena, Arena.Nodes[I].Parent) then
      Exit;

    if (Arena.Nodes[I].FirstChild = KISTOCHKA_AST_NO_NODE) <>
       (Arena.Nodes[I].LastChild = KISTOCHKA_AST_NO_NODE) then
      Exit;

    ParentId := I;
    ChildId := Arena.Nodes[ParentId].FirstChild;
    LastSeen := KISTOCHKA_AST_NO_NODE;
    Steps := 0;

    while ChildId <> KISTOCHKA_AST_NO_NODE do
    begin
      if not IsValidNodeId(Arena, ChildId) or
         (Arena.Nodes[ChildId].Parent <> ParentId) or
         (Steps >= Arena.Count) or SeenChildren[ChildId] then
        Exit;

      SeenChildren[ChildId] := True;
      LastSeen := ChildId;
      ChildId := Arena.Nodes[ChildId].NextSibling;
      Steps := Steps + 1;
    end;

    if LastSeen <> Arena.Nodes[ParentId].LastChild then
      Exit;
  end;

  { Кожен не-корінь мусить зустрічатися рівно в одному child-chain;
    корінь не може мати Parent або NextSibling. }
  for I := 0 to Arena.Count - 1 do
  begin
    if Arena.Nodes[I].Parent = KISTOCHKA_AST_NO_NODE then
    begin
      if SeenChildren[I] or
         (Arena.Nodes[I].NextSibling <> KISTOCHKA_AST_NO_NODE) then
        Exit;
    end
    else if not SeenChildren[I] then
      Exit;
  end;

  { Parent-chain також мусить бути ациклічним. Стан 1 позначає
    поточний шлях, стан 2 - уже перевірений шлях; без рекурсії. }
  for I := 0 to Arena.Count - 1 do
  begin
    if ParentState[I] = 0 then
    begin
      Ancestor := I;
      while (Ancestor <> KISTOCHKA_AST_NO_NODE) and
            (ParentState[Ancestor] = 0) do
      begin
        ParentState[Ancestor] := 1;
        Ancestor := Arena.Nodes[Ancestor].Parent;
      end;

      if (Ancestor <> KISTOCHKA_AST_NO_NODE) and
         (ParentState[Ancestor] = 1) then
        Exit;

      Ancestor := I;
      while (Ancestor <> KISTOCHKA_AST_NO_NODE) and
            (ParentState[Ancestor] = 1) do
      begin
        ParentState[Ancestor] := 2;
        Ancestor := Arena.Nodes[Ancestor].Parent;
      end;
    end;
  end;

  AstValidate := True;
end;

end.
