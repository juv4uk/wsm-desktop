{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест таблиці символів і вкладених областей Кісточки. }

program kistochka_symbols_selftest;

{$mode objfpc}{$H-}{$J-}

uses
  kistochka_symbols;

var
  Table: TSymbolTable;
  RootScope, ChildScope, OtherRoot: TSymbolScopeId;
  RootSymbol, ChildSymbol, FoundSymbol: TSymbolId;
  Value: TSymbol;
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

procedure TestScopesAndLookup;
begin
  SymbolsInit(Table);
  RootScope := SymbolsCreateScope(Table, KISTOCHKA_NO_SCOPE);
  Check('root scope is created', RootScope = 0);

  Check('root variable is declared',
    SymbolsDeclare(Table, RootScope, 'Counter', 7,
      skVariable, 10, RootSymbol));
  Check('Pascal name lookup ignores ASCII case',
    SymbolsLookup(Table, RootScope, 'counter', 7) = RootSymbol);
  Check('declaration metadata is preserved',
    SymbolsGet(Table, RootSymbol, Value) and
    (Value.Kind = skVariable) and (Value.DeclarationOffset = 10) and
    (Value.NameLength = 7));

  ChildScope := SymbolsCreateScope(Table, RootScope);
  Check('nested scope is created', ChildScope = 1);
  Check('nested scope depth is one',
    Table.Scopes[ChildScope].Depth = 1);
  Check('child can shadow an outer name',
    SymbolsDeclare(Table, ChildScope, 'COUNTER', 7,
      skParameter, 42, ChildSymbol));

  Check('lookup resolves the nearest declaration',
    SymbolsLookup(Table, ChildScope, 'Counter', 7) = ChildSymbol);
  Check('local lookup does not return outer declarations',
    SymbolsLookupLocal(Table, ChildScope, 'Counter', 7) =
      ChildSymbol);
  Check('parent scope keeps its original declaration',
    SymbolsLookupLocal(Table, RootScope, 'Counter', 7) =
      RootSymbol);

  Check('unknown identifier stays unresolved',
    SymbolsLookup(Table, ChildScope, 'Missing', 7) =
      KISTOCHKA_NO_SYMBOL);
  Check('table invariants hold', SymbolsValidate(Table));

  OtherRoot := SymbolsCreateScope(Table, KISTOCHKA_NO_SCOPE);
  Check('independent root scope is supported', OtherRoot = 2);
  Check('names do not leak between root scopes',
    SymbolsLookup(Table, OtherRoot, 'Counter', 7) =
      KISTOCHKA_NO_SYMBOL);
  Check('multiple-root table remains valid', SymbolsValidate(Table));
end;

procedure TestDuplicateAndBadNames;
var
  ScopeId, SymbolId: TSymbolScopeId;
  NewSymbolId: TSymbolId;
begin
  SymbolsInit(Table);
  ScopeId := SymbolsCreateScope(Table, KISTOCHKA_NO_SCOPE);
  Check('first declaration succeeds',
    SymbolsDeclare(Table, ScopeId, 'Value', 5,
      skConstant, 0, SymbolId));
  Check('same-scope duplicate is rejected',
    not SymbolsDeclare(Table, ScopeId, 'vALue', 5,
      skVariable, 10, NewSymbolId));
  Check('duplicate has explicit error',
    Table.Error = seDuplicateName);
  Check('duplicate leaves symbol count unchanged',
    Table.SymbolCount = 1);

  SymbolsInit(Table);
  ScopeId := SymbolsCreateScope(Table, KISTOCHKA_NO_SCOPE);
  Check('invalid punctuation in identifier is rejected',
    not SymbolsDeclare(Table, ScopeId, 'bad-name', 8,
      skVariable, 0, SymbolId));
  Check('invalid identifier has explicit error',
    Table.Error = seBadName);

  SymbolsInit(Table);
  ScopeId := SymbolsCreateScope(Table, KISTOCHKA_NO_SCOPE);
  Check('negative declaration offset is rejected',
    not SymbolsDeclare(Table, ScopeId, 'Value', 5,
      skVariable, -1, SymbolId));
  Check('bad source offset has explicit error',
    Table.Error = seBadDeclarationOffset);
end;

procedure TestRoutineDefinitions;
var
  ScopeId: TSymbolScopeId;
  SymbolId: TSymbolId;
begin
  SymbolsInit(Table);
  ScopeId := SymbolsCreateScope(Table, KISTOCHKA_NO_SCOPE);
  Check('procedure declaration is accepted',
    SymbolsDeclare(Table, ScopeId, 'Run', 3,
      skProcedure, 12, SymbolId));
  Check('procedure starts without a definition',
    SymbolsGet(Table, SymbolId, Value) and not Value.HasDefinition);
  Check('procedure definition is recorded',
    SymbolsMarkDefined(Table, SymbolId));
  Check('procedure definition metadata is set',
    SymbolsGet(Table, SymbolId, Value) and Value.HasDefinition);
  Check('second procedure definition is rejected',
    not SymbolsMarkDefined(Table, SymbolId));
  Check('duplicate definition has explicit error',
    Table.Error = seDuplicateName);

  SymbolsInit(Table);
  ScopeId := SymbolsCreateScope(Table, KISTOCHKA_NO_SCOPE);
  Check('constant declaration is accepted',
    SymbolsDeclare(Table, ScopeId, 'Limit', 5,
      skConstant, 0, SymbolId));
  Check('non-routine cannot be marked as defined',
    not SymbolsMarkDefined(Table, SymbolId));
  Check('non-routine definition has explicit error',
    Table.Error = seNotRoutine);

  SymbolsInit(Table);
  Check('invalid symbol definition is rejected',
    not SymbolsMarkDefined(Table, KISTOCHKA_NO_SYMBOL));
  Check('invalid symbol has explicit error',
    Table.Error = seCorruptTable);
end;

procedure TestCapacityAndScopeErrors;
var
  I: LongInt;
  ScopeId: TSymbolScopeId;
begin
  SymbolsInit(Table);
  Check('invalid parent scope is rejected',
    SymbolsCreateScope(Table, 99) = KISTOCHKA_NO_SCOPE);
  Check('invalid parent has explicit error', Table.Error = seBadScope);

  SymbolsInit(Table);
  ScopeId := SymbolsCreateScope(Table, KISTOCHKA_NO_SCOPE);
  for I := 1 to KISTOCHKA_SYMBOL_MAX_SCOPES - 1 do
    ScopeId := SymbolsCreateScope(Table, KISTOCHKA_NO_SCOPE);
  Check('fixed scope capacity is exact',
    (ScopeId = KISTOCHKA_SYMBOL_MAX_SCOPES - 1) and
    (Table.ScopeCount = KISTOCHKA_SYMBOL_MAX_SCOPES));
  Check('scope capacity overflow is rejected',
    SymbolsCreateScope(Table, KISTOCHKA_NO_SCOPE) = KISTOCHKA_NO_SCOPE);
  Check('scope capacity has explicit error',
    Table.Error = seScopeCapacity);
end;

begin
  TestScopesAndLookup;
  TestDuplicateAndBadNames;
  TestRoutineDefinitions;
  TestCapacityAndScopeErrors;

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
