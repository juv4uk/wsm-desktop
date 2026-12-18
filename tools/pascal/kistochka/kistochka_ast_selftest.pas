{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест ф╕ксовано╖ AST-арени К╕сточки. }

program kistochka_ast_selftest;

{$mode objfpc}{$H-}{$J-}

uses
  SysUtils, kistochka_ast;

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
  Started, InitElapsed, ValidateElapsed: QWord;
  I: LongInt;
begin
  Result := 1;
  Started := GetTickCount64;
  for I := 1 to InitIterations do
    AstInit(Arena, 0);
  InitElapsed := GetTickCount64 - Started;

  AstInit(Arena, 0);
  for I := 1 to ArenaNodes do
  begin
    RootId := AstNewNode(Arena, akProgram, 0, 0, 0, 0);
    if RootId <> I - 1 then
      Exit;
  end;
  Started := GetTickCount64;
  for I := 1 to ValidateIterations do
    if not AstValidate(Arena) then
      Exit;
  ValidateElapsed := GetTickCount64 - Started;

  WriteLn('AST_ARENA_BENCH init_iterations=', InitIterations,
    ' init_total_ms=', InitElapsed,
    ' validate_iterations=', ValidateIterations,
    ' validate_total_ms=', ValidateElapsed,
    ' nodes=', Arena.Count,
    ' timer=GetTickCount64');
  Result := 0;
end;

procedure TestTreeAndSpans;
begin
  AstInit(Arena, 20);
  RootId := AstNewNode(Arena, akProgram, 0, 20, 0, 0);
  BinaryId := AstNewNode(Arena, akBinaryExpression, 5, 12, 0, 1);
  LeftId := AstNewNode(Arena, akIntegerLiteral, 5, 6, 17, 0);
  RightId := AstNewNode(Arena, akIntegerLiteral, 11, 12, 25, 0);

  Check('AST root '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF'', RootId = 0);
  Check('expression '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF'', BinaryId = 1);
  Check(#$CC#$A6#$D7#$C9#$CA' '#$A6' '#$D0#$D2#$C1#$D7#$C9#$CA' '#$D7#$D5#$DA#$CC#$C9' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF'', (LeftId = 2) and (RightId = 3));

  Check('root '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' expression '#$D1#$CB' '#$C4#$C9#$D4#$C9#$CE#$D5'',
    AstAppendChild(Arena, RootId, BinaryId));
  Check('expression '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' '#$CC#$A6#$D7#$C9#$CA' '#$CF#$D0#$C5#$D2#$C1#$CE#$C4'',
    AstAppendChild(Arena, BinaryId, LeftId));
  Check('expression '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' '#$D0#$D2#$C1#$D7#$C9#$CA' '#$CF#$D0#$C5#$D2#$C1#$CE#$C4'',
    AstAppendChild(Arena, BinaryId, RightId));

  Check('first/last child root '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF'',
    (Arena.Nodes[RootId].FirstChild = BinaryId) and
    (Arena.Nodes[RootId].LastChild = BinaryId));
  Check(#$D0#$CF#$D2#$D1#$C4#$CF#$CB' '#$CF#$D0#$C5#$D2#$C1#$CE#$C4#$A6#$D7' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF'',
    (Arena.Nodes[BinaryId].FirstChild = LeftId) and
    (Arena.Nodes[LeftId].NextSibling = RightId) and
    (Arena.Nodes[BinaryId].LastChild = RightId));
  Check('parent links '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF'',
    (Arena.Nodes[BinaryId].Parent = RootId) and
    (Arena.Nodes[LeftId].Parent = BinaryId) and
    (Arena.Nodes[RightId].Parent = BinaryId));
  Check('source spans '#$CE#$C1#$D0#$A6#$D7#$D7#$A6#$C4#$CB#$D2#$C9#$D4#$A6' '#$CA' '#$CE#$C5' '#$D7#$C9#$C8#$CF#$C4#$D1#$D4#$D8' '#$DA#$C1' '#$CD#$C5#$D6#$A6'',
    (Arena.Nodes[BinaryId].StartOffset = 5) and
    (Arena.Nodes[BinaryId].EndOffset = 12) and
    (Arena.Nodes[RightId].EndOffset = 12));
  Check(#$C3#$A6#$CC#$CF#$DE#$C9#$D3#$C5#$CC#$D8#$CE#$C5' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$DA#$C2#$C5#$D2#$C5#$D6#$C5#$CE#$CF'',
    (Arena.Nodes[LeftId].Value = 17) and
    (Arena.Nodes[RightId].Value = 25));
  Check(#$D0#$CF#$C2#$D5#$C4#$CF#$D7#$C1#$CE#$C5' AST '#$D0#$D2#$CF#$C8#$CF#$C4#$C9#$D4#$D8' '#$D3#$D4#$D2#$D5#$CB#$D4#$D5#$D2#$CE#$D5' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$D5'',
    AstValidate(Arena));
end;

procedure TestSingleParent;
begin
  AstInit(Arena, 4);
  ParentA := AstNewNode(Arena, akBlock, 0, 4, 0, 0);
  ParentB := AstNewNode(Arena, akBlock, 0, 4, 0, 0);
  NodeId := AstNewNode(Arena, akIdentifier, 1, 2, 0, 0);

  Check(#$D0#$C5#$D2#$DB#$C5' '#$D0#$D2#$C9#$A4#$C4#$CE#$C1#$CE#$CE#$D1' '#$C4#$C9#$D4#$C9#$CE#$C9' '#$D5#$D3#$D0#$A6#$DB#$CE#$C5'',
    AstAppendChild(Arena, ParentA, NodeId));
  Check(#$D7#$D5#$DA#$CF#$CC' '#$CE#$C5' '#$CD#$CF#$D6#$CE#$C1' '#$D0#$D2#$C9#$A4#$C4#$CE#$C1#$D4#$C9' '#$C4#$CF' '#$C4#$D2#$D5#$C7#$CF#$C7#$CF' '#$C2#$C1#$D4#$D8#$CB#$C1'',
    not AstAppendChild(Arena, ParentB, NodeId));
  Check(#$D0#$CF#$D7#$D4#$CF#$D2#$CE#$C5' '#$D0#$D2#$C9#$A4#$C4#$CE#$C1#$CE#$CE#$D1' '#$CD#$C1#$A4' '#$D4#$CF#$DE#$CE#$D5' '#$D0#$CF#$CD#$C9#$CC#$CB#$D5'',
    Arena.Error = aeAlreadyAttached);
end;

procedure TestCycles;
begin
  AstInit(Arena, 6);
  RootId := AstNewNode(Arena, akProgram, 0, 6, 0, 0);
  MiddleId := AstNewNode(Arena, akBlock, 1, 5, 0, 0);
  LeafId := AstNewNode(Arena, akBlock, 2, 4, 0, 0);

  Check(#$D0#$C5#$D2#$DB#$C9#$CA' '#$D2#$A6#$D7#$C5#$CE#$D8' '#$C4#$C5#$D2#$C5#$D7#$C1' '#$D0#$D2#$C9#$A4#$C4#$CE#$C1#$CE#$CF'',
    AstAppendChild(Arena, RootId, MiddleId));
  Check(#$C4#$D2#$D5#$C7#$C9#$CA' '#$D2#$A6#$D7#$C5#$CE#$D8' '#$C4#$C5#$D2#$C5#$D7#$C1' '#$D0#$D2#$C9#$A4#$C4#$CE#$C1#$CE#$CF'',
    AstAppendChild(Arena, MiddleId, LeafId));
  Check(#$D3#$C1#$CD#$CF#$D0#$CF#$D3#$C9#$CC#$C1#$CE#$CE#$D1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    not AstAppendChild(Arena, LeafId, LeafId));
  Check(#$D3#$C1#$CD#$CF#$D0#$CF#$D3#$C9#$CC#$C1#$CE#$CE#$D1' '#$CD#$C1#$A4' '#$D4#$CF#$DE#$CE#$D5' '#$D0#$CF#$CD#$C9#$CC#$CB#$D5'',
    Arena.Error = aeCycle);

  AstInit(Arena, 6);
  RootId := AstNewNode(Arena, akProgram, 0, 6, 0, 0);
  MiddleId := AstNewNode(Arena, akBlock, 1, 5, 0, 0);
  LeafId := AstNewNode(Arena, akBlock, 2, 4, 0, 0);
  AstAppendChild(Arena, RootId, MiddleId);
  AstAppendChild(Arena, MiddleId, LeafId);

  Check(#$C3#$C9#$CB#$CC' '#$DE#$C5#$D2#$C5#$DA' '#$D0#$D2#$C5#$C4#$CB#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    not AstAppendChild(Arena, LeafId, RootId));
  Check(#$C3#$C9#$CB#$CC' '#$DE#$C5#$D2#$C5#$DA' '#$D0#$D2#$C5#$C4#$CB#$C1' '#$CD#$C1#$A4' '#$D4#$CF#$DE#$CE#$D5' '#$D0#$CF#$CD#$C9#$CC#$CB#$D5'',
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
  Check(#$CF#$C2#$C5#$D2#$CE#$C5#$CE#$C9#$CA' source span '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    NodeId = KISTOCHKA_AST_NO_NODE);
  Check(#$D0#$CF#$CD#$C9#$CC#$CB#$C1' source span '#$D4#$CF#$DE#$CE#$C1'',
    Arena.Error = aeInvalidSpan);

  AstInit(Arena, 10);
  NodeId := AstNewNode(Arena, akIdentifier, 0, 11, 0, 0);
  Check('source span '#$D0#$CF#$DA#$C1' '#$CB#$A6#$CE#$C3#$C5#$CD' '#$C6#$C1#$CA#$CC#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    NodeId = KISTOCHKA_AST_NO_NODE);
  Check(#$D0#$CF#$CD#$C9#$CC#$CB#$C1' '#$CD#$C5#$D6#$A6' source span '#$D4#$CF#$DE#$CE#$C1'',
    Arena.Error = aeInvalidSpan);
end;

procedure TestCapacity;
begin
  AstInit(Arena, 0);
  for I := 0 to KISTOCHKA_AST_MAX_NODES - 1 do
    NodeId := AstNewNode(Arena, akEmptyStatement, 0, 0, 0, 0);

  Check(#$C1#$D2#$C5#$CE#$C1' '#$D0#$D2#$C9#$CA#$CD#$C1#$A4' '#$D2#$A6#$D7#$CE#$CF' KISTOCHKA_AST_MAX_NODES '#$D7#$D5#$DA#$CC#$A6#$D7'',
    Arena.Count = KISTOCHKA_AST_MAX_NODES);
  Check(#$CF#$D3#$D4#$C1#$CE#$CE#$A6#$CA' '#$C4#$CF#$D0#$D5#$D3#$D4#$C9#$CD#$C9#$CA' '#$D7#$D5#$DA#$CF#$CC' '#$D3#$D4#$D7#$CF#$D2#$C5#$CE#$CF'',
    NodeId = KISTOCHKA_AST_MAX_NODES - 1);

  NodeId := AstNewNode(Arena, akEmptyStatement, 0, 0, 0, 0);
  Check(#$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C5#$CE#$CE#$D1' '#$C1#$D2#$C5#$CE#$C9' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    NodeId = KISTOCHKA_AST_NO_NODE);
  Check(#$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C5#$CE#$CE#$D1' '#$CD#$C1#$A4' '#$D4#$CF#$DE#$CE#$D5' '#$D0#$CF#$CD#$C9#$CC#$CB#$D5'',
    Arena.Error = aeCapacityExceeded);
end;

procedure TestBadInitialization;
begin
  AstInit(Arena, -1);
  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C1' '#$C4#$CF#$D7#$D6#$C9#$CE#$C1' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    Arena.Error = aeBadSourceLength);
  Check(#$D0#$A6#$D3#$CC#$D1' '#$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$CF#$A7' '#$A6#$CE#$A6#$C3#$A6#$C1#$CC#$A6#$DA#$C1#$C3#$A6#$A7' '#$D7#$D5#$DA#$CF#$CC' '#$CE#$C5' '#$D3#$D4#$D7#$CF#$D2#$C0#$A4#$D4#$D8#$D3#$D1'',
    AstNewNode(Arena, akProgram, 0, 0, 0, 0) = KISTOCHKA_AST_NO_NODE);
end;

begin
  if (ParamCount = 1) and (ParamStr(1) = '--bench') then
    Halt(BenchmarkArena);

  TestTreeAndSpans;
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
