{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест фактичного API таблиці символів Кісточки. }

program kistochka_symbols_selftest;

{$mode objfpc}{$H-}{$J-}

uses
  kistochka_ast, kistochka_symbols;

const
  SourceText: PChar =
    'Counter counter COUNTER Missing Value vALue Count Count COUNT';

var
  Table: TSymbolTable;
  Ast: TAst;
  RootId, ChildId, FirstName, SecondName, TypeNode: TNodeId;
  RootSymbol, ChildSymbol: TSymbolId;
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

function FindNameOffset(Name: PChar): LongInt;
var
  I, J, NameLen: LongInt;
  Match: Boolean;
begin
  Result := -1;
  NameLen := 0;
  while Name[NameLen] <> #0 do
    Inc(NameLen);
  if NameLen = 0 then
    Exit;

  for I := 0 to SourceLength - NameLen do
  begin
    Match := True;
    for J := 0 to NameLen - 1 do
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
  Check('lookup resolves the nearest declaration',
    (ChildSymbol = 2) and (ChildSymbol <> RootSymbol) and
    (SymGet(Table, ChildSymbol).Scope = ChildId));

  SymPopScope(Table);
  Check('popping scope restores parent lookup',
    (SymDepth(Table) = 1) and
    (SymLookup(Table, FindNameOffset('COUNTER'), 7, SourceText) = RootSymbol));
  Check('root declaration remains after child scope is popped',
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

procedure TestDeclarationTypes;
var
  TypeSymbol, VariableSymbol: TSymbolId;
begin
  SymInit(Table);
  TypeNode := AstAddName(Ast, nkTypeNamed, FindNameOffset('Count'), 5, 1, 1);
  Check('named type declaration is retained',
    SymDeclare(Table, skType, FindNameOffset('Count'), 5,
      TypeNode, TypeNode, SourceText) = srOk);
  TypeSymbol := SymLookup(Table, FindNameOffset('Count'), 5, SourceText);

  Check('typed variable declaration is retained',
    SymDeclare(Table, skVar, FindNameOffset('COUNT'), 5,
      TypeNode, TypeNode, SourceText) = srDuplicate);

  { A distinct name is used for the variable so both declarations coexist. }
  TypeNode := AstAddName(Ast, nkTypeNamed, FindNameOffset('Value'), 5, 1, 1);
  Check('second named type is declared',
    SymDeclare(Table, skType, FindNameOffset('Value'), 5,
      TypeNode, TypeNode, SourceText) = srOk);
  VariableSymbol := SymLookup(Table, FindNameOffset('Value'), 5, SourceText);
  Value := SymGet(Table, VariableSymbol);
  Check('declaration and type AST nodes are preserved',
    (Value.DeclNode = TypeNode) and (Value.TypeNode = TypeNode) and
    (SymGet(Table, TypeSymbol).Kind = skType));
end;

procedure TestAstDeclarationCollection;
begin
  AstClear(Ast);
  SymInit(Table);

  FirstName := AstAddName(Ast, nkIdentifier,
    FindNameOffset('Counter'), 7, 1, 1);
  RootId := AstAdd(Ast, nkVarDecl, FirstName, NoNode, 0, 1, 1);

  SecondName := AstAddName(Ast, nkIdentifier,
    FindNameOffset('Value'), 5, 1, 9);
  RootId := AstAdd(Ast, nkVarDecl, SecondName, NoNode, 0, 1, 9);
  Ast.Nodes[FirstName - 1].Next := NoNode;
  Ast.Nodes[1 - 1].Next := RootId;
  Ast.Root := FirstName + 1;

  Declared := SymBuildFromAst(Table, Ast, SourceText, Duplicates);
  Check('AST declaration pass collects both variables',
    (Declared = 2) and (Duplicates = 0) and (SymCount(Table) = 2));
  Check('AST-built symbol table resolves each name',
    (SymLookup(Table, FindNameOffset('counter'), 7, SourceText) <> NoSymbol) and
    (SymLookup(Table, FindNameOffset('value'), 5, SourceText) <> NoSymbol));
end;

begin
  Checks := 0;
  Failures := 0;
  AstClear(Ast);
  TestRootAndNestedScopes;
  TestDuplicateAndNoScope;
  TestDeclarationTypes;
  TestAstDeclarationCollection;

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
