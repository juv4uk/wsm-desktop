{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  К╕сточка: компактна ф╕ксована арена AST.

  Вузол посила╓ться на вих╕дний текст через нап╕вв╕дкритий span [Start, End).
  Текст не коп╕ю╓ться, рядки й динам╕чна пам'ять не потр╕бн╕.

  Дерево - це first-child / next-sibling. Parent збер╕га╓ться явно,
  щоб перев╕ряти ╓диного власника вузла та в╕дкидати цикли.
}
unit kistochka_ast;

{$mode fpc}{$H-}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

interface

const
  KISTOCHKA_AST_MAX_NODES = 65536;
  KISTOCHKA_AST_NO_NODE = -1;
  { Модиф╕катори п╕дпрограми (б╕ти у Value вузла akRoutineDeclaration). }
  KISTOCHKA_ROUTINE_CDECL = 1;
  KISTOCHKA_ROUTINE_STDCALL = 2;
  KISTOCHKA_ROUTINE_INLINE = 4;
  KISTOCHKA_ROUTINE_FORWARD = 32;     { forward; т╕ло дал╕ в цьому ж модул╕ }
  KISTOCHKA_ROUTINE_EXTERNAL = 16;    { external name '...': т╕ла нема }
  KISTOCHKA_ROUTINE_EXPORT = 8;       { public/export name '...': символ для л╕нкера }
  { Value вузла akParameter: параметр без типу (var X, const X, out X). }
  KISTOCHKA_PARAM_UNTYPED = 1;
  { Value вузла akVariableDeclaration: зм╕нна з export/public name. }
  KISTOCHKA_VAR_EXPORT = 1;
  { Value вузла akArrayType: в╕дкритий масив `array of T`. }
  KISTOCHKA_ARRAY_OPEN = 1;
  { Value вузла akArrayType: ╓диний тип-╕ндекс `array[TEnum] of T`.
    Меж╕ вим╕ру беруться з д╕апазону значень перел╕ку. }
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
    { try ... finally ... end: т╕ло й блок "нарешт╕" - по два нащадки-блоки. }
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
  { Вузли наперед не обнуляються. AstNewNode запису╓ вс╕ поля вузла до того,
    як зросте Count, а назовн╕ видно лише id менш╕ за Count: це перев╕ряють
    IsValidNodeId, AstAppendChild ╕ AstValidate. Тому обнулення вс╕х
    KISTOCHKA_AST_MAX_NODES вузл╕в було сталою роботою на кожен файл, що не
    залежала в╕д його розм╕ру. Kind тут не обнулявся й ран╕ше, тож
    "порожн╕й вузол" н╕коли не був контрактом цього модуля. }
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
  { NodeId < KISTOCHKA_AST_MAX_NODES вже перев╕рено вище, тож адресу вузла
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
  { п·п╠я┘я√п╢ п╩п╟п╫я├я▌п╤п╨п╟ п╠п╟я┌я▄п╨я√п╡ п©п╬я┌я─я√п╠п╣п╫ п╩п╦я┬п╣ я┌п╬п╢я√, п╨п╬п╩п╦ п╡ п╢п╦я┌п╦п╫п╦ п╡п╤п╣ я■ п╢я√я┌п╦.
    п÷я─п╣п╢п╨п╬п╪ п╪п╬п╤п╫п╟ я│я┌п╟я┌п╦ я┌я√п╩я▄п╨п╦ я┤п╣я─п╣п╥ AstAppendChild, п╟ п╡я√п╫ п╤п╣ п╧ п╡п╦я│я┌п╟п╡п╩я▐я■
    FirstChild, я┌п╬п╤ п╡я┐п╥п╬п╩ п╠п╣п╥ п╢я√я┌п╣п╧ п©я─п╣п╢п╨п╬п╪ п╠я┐я┌п╦ п╫п╣ п╪п╬п╤п╣, я√ п╢п╩я▐ п╢п╣я─п╣п╡п╟,
    п╥п╠я┐п╢п╬п╡п╟п╫п╬пЁп╬ я┤п╣я─п╣п╥ я├п╣п╧ я│п╟п╪п╦п╧ API, я─п╣п╥я┐п╩я▄я┌п╟я┌ п╬п╠я┘п╬п╢я┐ п╥п╟п╡п╤п╢п╦ б╚п╫п╣ п©я─п╣п╢п╬п╨б╩.
    п²п╟ я─п╬п╥п╠п╬я─я√ п╨п╬я─п©я┐я│я┐ ChildId п╥п╟п╡п╤п╢п╦ я│п╡я√п╤п╦п╧ (AstNewNode), я┌п╬п╪я┐ п╬п╠я┘я√п╢
    п©я─п╬п©я┐я│п╨п╟я■я┌я▄я│я▐ я├я√п╩п╨п╬п╪: я─п╟п╫я√я┬п╣ п╫п╟ п╨п╬п╤п╣п╫ п╡я┐п╥п╬п╩ я┤п╦я┌п╟п╩п╟я│я▐ п╟я─п╣п╫п╟ 3 п°п▒
    п╫п╟п╡п╪п╟п╫п╫я▐ п╡пЁп╬я─я┐ п╩п╟п╫я├я▌п╤п╨п╬п╪, я√ я├п╣ п╨п╬я┬я┌я┐п╡п╟п╩п╬ п╠п╩п╦п╥я▄п╨п╬ 0,2 п╪я│ п╫п╟ п╨п╬я─п©я┐я│я√. }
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

  { Обнуля╓мо лише жив╕ вузли 0..Count-1. Дал╕ обидва масиви читаються
    т╕льки для ╕ндекс╕в, як╕ пройшли IsValidNodeId (тобто < Count), тож
    хв╕ст 32768-елементних масив╕в не потр╕бен - а коштував в╕н
    65 536 запис╕в на кожен виклик незалежно в╕д розм╕ру дерева. }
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

  { Кожен не-кор╕нь мусить зустр╕чатися р╕вно в одному child-chain;
    кор╕нь не може мати Parent або NextSibling. }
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

  { Parent-chain також мусить бути ацикл╕чним. Стан 1 познача╓
    поточний шлях, стан 2 - уже перев╕рений шлях; без рекурс╕╖. }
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
