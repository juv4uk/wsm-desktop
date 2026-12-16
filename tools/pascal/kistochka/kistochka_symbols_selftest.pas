{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест чинного API таблиці символів Кісточки. }

program kistochka_symbols_selftest;

{$mode objfpc}{$H-}{$J-}

uses
  kistochka_ast, kistochka_symbols;

const
  SourceText: PChar =
    'Counter counter COUNTER Missing Value Duplicate duplicate Run run';

var
  Table: TSymbolTable;
  Ast: TAst;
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

function TextLength(Text: PChar): LongInt;
begin
  Result := 0;
  while Text[Result] <> #0 do
    Inc(Result);
end;

function FoldAscii(C: Char): Char;
begin
  if (C >= 'A') and (C <= 'Z') then
    Result := Chr(Ord(C) + Ord('a') - Ord('A'))
  else
    Result := C;
end;

{ Зсув n-го входження імені; порівняння ASCII без залежності від локалі. }
function FindNameOffset(Name: PChar; Occurrence: LongInt): LongInt;
var
  I, J, Len, Found: LongInt;
  Match: Boolean;
begin
  Result := -1;
  Len := TextLength(Name);
  Found := 0;
  if (Len <= 0) or (Occurrence <= 0) or (Len > TextLength(SourceText)) then
    Exit;

  for I := 0 to TextLength(SourceText) - Len do
  begin
    Match := True;
    for J := 0 to Len - 1 do
      if FoldAscii(SourceText[I + J]) <> FoldAscii(Name[J]) then
      begin
        Match := False;
        Break;
      end;
    if Match then
    begin
      Inc(Found);
      if Found = Occurrence then
        Exit(I);
    end;
  end;
end;

procedure TestScopesAndLookup;
var
  RootId, ChildId, FoundId: TSymbolId;
  RootScope, ChildScope: LongInt;
  Value: TSymbol;
  RootOffset, ChildOffset, ThirdOffset: LongInt;
begin
  SymInit(Table);
  Check('init creates one root scope',
    (SymDepth(Table) = 1) and (SymCurrentScope(Table) = 0));
  Check('new table has no symbols', SymCount(Table) = 0);

  RootOffset := FindNameOffset('Counter', 1);
  ChildOffset := FindNameOffset('COUNTER', 2);
  ThirdOffset := FindNameOffset('counter', 3);
  Check('fixture contains all three case variants',
    (RootOffset >= 0) and (ChildOffset >= 0) and (ThirdOffset >= 0));

  RootScope := SymCurrentScope(Table);
  Check('root variable is declared',
    SymDeclare(Table, skVar, RootOffset, 7, 1, NoNode, SourceText) = srOk);
  RootId := SymLookup(Table, RootOffset, 7, SourceText);
  Check('root lookup returns its symbol', (RootId <> NoSymbol));
  Check('symbol keeps declaration metadata',
    (SymGet(Table, RootId).Kind = skVar) and
    (SymGet(Table, RootId).NameOff = RootOffset) and
    (SymGet(Table, RootId).NameLen = 7) and
    (SymGet(Table, RootId).DeclNode = 1));

  Check('ASCII case-insensitive lookup follows Pascal identifiers',
    SymLookup(Table, ChildOffset, 7, SourceText) = RootId);

  ChildScope := SymPushScope(Table);
  Check('nested scope is pushed', (ChildScope = 1) and (SymDepth(Table) = 2));
  Check('child parameter shadows an outer declaration',
    SymDeclare(Table, skParam, ChildOffset, 7, 2, NoNode, SourceText) = srOk);
  ChildId := SymLookup(Table, ThirdOffset, 7, SourceText);
  Check('lookup resolves the nearest declaration',
    (ChildId <> NoSymbol) and (ChildId <> RootId));
  Check('child declaration records its own scope',
    SymGet(Table, ChildId).Scope = ChildScope);

  Check('same-scope duplicate is rejected',
    SymDeclare(Table, skVar, ThirdOffset, 7, 3, NoNode, SourceText) = srDuplicate);
  Check('duplicate does not append another symbol', SymCount(Table) = 2);

  Check('unknown identifier stays unresolved',
    SymLookup(Table, FindNameOffset('Missing', 1), 7, SourceText) = NoSymbol);
  SymPopScope(Table);
  Check('popping child restores outer lookup',
    (SymDepth(Table) = 1) and
    (SymLookup(Table, ThirdOffset, 7, SourceText) = RootId));
  SymPopScope(Table);
  Check('root scope cannot be popped', SymDepth(Table) = 1);
end;

procedure TestRoutineRedeclaration;
var
  FirstOffset, SecondOffset: LongInt;
  BeforeCount: LongInt;
  ResultCode: TSymResult;
begin
  SymInit(Table);
  FirstOffset := FindNameOffset('Run', 1);
  SecondOffset := FindNameOffset('run', 2);
  Check('routine declaration is accepted',
    SymDeclare(Table, skProcedure, FirstOffset, 3, 10, NoNode, SourceText) = srOk);
  BeforeCount := SymCount(Table);
  ResultCode := SymDeclare(Table, skFunction, SecondOffset, 3, 11, NoNode, SourceText);
  Check('procedure plus implementation declaration is not a duplicate',
    ResultCode = srOk);
  Check('routine pair does not create a second symbol',
    SymCount(Table) = BeforeCount);
end;

procedure TestBuildFromAst;
var
  TypeNode, ValueName, ValueDecl: TNodeId;
  ConstName, ConstDecl, DuplicateName, DuplicateDecl: TNodeId;
  Declared, Duplicates: LongInt;
  ValueId, ConstantId: TSymbolId;
  Value: TSymbol;
begin
  AstClear(Ast);
  TypeNode := AstAddName(Ast, nkTypeNamed,
    FindNameOffset('Value', 1), 5, 1, 1);
  ValueName := AstAddName(Ast, nkIdentifier,
    FindNameOffset('Value', 1), 5, 1, 1);
  ValueDecl := AstAdd(Ast, nkVarDecl, ValueName, TypeNode, 0, 1, 1);

  ConstName := AstAddName(Ast, nkIdentifier,
    FindNameOffset('Duplicate', 1), 9, 2, 1);
  ConstDecl := AstAdd(Ast, nkConstDecl, ConstName, NoNode, 0, 2, 1);

  DuplicateName := AstAddName(Ast, nkIdentifier,
    FindNameOffset('duplicate', 2), 9, 3, 1);
  DuplicateDecl := AstAdd(Ast, nkVarDecl, DuplicateName, NoNode, 0, 3, 1);

  Ast.Nodes[ValueDecl - 1].Next := ConstDecl;
  Ast.Nodes[ConstDecl - 1].Next := DuplicateDecl;
  Ast.Root := ValueDecl;

  SymInit(Table);
  Declared := SymBuildFromAst(Table, Ast, SourceText, Duplicates);
  Check('AST walk declares two unique symbols', Declared = 2);
  Check('AST walk reports the duplicate declaration', Duplicates = 1);
  Check('AST walk leaves only unique symbols in the table', SymCount(Table) = 2);

  ValueId := SymLookup(Table, FindNameOffset('Value', 1), 5, SourceText);
  ConstantId := SymLookup(Table, FindNameOffset('Duplicate', 1), 9, SourceText);
  Check('AST variable is registered as skVar',
    (ValueId <> NoSymbol) and (SymGet(Table, ValueId).Kind = skVar));
  Value := SymGet(Table, ValueId);
  Check('AST variable retains declaration and type nodes',
    (Value.DeclNode = ValueDecl) and (Value.TypeNode = TypeNode));
  Check('AST constant is registered as skConst',
    (ConstantId <> NoSymbol) and (SymGet(Table, ConstantId).Kind = skConst));
end;

procedure TestUninitializedTable;
begin
  Table := Default(TSymbolTable);
  Check('declaration without a scope is rejected',
    SymDeclare(Table, skVar, 0, 1, NoNode, NoNode, SourceText) = srNoScope);
  Check('empty table lookup is unresolved',
    SymLookup(Table, 0, 1, SourceText) = NoSymbol);
end;

begin
  TestScopesAndLookup;
  TestRoutineRedeclaration;
  TestBuildFromAst;
  TestUninitializedTable;

  WriteLn('Checks: ', Checks, ', failures: ', Failures);
  if Failures > 0 then
    Halt(1);
end.
