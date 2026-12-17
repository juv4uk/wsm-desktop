{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест чинної динамічної TAst-моделі Кісточки.
  Перевіряє лише гарантований API kistochka_ast, без сторонньої TAstArena. }

program kistochka_ast_selftest;

{$mode objfpc}{$H-}{$J-}

uses
  kistochka_ast;

const
  SourceText: PChar = 'alpha beta';

var
  Ast: TAst;
  RootId, AddId, LeftId, RightId: TNodeId;
  FirstName, SecondName, Head, LiteralId: TNodeId;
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

procedure TestNodesAndOperators;
var
  Root, Addition, Left, Right: TNode;
begin
  AstClear(Ast);
  RootId := AstAdd(Ast, nkCompound, NoNode, NoNode, 0, 1, 1);
  LeftId := AstAdd(Ast, nkInteger, NoNode, NoNode, 17, 1, 1);
  RightId := AstAdd(Ast, nkInteger, NoNode, NoNode, 25, 1, 5);
  AddId := AstAdd(Ast, nkAdd, LeftId, RightId, 0, 1, 1);
  Ast.Nodes[RootId - 1].Left := AddId;

  Root := AstNode(Ast, RootId);
  Addition := AstNode(Ast, AddId);
  Left := AstNode(Ast, LeftId);
  Right := AstNode(Ast, RightId);

  Check('AST IDs are one-based and stable',
    (RootId = 1) and (LeftId = 2) and
    (RightId = 3) and (AddId = 4));
  Check('node count reports every allocated node', AstCount(Ast) = 4);
  Check('root retains its first child', Root.Left = AddId);
  Check('binary operator retains both operands',
    (Addition.Kind = nkAdd) and
    (Addition.Left = LeftId) and (Addition.Right = RightId));
  Check('left integer literal retains its exact value',
    (Left.Kind = nkInteger) and (Left.Value = 17));
  Check('right integer literal retains its exact value',
    (Right.Kind = nkInteger) and (Right.Value = 25));
  Check('kind lookup returns the stored operator',
    AstKind(Ast, AddId) = nkAdd);
end;

procedure TestNamesAndSourceSpans;
var
  First, Second: TNode;
begin
  AstClear(Ast);
  FirstName := AstAddName(Ast, nkIdentifier, 0, 5, 1, 1);
  SecondName := AstAddName(Ast, nkIdentifier, 6, 4, 1, 7);

  First := AstNode(Ast, FirstName);
  Second := AstNode(Ast, SecondName);
  Check('first identifier keeps its source span',
    (First.NameOff = 0) and (First.NameLen = 5));
  Check('second identifier keeps its source span',
    (Second.NameOff = 6) and (Second.NameLen = 4));
  Check('source fixture contains the exact spans',
    (SourceText[First.NameOff] = 'a') and
    (SourceText[Second.NameOff] = 'b'));
  Check('name nodes keep their locations',
    (First.Line = 1) and (First.Column = 1) and
    (Second.Line = 1) and (Second.Column = 7));
end;

procedure TestSiblingChain;
var
  First, Second: TNode;
begin
  AstClear(Ast);
  FirstName := AstAddName(Ast, nkIdentifier, 0, 5, 1, 1);
  SecondName := AstAddName(Ast, nkIdentifier, 6, 4, 1, 7);
  Head := AstAppend(Ast, NoNode, FirstName);
  Head := AstAppend(Ast, Head, SecondName);
  First := AstNode(Ast, Head);
  Second := AstNode(Ast, First.Next);

  Check('append creates a stable chain head', Head = FirstName);
  Check('append links the second sibling', First.Next = SecondName);
  Check('second sibling has no trailing node', Second.Next = NoNode);
  Check('sibling nodes remain distinct', First.Kind = nkIdentifier);
end;

procedure TestLiteralClassificationAndInvalidIds;
begin
  AstClear(Ast);
  LiteralId := AstAdd(Ast, nkInteger, NoNode, NoNode, 99, 1, 1);
  Check('integer is a literal', AstIsLiteral(Ast, LiteralId));
  LiteralId := AstAdd(Ast, nkTrue, NoNode, NoNode, 1, 1, 1);
  Check('boolean is a literal', AstIsLiteral(Ast, LiteralId));
  LiteralId := AstAdd(Ast, nkNil, NoNode, NoNode, 0, 1, 1);
  Check('nil is a literal', AstIsLiteral(Ast, LiteralId));
  LiteralId := AstAdd(Ast, nkIdentifier, NoNode, NoNode, 0, 1, 1);
  Check('identifier is not a literal', not AstIsLiteral(Ast, LiteralId));
  Check('missing node has a neutral kind', AstKind(Ast, NoNode) = nkNone);
  Check('invalid node lookup is safe', AstNode(Ast, 999).Kind = nkNone);
end;

begin
  TestNodesAndOperators;
  TestNamesAndSourceSpans;
  TestSiblingChain;
  TestLiteralClassificationAndInvalidIds;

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
