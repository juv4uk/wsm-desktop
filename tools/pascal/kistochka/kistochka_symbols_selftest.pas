{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест фактичного API таблиці символів Кісточки. }

program kistochka_symbols_selftest;

{$mode objfpc}{$H-}{$J-}

uses
  kistochka_ast, kistochka_symbols;

const
  SourceText: PChar =
    'Counter counter COUNTER Missing Value vALue value Count COUNT';

var
  Table: TSymbolTable;
  Ast: TAst;
  RootId, ChildId: LongInt;
  FirstName, SecondName, FirstDecl, SecondDecl, TypeNode, VariableNode: TNodeId;
  RootSymbol, ChildSymbol, TypeSymbol, VariableSymbol: TSymbolId;
  Duplicates, Declared: LongInt;
  Value: TSymbol;
  Checks: LongInt;
  Failures: LongInt;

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

function SourceLength: LongInt;
begin
  Result := 0;
  while SourceText[Result] <> #0 do
    Inc(Result);
end;

function NameLength(Name: PChar): LongInt;
begin
  Result := 0;
  while Name[Result] <> #0 do
    Inc(Result);
end;

function FindNameOffset(Name: PChar): LongInt;
var
  I, J, Len: LongInt;
  Match: Boolean;
begin
  Result := -1;
  Len := NameLength(Name);
  if (Len = 0) or (Len > SourceLength) then
    Exit;

  for I := 0 to SourceLength - Len do
  begin
    Match := True;
    for J := 0 to Len - 1 do
      if SourceText[I + J] <> Name[J] then
      begin
        Match := False;
        Break;
      end;
    if Match then
      Exit(I);
  end;
end;

procedure TestRootAndNestedScopes;
begin
  SymInit(Table);
  Check('initialization creates a root scope',
    (SymDepth(Table) = 1) and (SymCurrentScope(Table) = 0) and
    (SymCount(Table) = 0));

  Check('root variable declaration succeeds',
    SymDeclare(Table, skVar, FindNameOffset('Counter'), 7,
      NoNode, NoNode, SourceText) = srOk);
  RootSymbol := SymLookup(Table, FindNameOffset('counter'), 7, SourceText);
  Check('lookup ignores ASCII case in Pascal identifiers',
    (RootSymbol = 1) and
    (SymLookup(Table, FindNameOffset('COUNTER'), 7, SourceText) = RootSymbol));

  Value := SymGet(Table, RootSymbol);
  Check('symbol retains source span and declaration kind',
    (Value.Kind = skVar) and
    (Value.NameOff = FindNameOffset('Counter')) and
    (Value.NameLen = 7) and
    (Value.Scope = 0));

  ChildId := SymPushScope(Table);
  Check('nested scope is pushed',
    (ChildId = 1) and (SymDepth(Table) = 2) and
    (SymCurrentScope(Table) = ChildId));
  Check('child can shadow a parent declaration',
    SymDeclare(Table, skParam, FindNameOffset('COUNTER'), 7,
      NoNode, NoNode, SourceText) = srOk);
  ChildSymbol := SymLookup(Table, FindNameOffset('counter'), 7, SourceText);
  Value := SymGet(Table, ChildSymbol);
  Check('lookup resolves the nearest declaration',
    (ChildSymbol = 2) and (ChildSymbol <> RootSymbol) and
    (Value.Scope = ChildId));

  SymPopScope(Table);
  Check('popping scope restores parent lookup',
    (SymDepth(Table) = 1) and
    (SymLookup(Table, FindNameOffset('COUNTER'), 7, SourceText) = RootSymbol));
  Check('popped symbols do not leak into the parent scope',
    SymCount(Table) = 2);
end;

procedure TestDuplicateAndNoScope;
var
  BeforeCount: LongInt;
begin
  SymInit(Table);
  Check('first same-scope declaration succeeds',
    SymDeclare(Table, skConst, FindNameOffset('Value'), 5,
      NoNode, NoNode, SourceText) = srOk);
  BeforeCount := SymCount(Table);
  Check('same-scope duplicate is rejected case-insensitively',
    SymDeclare(Table, skVar, FindNameOffset('vALue'), 5,
      NoNode, NoNode, SourceText) = srDuplicate);
  Check('rejected duplicate does not mutate the table',
    SymCount(Table) = BeforeCount);

  SetLength(Table.Scopes, 0);
  SetLength(Table.Parents, 0);
  Check('declaration without an active scope is rejected',
    SymDeclare(Table, skVar, FindNameOffset('Count'), 5,
      NoNode, NoNode, SourceText) = srNoScope);
  Check('lookup without a scope is unresolved',
    SymLookup(Table, FindNameOffset('Count'), 5, SourceText) = NoSymbol);
end;

procedure TestDeclarationTypeLinks;
begin
  AstClear(Ast);
  SymInit(Table);

  TypeNode := AstAddName(Ast, nkTypeNamed,
    FindNameOffset('Count'), 5, 1, 1);
  Check('named type declaration succeeds',
    SymDeclare(Table, skType, FindNameOffset('Count'), 5,
      TypeNode, TypeNode, SourceText) = srOk);
  TypeSymbol := SymLookup(Table, FindNameOffset('COUNT'), 5, SourceText);

  VariableNode := AstAddName(Ast, nkIdentifier,
    FindNameOffset('Counter'), 7, 2, 1);
  Check('typed variable declaration succeeds',
    SymDeclare(Table, skVar, FindNameOffset('Counter'), 7,
      VariableNode, TypeNode, SourceText) = srOk);
  VariableSymbol := SymLookup(Table, FindNameOffset('counter'), 7, SourceText);
  Value := SymGet(Table, VariableSymbol);
  Check('symbol preserves declaration and type AST links',
    (Value.DeclNode = VariableNode) and (Value.TypeNode = TypeNode));
  Value := SymGet(Table, TypeSymbol);
  Check('type symbol remains distinguishable from variable',
    Value.Kind = skType);
end;

procedure TestAstDeclarationCollection;
begin
  AstClear(Ast);
  SymInit(Table);

  FirstName := AstAddName(Ast, nkIdentifier,
    FindNameOffset('Counter'), 7, 1, 1);
  FirstDecl := AstAdd(Ast, nkVarDecl, FirstName, NoNode, 0, 1, 1);

  SecondName := AstAddName(Ast, nkIdentifier,
    FindNameOffset('Value'), 5, 1, 9);
  SecondDecl := AstAdd(Ast, nkVarDecl, SecondName, NoNode, 0, 1, 9);

  Ast.Nodes[FirstDecl - 1].Next := SecondDecl;
  Ast.Root := FirstDecl;

  Declared := SymBuildFromAst(Table, Ast, SourceText, Duplicates);
  Check('AST declaration pass collects both variables',
    (Declared = 2) and (Duplicates = 0) and (SymCount(Table) = 2));
  Check('AST-built symbol table resolves both names',
    (SymLookup(Table, FindNameOffset('counter'), 7, SourceText) <> NoSymbol) and
    (SymLookup(Table, FindNameOffset('value'), 5, SourceText) <> NoSymbol));
end;

procedure TestAstDuplicateDetection;
begin
  AstClear(Ast);
  SymInit(Table);

  FirstName := AstAddName(Ast, nkIdentifier,
    FindNameOffset('Counter'), 7, 1, 1);
  FirstDecl := AstAdd(Ast, nkVarDecl, FirstName, NoNode, 0, 1, 1);

  SecondName := AstAddName(Ast, nkIdentifier,
    FindNameOffset('COUNTER'), 7, 2, 1);
  SecondDecl := AstAdd(Ast, nkVarDecl, SecondName, NoNode, 0, 2, 1);

  Ast.Nodes[FirstDecl - 1].Next := SecondDecl;
  Ast.Root := FirstDecl;

  Declared := SymBuildFromAst(Table, Ast, SourceText, Duplicates);
  Check('AST pass reports case-insensitive duplicates',
    (Declared = 1) and (Duplicates = 1) and (SymCount(Table) = 1));
end;

begin
  Checks := 0;
  Failures := 0;
  AstClear(Ast);

  TestRootAndNestedScopes;
  TestDuplicateAndNoScope;
  TestDeclarationTypeLinks;
  TestAstDeclarationCollection;
  TestAstDuplicateDetection;

  if Failures <> 0 then
  begin
    Write('Kistochka symbols self-test: ');
    Write(Failures, ' failure(s) of ', Checks);
    WriteLn;
    Halt(1);
  end;

  Write('Kistochka symbols self-test: ');
  Write(Checks, ' checks passed');
  WriteLn;
end.
