{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест ф╕ксовано╖ AST-арени К╕сточки. }

program kistochka_ast_selftest;

{$mode objfpc}{$H-}{$J-}{$asmmode intel}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

{ SysUtils тут не потр╕бен: ╓дине, що з нього брали - GetTickCount64.
  Зам╕сть нього - молодш╕ 32 б╕ти TSC через rdtsc. Р╕зниця за модулем
  2^32 точна, поки вим╕р коротший за секунду, тож переповнення л╕чильника
  не шкодить. Так самотест лиша╓ться в п╕дмножин╕ К╕сточки. }
uses
  kistochka_ast;

{ Л╕чильник такт╕в: rdtsc кладе молодш╕ 32 б╕ти в eax, а старш╕ - в edx.
  Результат LongWord обидва комп╕лятори беруть з eax, тож старш╕ б╕ти не
  потр╕бн╕: тривал╕сть м╕ря╓мо як р╕зницю LongWord. }
function Ticks: LongWord; assembler; nostackframe;
asm
  rdtsc
  ret
end;

var
  Arena: TAstArena;
  RootId, ParentA, ParentB, BinaryId, LeftId, RightId: TAstNodeId;
  MiddleId, LeafId, NodeId: TAstNodeId;
  I: LongInt;
  Checks: LongInt = 0;
  Failures: LongInt = 0;

procedure Check(const Name: PChar; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('PASS: ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL: ', Name);
  end;
end;


function BenchmarkArena: LongInt;
const
  ArenaNodes = 4096;
  InitIterations = 5000;
  ValidateIterations = 1000;
var
  Started, InitElapsed, ValidateElapsed: LongWord;
  I: LongInt;
begin
  Result := 1;
  Started := Ticks;
  for I := 1 to InitIterations do
    AstInit(Arena, 0);
  InitElapsed := Ticks - Started;

  AstInit(Arena, 0);
  for I := 1 to ArenaNodes do
  begin
    RootId := AstNewNode(Arena, akProgram, 0, 0, 0, 0);
    if RootId <> I - 1 then
      Exit;
  end;
  Started := Ticks;
  for I := 1 to ValidateIterations do
    if not AstValidate(Arena) then
      Exit;
  ValidateElapsed := Ticks - Started;

  WriteLn('AST_ARENA_BENCH init_iterations=', InitIterations,
    ' init_total_tsc=', InitElapsed,
    ' validate_iterations=', ValidateIterations,
    ' validate_total_tsc=', ValidateElapsed,
    ' nodes=', Arena.Count,
    ' timer=rdtsc');
  Result := 0;
end;

procedure TestTreeAndSpans;
begin
  AstInit(Arena, 20);
  RootId := AstNewNode(Arena, akProgram, 0, 20, 0, 0);
  BinaryId := AstNewNode(Arena, akBinaryExpression, 5, 12, 0, 1);
  LeftId := AstNewNode(Arena, akIntegerLiteral, 5, 6, 17, 0);
  RightId := AstNewNode(Arena, akIntegerLiteral, 11, 12, 25, 0);

  Check('AST root створено', RootId = 0);
  Check('expression створено', BinaryId = 1);
  Check('л╕вий ╕ правий вузли створено', (LeftId = 2) and (RightId = 3));

  Check('root прийма╓ expression як дитину',
    AstAppendChild(Arena, RootId, BinaryId));
  Check('expression прийма╓ л╕вий операнд',
    AstAppendChild(Arena, BinaryId, LeftId));
  Check('expression прийма╓ правий операнд',
    AstAppendChild(Arena, BinaryId, RightId));

  Check('first/last child root збережено',
    (Arena.Nodes[RootId].FirstChild = BinaryId) and
    (Arena.Nodes[RootId].LastChild = BinaryId));
  Check('порядок операнд╕в збережено',
    (Arena.Nodes[BinaryId].FirstChild = LeftId) and
    (Arena.Nodes[LeftId].NextSibling = RightId) and
    (Arena.Nodes[BinaryId].LastChild = RightId));
  Check('parent links збережено',
    (Arena.Nodes[BinaryId].Parent = RootId) and
    (Arena.Nodes[LeftId].Parent = BinaryId) and
    (Arena.Nodes[RightId].Parent = BinaryId));
  Check('source spans нап╕вв╕дкрит╕ й не виходять за меж╕',
    (Arena.Nodes[BinaryId].StartOffset = 5) and
    (Arena.Nodes[BinaryId].EndOffset = 12) and
    (Arena.Nodes[RightId].EndOffset = 12));
  Check('ц╕лочисельне значення збережено',
    (Arena.Nodes[LeftId].Value = 17) and
    (Arena.Nodes[RightId].Value = 25));
  Check('побудоване AST проходить структурну перев╕рку',
    AstValidate(Arena));
end;

procedure TestSingleParent;
begin
  AstInit(Arena, 4);
  ParentA := AstNewNode(Arena, akBlock, 0, 4, 0, 0);
  ParentB := AstNewNode(Arena, akBlock, 0, 4, 0, 0);
  NodeId := AstNewNode(Arena, akIdentifier, 1, 2, 0, 0);

  Check('перше при╓днання дитини усп╕шне',
    AstAppendChild(Arena, ParentA, NodeId));
  Check('вузол не можна при╓днати до другого батька',
    not AstAppendChild(Arena, ParentB, NodeId));
  Check('повторне при╓днання ма╓ точну помилку',
    Arena.Error = aeAlreadyAttached);
end;

procedure TestCycles;
begin
  AstInit(Arena, 6);
  RootId := AstNewNode(Arena, akProgram, 0, 6, 0, 0);
  MiddleId := AstNewNode(Arena, akBlock, 1, 5, 0, 0);
  LeafId := AstNewNode(Arena, akBlock, 2, 4, 0, 0);

  Check('перший р╕вень дерева при╓днано',
    AstAppendChild(Arena, RootId, MiddleId));
  Check('другий р╕вень дерева при╓днано',
    AstAppendChild(Arena, MiddleId, LeafId));
  Check('самопосилання в╕дхиля╓ться',
    not AstAppendChild(Arena, LeafId, LeafId));
  Check('самопосилання ма╓ точну помилку',
    Arena.Error = aeCycle);

  AstInit(Arena, 6);
  RootId := AstNewNode(Arena, akProgram, 0, 6, 0, 0);
  MiddleId := AstNewNode(Arena, akBlock, 1, 5, 0, 0);
  LeafId := AstNewNode(Arena, akBlock, 2, 4, 0, 0);
  AstAppendChild(Arena, RootId, MiddleId);
  AstAppendChild(Arena, MiddleId, LeafId);

  Check('цикл через предка в╕дхиля╓ться',
    not AstAppendChild(Arena, LeafId, RootId));
  Check('цикл через предка ма╓ точну помилку',
    Arena.Error = aeCycle);
end;

procedure TestCorruptTree;
begin
  AstInit(Arena, 4);
  RootId := AstNewNode(Arena, akProgram, 0, 4, 0, 0);
  NodeId := AstNewNode(Arena, akIdentifier, 1, 2, 0, 0);
  Arena.Nodes[NodeId].Parent := RootId;
  Check('parent link without child membership is rejected',
    not AstValidate(Arena));

  AstInit(Arena, 4);
  RootId := AstNewNode(Arena, akProgram, 0, 4, 0, 0);
  NodeId := AstNewNode(Arena, akBlock, 1, 3, 0, 0);
  Arena.Nodes[RootId].NextSibling := NodeId;
  Check('unattached root cannot have a next sibling',
    not AstValidate(Arena));

  AstInit(Arena, 4);
  RootId := AstNewNode(Arena, akProgram, 0, 4, 0, 0);
  NodeId := AstNewNode(Arena, akBlock, 1, 3, 0, 0);
  Arena.Nodes[RootId].Parent := NodeId;
  Arena.Nodes[RootId].FirstChild := NodeId;
  Arena.Nodes[RootId].LastChild := NodeId;
  Arena.Nodes[NodeId].Parent := RootId;
  Arena.Nodes[NodeId].FirstChild := RootId;
  Arena.Nodes[NodeId].LastChild := RootId;
  Check('parent cycle is rejected when child lists agree',
    not AstValidate(Arena));
end;

procedure TestInvalidSpan;
begin
  AstInit(Arena, 10);
  NodeId := AstNewNode(Arena, akIdentifier, 4, 3, 0, 0);
  Check('обернений source span в╕дхиля╓ться',
    NodeId = KISTOCHKA_AST_NO_NODE);
  Check('помилка source span точна',
    Arena.Error = aeInvalidSpan);

  AstInit(Arena, 10);
  NodeId := AstNewNode(Arena, akIdentifier, 0, 11, 0, 0);
  Check('source span поза к╕нцем файла в╕дхиля╓ться',
    NodeId = KISTOCHKA_AST_NO_NODE);
  Check('помилка меж╕ source span точна',
    Arena.Error = aeInvalidSpan);
end;

procedure TestSparseArenaValidation;
var
  OneNode: TAstNodeId;
begin
  AstInit(Arena, 8);
  Check('empty arena validates', AstValidate(Arena));

  OneNode := AstNewNode(Arena, akBlock, 0, 8, 0, 0);
  Check('single node is allocated at zero', OneNode = 0);
  Check('single-node arena validates', AstValidate(Arena));

  { Data beyond Count is deliberately stale and invalid. }
  Arena.Nodes[1].StartOffset := -1;
  Arena.Nodes[1].Parent := KISTOCHKA_AST_MAX_NODES;
  Check('unused node slots are ignored', AstValidate(Arena));

  AstInit(Arena, 8);
  Check('reinitialized empty arena ignores stale nodes', AstValidate(Arena));
end;

procedure TestCapacity;
begin
  AstInit(Arena, 0);
  for I := 0 to KISTOCHKA_AST_MAX_NODES - 1 do
    NodeId := AstNewNode(Arena, akEmptyStatement, 0, 0, 0, 0);
  Check('full-capacity arena validates', AstValidate(Arena));

  Check('арена прийма╓ р╕вно KISTOCHKA_AST_MAX_NODES вузл╕в',
    Arena.Count = KISTOCHKA_AST_MAX_NODES);
  Check('останн╕й допустимий вузол створено',
    NodeId = KISTOCHKA_AST_MAX_NODES - 1);

  NodeId := AstNewNode(Arena, akEmptyStatement, 0, 0, 0, 0);
  Check('переповнення арени в╕дхиля╓ться',
    NodeId = KISTOCHKA_AST_NO_NODE);
  Check('переповнення ма╓ точну помилку',
    Arena.Error = aeCapacityExceeded);
end;

procedure TestBadInitialization;
begin
  AstInit(Arena, -1);
  Check('в╕д''╓мна довжина джерела в╕дхиля╓ться',
    Arena.Error = aeBadSourceLength);
  Check('п╕сля некоректно╖ ╕н╕ц╕ал╕зац╕╖ вузол не створю╓ться',
    AstNewNode(Arena, akProgram, 0, 0, 0, 0) = KISTOCHKA_AST_NO_NODE);
end;

begin
  TestTreeAndSpans;
  TestSingleParent;
  TestCycles;
  TestCorruptTree;
  TestInvalidSpan;
  TestCapacity;
  TestBadInitialization;
  TestSparseArenaValidation;

  if Failures <> 0 then
  begin
    Write('Kistochka AST self-test: ');
    Write(Failures, ' failure(s) of ', Checks);
    WriteLn;
    Halt(1);
  end;

  Write('Kistochka AST self-test: ');
  Write(Checks, ' checks passed');
  WriteLn;

  { Зам╕р ╕де завжди, а не за ключем --bench: ключ вимагав ParamCount ╕
    ParamStr, яких у п╕дмножин╕ нема╓. Ненульовий код - це провал зам╕ру. }
  if BenchmarkArena <> 0 then
    Halt(1);
end.
