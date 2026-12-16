{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест фіксованої AST-арени Кісточки. }

program kistochka_ast_selftest;

{$mode objfpc}{$H-}{$J-}

uses
  kistochka_ast;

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

procedure TestRejectChildOutsideParentSpan;
begin
  AstInit(Arena, 20);
  RootId := AstNewNode(Arena, akProgram, 5, 15, 0, 0);
  LeafId := AstNewNode(Arena, akIdentifier, 1, 4, 0, 0);
  Check('вузли для перевірки зовнішнього span створено',
    (RootId = 0) and (LeafId = 1));
  Check('дитина поза span батька відхиляється',
    not AstAppendChild(Arena, RootId, LeafId));
  Check('AST повідомляє окрему помилку зовнішнього span',
    Arena.Error = aeChildOutsideParentSpan);

  AstInit(Arena, 20);
  RootId := AstNewNode(Arena, akProgram, 5, 15, 0, 0);
  LeafId := AstNewNode(Arena, akIdentifier, 7, 9, 0, 0);
  Check('вкладені span перед перевіркою дерева коректні',
    AstAppendChild(Arena, RootId, LeafId) and AstValidate(Arena));
  Arena.Nodes[LeafId].EndOffset := 18;
  Check('AstValidate ловить пошкоджений span дочірнього вузла',
    not AstValidate(Arena));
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
  { Equal spans keep this fixture valid so it isolates ancestor-cycle refusal. }
  MiddleId := AstNewNode(Arena, akBlock, 0, 6, 0, 0);
  LeafId := AstNewNode(Arena, akBlock, 0, 6, 0, 0);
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

procedure TestCapacity;
begin
  AstInit(Arena, 0);
  for I := 0 to KISTOCHKA_AST_MAX_NODES - 1 do
    NodeId := AstNewNode(Arena, akEmptyStatement, 0, 0, 0, 0);

  Check('арена приймає рівно 4096 вузлів',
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
  Check('від’ємна довжина джерела відхиляється',
    Arena.Error = aeBadSourceLength);
  Check('після некоректної ініціалізації вузол не створюється',
    AstNewNode(Arena, akProgram, 0, 0, 0, 0) = KISTOCHKA_AST_NO_NODE);
end;

begin
  TestTreeAndSpans;
  TestRejectChildOutsideParentSpan;
  TestSingleParent;
  TestCycles;
  TestCorruptTree;
  TestInvalidSpan;
  TestCapacity;
  TestBadInitialization;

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
end.
