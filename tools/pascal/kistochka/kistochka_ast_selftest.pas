{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест фіксованої AST-арени Кісточки. }

program kistochka_ast_selftest;

{$mode objfpc}{$H-}{$J-}{$asmmode intel}{$CODEPAGE UTF8}

{ SysUtils тут не потрібен: єдине, що з нього брали - GetTickCount64.
  Замість нього - молодші 32 біти TSC через rdtsc. Різниця за модулем
  2^32 точна, поки вимір коротший за секунду, тож переповнення лічильника
  не шкодить. Так самотест лишається в підмножині Кісточки. }
uses
  kistochka_ast;

{ Лічильник тактів: rdtsc кладе молодші 32 біти в eax, а старші - в edx.
  Результат LongWord обидва компілятори беруть з eax, тож старші біти не
  потрібні: тривалість міряємо як різницю LongWord. }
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
  Check('лівий і правий вузли створено', (LeftId = 2) and (RightId = 3));

  Check('root приймає expression як дитину',
    AstAppendChild(Arena, RootId, BinaryId));
  Check('expression приймає лівий операнд',
    AstAppendChild(Arena, BinaryId, LeftId));
  Check('expression приймає правий операнд',
    AstAppendChild(Arena, BinaryId, RightId));

  Check('first/last child root збережено',
    (Arena.Nodes[RootId].FirstChild = BinaryId) and
    (Arena.Nodes[RootId].LastChild = BinaryId));
  Check('порядок операндів збережено',
    (Arena.Nodes[BinaryId].FirstChild = LeftId) and
    (Arena.Nodes[LeftId].NextSibling = RightId) and
    (Arena.Nodes[BinaryId].LastChild = RightId));
  Check('parent links збережено',
    (Arena.Nodes[BinaryId].Parent = RootId) and
    (Arena.Nodes[LeftId].Parent = BinaryId) and
    (Arena.Nodes[RightId].Parent = BinaryId));
  Check('source spans напіввідкриті й не виходять за межі',
    (Arena.Nodes[BinaryId].StartOffset = 5) and
    (Arena.Nodes[BinaryId].EndOffset = 12) and
    (Arena.Nodes[RightId].EndOffset = 12));
  Check('цілочисельне значення збережено',
    (Arena.Nodes[LeftId].Value = 17) and
    (Arena.Nodes[RightId].Value = 25));
  Check('побудоване AST проходить структурну перевірку',
    AstValidate(Arena));
end;

procedure TestSingleParent;
begin
  AstInit(Arena, 4);
  ParentA := AstNewNode(Arena, akBlock, 0, 4, 0, 0);
  ParentB := AstNewNode(Arena, akBlock, 0, 4, 0, 0);
  NodeId := AstNewNode(Arena, akIdentifier, 1, 2, 0, 0);

  Check('перше приєднання дитини успішне',
    AstAppendChild(Arena, ParentA, NodeId));
  Check('вузол не можна приєднати до другого батька',
    not AstAppendChild(Arena, ParentB, NodeId));
  Check('повторне приєднання має точну помилку',
    Arena.Error = aeAlreadyAttached);
end;

procedure TestCycles;
begin
  AstInit(Arena, 6);
  RootId := AstNewNode(Arena, akProgram, 0, 6, 0, 0);
  MiddleId := AstNewNode(Arena, akBlock, 1, 5, 0, 0);
  LeafId := AstNewNode(Arena, akBlock, 2, 4, 0, 0);

  Check('перший рівень дерева приєднано',
    AstAppendChild(Arena, RootId, MiddleId));
  Check('другий рівень дерева приєднано',
    AstAppendChild(Arena, MiddleId, LeafId));
  Check('самопосилання відхиляється',
    not AstAppendChild(Arena, LeafId, LeafId));
  Check('самопосилання має точну помилку',
    Arena.Error = aeCycle);

  AstInit(Arena, 6);
  RootId := AstNewNode(Arena, akProgram, 0, 6, 0, 0);
  MiddleId := AstNewNode(Arena, akBlock, 1, 5, 0, 0);
  LeafId := AstNewNode(Arena, akBlock, 2, 4, 0, 0);
  AstAppendChild(Arena, RootId, MiddleId);
  AstAppendChild(Arena, MiddleId, LeafId);

  Check('цикл через предка відхиляється',
    not AstAppendChild(Arena, LeafId, RootId));
  Check('цикл через предка має точну помилку',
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
  { Предок далі по масиву з Parent поза ареною: обхід мусить відмовити,
    а не читати за межами. }
  Arena.Nodes[RootId].Parent := NodeId;
  Arena.Nodes[NodeId].Parent := KISTOCHKA_AST_MAX_NODES * 1000;
  Check('out-of-range ancestor link is rejected',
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
  Check('обернений source span відхиляється',
    NodeId = KISTOCHKA_AST_NO_NODE);
  Check('помилка source span точна',
    Arena.Error = aeInvalidSpan);

  AstInit(Arena, 10);
  NodeId := AstNewNode(Arena, akIdentifier, 0, 11, 0, 0);
  Check('source span поза кінцем файла відхиляється',
    NodeId = KISTOCHKA_AST_NO_NODE);
  Check('помилка межі source span точна',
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

  Check('арена приймає рівно KISTOCHKA_AST_MAX_NODES вузлів',
    Arena.Count = KISTOCHKA_AST_MAX_NODES);
  Check('останній допустимий вузол створено',
    NodeId = KISTOCHKA_AST_MAX_NODES - 1);

  NodeId := AstNewNode(Arena, akEmptyStatement, 0, 0, 0, 0);
  Check('переповнення арени відхиляється',
    NodeId = KISTOCHKA_AST_NO_NODE);
  Check('переповнення має точну помилку',
    Arena.Error = aeCapacityExceeded);
end;

procedure TestBadInitialization;
begin
  AstInit(Arena, -1);
  Check('від''ємна довжина джерела відхиляється',
    Arena.Error = aeBadSourceLength);
  Check('після некоректної ініціалізації вузол не створюється',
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

  { Замір іде завжди, а не за ключем --bench: ключ вимагав ParamCount і
    ParamStr, яких у підмножині немає. Ненульовий код - це провал заміру. }
  if BenchmarkArena <> 0 then
    Halt(1);
end.
