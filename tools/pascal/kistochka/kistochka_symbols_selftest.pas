{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест таблиц╕ символ╕в, тип╕в ╕ вкладених областей К╕сточки. }

program kistochka_symbols_selftest;

{$mode objfpc}{$H-}{$J-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  kistochka_symbols;

const
  SourceText: PChar =
    'Counter counter COUNTER Missing Value vALue bad-name Run Limit IntegerAlias CountValue CycleA CycleB AddressValue';

var
  Table: TSymbolTable;
  RootScope, ChildScope, OtherRoot: TSymbolScopeId;
  RootSymbol, ChildSymbol, TypeSymbol, ValueSymbol: TSymbolId;
  RoutineSymbol: TSymbolId;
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

function TextLength(Text: PChar): LongInt;
begin
  Result := 0;
  while Text[Result] <> #0 do
    Inc(Result);
end;

function NameLength(Name: PChar): LongInt;
begin
  Result := TextLength(Name);
end;

function FindNameOffset(Name: PChar): LongInt;
var
  I, J, LengthOfName: LongInt;
  Match: Boolean;
begin
  Result := -1;
  LengthOfName := NameLength(Name);
  if (LengthOfName <= 0) or (LengthOfName > TextLength(SourceText)) then
    Exit;

  for I := 0 to TextLength(SourceText) - LengthOfName do
  begin
    Match := True;
    for J := 0 to LengthOfName - 1 do
      if SourceText[I + J] <> Name[J] then
      begin
        Match := False;
        Break;
      end;
    if Match then
    begin
      Result := I;
      Exit;
    end;
  end;
end;

procedure InitTable;
begin
  SymbolsInit(Table, SourceText, TextLength(SourceText));
end;

procedure TestScopesAndLookup;
begin
  InitTable;
  RootScope := SymbolsCreateScope(Table, KISTOCHKA_NO_SCOPE);
  Check('root scope is created', RootScope = 0);

  Check('root variable is declared',
    SymbolsDeclare(Table, RootScope, FindNameOffset('Counter'), 7,
      skVariable, FindNameOffset('Counter'), RootSymbol));
  Check('Pascal name lookup ignores ASCII case',
    SymbolsLookup(Table, RootScope, FindNameOffset('counter'), 7) = RootSymbol);
  Check('declaration offset is retained',
    SymbolsGet(Table, RootSymbol, Value) and
    (Value.Kind = skVariable) and
    (Value.DeclarationOffset = FindNameOffset('Counter')));

  ChildScope := SymbolsCreateScope(Table, RootScope);
  Check('nested scope is created', ChildScope = 1);
  Check('nested scope depth is one',
    Table.Scopes[ChildScope].Depth = 1);
  Check('child can shadow an outer name',
    SymbolsDeclare(Table, ChildScope, FindNameOffset('COUNTER'), 7,
      skParameter, FindNameOffset('COUNTER'), ChildSymbol));

  Check('lookup resolves the nearest declaration',
    SymbolsLookup(Table, ChildScope, FindNameOffset('Counter'), 7) = ChildSymbol);
  Check('local lookup does not return outer declarations',
    SymbolsLookupLocal(Table, ChildScope, FindNameOffset('Counter'), 7) =
      ChildSymbol);
  Check('parent scope keeps its original declaration',
    SymbolsLookupLocal(Table, RootScope, FindNameOffset('Counter'), 7) =
      RootSymbol);
  Check('unknown identifier stays unresolved',
    SymbolsLookup(Table, ChildScope, FindNameOffset('Missing'), 7) =
      KISTOCHKA_NO_SYMBOL);
  Check('table invariants hold', SymbolsValidate(Table));

  OtherRoot := SymbolsCreateScope(Table, KISTOCHKA_NO_SCOPE);
  Check('independent root scope is supported', OtherRoot = 2);
  Check('names do not leak between root scopes',
    SymbolsLookup(Table, OtherRoot, FindNameOffset('Counter'), 7) =
      KISTOCHKA_NO_SYMBOL);
  Check('multiple-root table remains valid', SymbolsValidate(Table));
end;

procedure TestDuplicateAndBadNames;
var
  ScopeId: TSymbolScopeId;
  SymbolId, NewSymbolId: TSymbolId;
begin
  InitTable;
  ScopeId := SymbolsCreateScope(Table, KISTOCHKA_NO_SCOPE);
  Check('first declaration succeeds',
    SymbolsDeclare(Table, ScopeId, FindNameOffset('Value'), 5,
      skConstant, FindNameOffset('Value'), SymbolId));
  Check('same-scope duplicate is rejected',
    not SymbolsDeclare(Table, ScopeId, FindNameOffset('vALue'), 5,
      skVariable, FindNameOffset('vALue'), NewSymbolId));
  Check('duplicate has explicit error', Table.Error = seDuplicateName);
  Check('duplicate leaves symbol count unchanged', Table.SymbolCount = 1);

  InitTable;
  ScopeId := SymbolsCreateScope(Table, KISTOCHKA_NO_SCOPE);
  Check('invalid punctuation in identifier is rejected',
    not SymbolsDeclare(Table, ScopeId, FindNameOffset('bad-name'), 8,
      skVariable, FindNameOffset('bad-name'), SymbolId));
  Check('invalid identifier has explicit error', Table.Error = seBadNameSpan);

  InitTable;
  ScopeId := SymbolsCreateScope(Table, KISTOCHKA_NO_SCOPE);
  Check('negative declaration offset is rejected',
    not SymbolsDeclare(Table, ScopeId, FindNameOffset('Value'), 5,
      skVariable, -1, SymbolId));
  Check('bad source offset has explicit error',
    Table.Error = seBadDeclarationOffset);

  SymbolsInit(Table, nil, 1);
  Check('nil source with positive length is rejected',
    Table.Error = seBadSource);
end;

procedure TestTypesAndConstants;
var
  ScopeId: TSymbolScopeId;
  ConstantSymbol, PtrUIntSymbol: TSymbolId;
begin
  InitTable;
  ScopeId := SymbolsCreateScope(Table, KISTOCHKA_NO_SCOPE);
  Check('named type is declared',
    SymbolsDeclare(Table, ScopeId, FindNameOffset('IntegerAlias'), 12,
      skType, FindNameOffset('IntegerAlias'), TypeSymbol));
  Check('primitive type is attached to named type',
    SymbolsSetType(Table, TypeSymbol, stLongInt, KISTOCHKA_NO_SYMBOL));

  Check('typed variable is declared',
    SymbolsDeclare(Table, ScopeId, FindNameOffset('CountValue'), 10,
      skVariable, FindNameOffset('CountValue'), ValueSymbol));
  Check('variable resolves its named type',
    SymbolsSetType(Table, ValueSymbol, stNamed, TypeSymbol));
  Check('named type relationship is retained',
    SymbolsGet(Table, ValueSymbol, Value) and
    (Value.TypeKind = stNamed) and
    (Value.TypeSymbolId = TypeSymbol));

  Check('constant is declared',
    SymbolsDeclare(Table, ScopeId, FindNameOffset('Limit'), 5,
      skConstant, FindNameOffset('Limit'), ConstantSymbol));
  Check('constant value is stored',
    SymbolsSetConstantValue(Table, ConstantSymbol, 123));
  Check('constant value and type are retained',
    SymbolsGet(Table, ConstantSymbol, Value) and
    Value.HasConstantValue and (Value.ConstantValue = 123));

  Check('PtrUInt variable is declared',
    SymbolsDeclare(Table, ScopeId, FindNameOffset('AddressValue'), 12,
      skVariable, FindNameOffset('AddressValue'), PtrUIntSymbol));
  Check('PtrUInt is a distinct unsigned integer type',
    SymbolsSetType(Table, PtrUIntSymbol, stPtrUInt, KISTOCHKA_NO_SYMBOL));
  Check('PtrUInt metadata is not confused with Pointer',
    SymbolsGet(Table, PtrUIntSymbol, Value) and
    (Value.TypeKind = stPtrUInt) and
    (Value.TypeKind <> stPointer));

  Check('symbol table validates types and constants',
    SymbolsValidate(Table));
end;

procedure TestTypeCycles;
var
  ScopeId: TSymbolScopeId;
  CycleA, CycleB: TSymbolId;
begin
  InitTable;
  ScopeId := SymbolsCreateScope(Table, KISTOCHKA_NO_SCOPE);
  Check('first type alias is declared',
    SymbolsDeclare(Table, ScopeId, FindNameOffset('CycleA'), 6,
      skType, FindNameOffset('CycleA'), CycleA));
  Check('second type alias is declared',
    SymbolsDeclare(Table, ScopeId, FindNameOffset('CycleB'), 6,
      skType, FindNameOffset('CycleB'), CycleB));
  Check('first half of type alias chain is accepted',
    SymbolsSetType(Table, CycleA, stNamed, CycleB));
  Check('second half cannot close a type cycle',
    not SymbolsSetType(Table, CycleB, stNamed, CycleA));
  Check('type cycle has an explicit error',
    Table.Error = seTypeCycle);

  InitTable;
  ScopeId := SymbolsCreateScope(Table, KISTOCHKA_NO_SCOPE);
  Check('self-referential type is declared',
    SymbolsDeclare(Table, ScopeId, FindNameOffset('CycleA'), 6,
      skType, FindNameOffset('CycleA'), CycleA));
  Check('self-referential type is rejected',
    not SymbolsSetType(Table, CycleA, stNamed, CycleA));
  Check('self-reference reports type cycle',
    Table.Error = seTypeCycle);
end;

procedure TestRoutineDefinitions;
var
  ScopeId: TSymbolScopeId;
begin
  InitTable;
  ScopeId := SymbolsCreateScope(Table, KISTOCHKA_NO_SCOPE);
  Check('procedure declaration is accepted',
    SymbolsDeclare(Table, ScopeId, FindNameOffset('Run'), 3,
      skProcedure, FindNameOffset('Run'), RoutineSymbol));
  Check('procedure starts without a definition',
    SymbolsGet(Table, RoutineSymbol, Value) and not Value.HasDefinition);
  Check('procedure definition is recorded',
    SymbolsMarkDefined(Table, RoutineSymbol));
  Check('procedure definition metadata is set',
    SymbolsGet(Table, RoutineSymbol, Value) and Value.HasDefinition);
  Check('second procedure definition is rejected',
    not SymbolsMarkDefined(Table, RoutineSymbol));
  Check('duplicate definition has explicit error',
    Table.Error = seDuplicateName);

  InitTable;
  ScopeId := SymbolsCreateScope(Table, KISTOCHKA_NO_SCOPE);
  Check('constant declaration is accepted',
    SymbolsDeclare(Table, ScopeId, FindNameOffset('Limit'), 5,
      skConstant, FindNameOffset('Limit'), RoutineSymbol));
  Check('non-routine cannot be marked as defined',
    not SymbolsMarkDefined(Table, RoutineSymbol));
  Check('non-routine definition has explicit error',
    Table.Error = seNotRoutine);

  InitTable;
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
  InitTable;
  Check('invalid parent scope is rejected',
    SymbolsCreateScope(Table, 99) = KISTOCHKA_NO_SCOPE);
  Check('invalid parent has explicit error', Table.Error = seBadScope);

  InitTable;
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
  TestTypesAndConstants;
  TestTypeCycles;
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
