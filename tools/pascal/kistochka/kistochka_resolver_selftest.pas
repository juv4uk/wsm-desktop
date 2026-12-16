{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест побудови таблиці символів із AST Кісточки. }

program kistochka_resolver_selftest;

{$mode objfpc}{$H-}{$J-}

uses
  kistochka_ast, kistochka_parser, kistochka_symbols,
  kistochka_resolver;

const
  ProgramSource: PChar =
    'program Demo;' + #10 +
    'const Limit = 10;' + #10 +
    'type TCount = LongInt;' + #10 +
    '     TRange = record First: LongInt; Last: LongInt; end;' + #10 +
    '     TState = (stFree, stUsed);' + #10 +
    'var Counter: TCount;' + #10 +
    'procedure Work(Counter: LongInt);' + #10 +
    'var Local: LongInt;' + #10 +
    'begin Local := Counter; end;' + #10 +
    'function ReadValue: LongInt;' + #10 +
    'begin Result := Counter; end;' + #10 +
    'begin Counter := Limit; end.';

  DuplicateSource: PChar =
    'program Duplicate;' + #10 +
    'var Value: LongInt; value: LongInt;' + #10 +
    'begin end.';

  UnitSource: PChar =
    'unit Sample;' + #10 +
    'interface' + #10 +
    'procedure Ping(Value: LongInt);' + #10 +
    'implementation' + #10 +
    'procedure Ping(Value: LongInt);' + #10 +
    'begin end;' + #10 +
    'end.';

type
  TSourceBuffer = array[0..4095] of Char;

var
  SourceBuffer: TSourceBuffer;
  SourceLength: LongInt;
  Arena: TAstArena;
  RootId: TAstNodeId;
  Table: TSymbolTable;
  RootScope: TSymbolScopeId;
  ParseError: TParseError;
  ResolveError: TResolveError;
  SymbolId: TSymbolId;
  SymbolValue: TSymbol;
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

procedure LoadSource(Text: PChar);
var
  I: LongInt;
begin
  SourceLength := 0;
  while (Text[SourceLength] <> #0) and
    (SourceLength < SizeOf(SourceBuffer)) do
  begin
    SourceBuffer[SourceLength] := Text[SourceLength];
    Inc(SourceLength);
  end;
  for I := SourceLength to SizeOf(SourceBuffer) - 1 do
    SourceBuffer[I] := #0;
end;

procedure AppendText(Text: PChar);
var
  I: LongInt;
begin
  I := 0;
  while Text[I] <> #0 do
  begin
    if SourceLength >= High(SourceBuffer) then
    begin
      Inc(Failures);
      Exit;
    end;
    SourceBuffer[SourceLength] := Text[I];
    Inc(SourceLength);
    Inc(I);
  end;
end;

procedure LoadDeepProgram;
var
  I: LongInt;
begin
  SourceLength := 0;
  AppendText('program DeepBlocks; begin ');
  for I := 1 to 140 do
    AppendText('begin ');
  for I := 1 to 140 do
    AppendText('end; ');
  AppendText('end.');
end;

function ParseCurrentSource: Boolean;
begin
  Result := ParseSourceWithAst(@SourceBuffer[0], SourceLength,
    Arena, RootId, ParseError);
end;

function ResolveCurrentSource: Boolean;
begin
  Result := BuildSymbolTableFromAst(Arena, @SourceBuffer[0],
    SourceLength, Table, RootScope, ResolveError);
end;

procedure TestProgramScopes;
begin
  LoadSource(ProgramSource);
  Check('program source parses into AST', ParseCurrentSource);
  Check('program AST builds a symbol table', ResolveCurrentSource);
  Check('program has one root scope and three nested scopes',
    (RootScope = 0) and (Table.ScopeCount = 4));
  Check('root scope registers a constant',
    SymbolsLookup(Table, RootScope, 'limit', 5) <> KISTOCHKA_NO_SYMBOL);
  Check('root scope registers named types',
    (SymbolsLookup(Table, RootScope, 'TCount', 6) <> KISTOCHKA_NO_SYMBOL) and
    (SymbolsLookup(Table, RootScope, 'TRange', 6) <> KISTOCHKA_NO_SYMBOL));
  Check('enum values enter the enclosing lexical scope',
    (SymbolsLookup(Table, RootScope, 'stFree', 6) <> KISTOCHKA_NO_SYMBOL) and
    (SymbolsLookup(Table, RootScope, 'STUSED', 6) <> KISTOCHKA_NO_SYMBOL));
  Check('global variable is registered',
    SymbolsLookup(Table, RootScope, 'Counter', 7) <> KISTOCHKA_NO_SYMBOL);
  Check('procedure is registered as a defined routine',
    SymbolsGet(Table, SymbolsLookup(Table, RootScope, 'Work', 4),
      SymbolValue) and (SymbolValue.Kind = skProcedure) and
      SymbolValue.HasDefinition);
  Check('function is registered as a defined routine',
    SymbolsGet(Table, SymbolsLookup(Table, RootScope, 'ReadValue', 9),
      SymbolValue) and (SymbolValue.Kind = skFunction) and
      SymbolValue.HasDefinition);
  Check('function has its implicit Result variable',
    SymbolsLookup(Table, 3, 'Result', 6) <> KISTOCHKA_NO_SYMBOL);
  Check('function Result scope can resolve a global variable',
    SymbolsLookup(Table, 3, 'Counter', 7) =
      SymbolsLookup(Table, RootScope, 'Counter', 7));

  Check('record fields live in their own scope',
    (SymbolsLookup(Table, 1, 'First', 5) <> KISTOCHKA_NO_SYMBOL) and
    (SymbolsLookup(Table, 1, 'Last', 4) <> KISTOCHKA_NO_SYMBOL));
  Check('record field names do not leak into the program scope',
    SymbolsLookup(Table, RootScope, 'First', 5) = KISTOCHKA_NO_SYMBOL);
  Check('routine locals and parameters live in its scope',
    (SymbolsLookup(Table, 2, 'Local', 5) <> KISTOCHKA_NO_SYMBOL) and
    (SymbolsLookup(Table, 2, 'Counter', 7) <> KISTOCHKA_NO_SYMBOL));
  Check('routine parameter shadows global variable',
    SymbolsLookup(Table, 2, 'counter', 7) <>
      SymbolsLookup(Table, RootScope, 'Counter', 7));
  Check('routine scope can resolve outer constants',
    SymbolsLookup(Table, 2, 'Limit', 5) =
      SymbolsLookup(Table, RootScope, 'Limit', 5));
  Check('local names do not leak into the parent scope',
    SymbolsLookup(Table, RootScope, 'Local', 5) = KISTOCHKA_NO_SYMBOL);
  Check('resolved symbol table passes invariants',
    SymbolsValidate(Table));
end;

procedure TestDuplicateDeclaration;
begin
  LoadSource(DuplicateSource);
  Check('duplicate-name source is syntactically valid', ParseCurrentSource);
  Check('duplicate declaration is rejected by symbol collection',
    not ResolveCurrentSource);
  Check('duplicate declaration has a precise symbol error',
    (ResolveError.Code = reSymbolFailure) and
    (ResolveError.SymbolError = seDuplicateName) and
    (ResolveError.ExistingSymbolId <> KISTOCHKA_NO_SYMBOL));
end;

procedure TestDeepCompoundBlocks;
begin
  LoadDeepProgram;
  Check('more than 128 nested compound blocks parse',
    ParseCurrentSource);
  Check('deep non-scope blocks resolve without consuming lexical scopes',
    ResolveCurrentSource and (Table.ScopeCount = 1) and
    SymbolsValidate(Table));
end;

procedure TestUnitRoutineCompletion;
begin
  LoadSource(UnitSource);
  Check('unit prototype and implementation parse', ParseCurrentSource);
  Check('unit prototype is completed by its implementation',
    ResolveCurrentSource);
  SymbolId := SymbolsLookup(Table, RootScope, 'ping', 4);
  Check('unit has one routine symbol with a definition',
    SymbolsGet(Table, SymbolId, SymbolValue) and
    (SymbolValue.Kind = skProcedure) and SymbolValue.HasDefinition);
  Check('prototype and implementation parameters use separate scopes',
    (Table.ScopeCount = 3) and
    (SymbolsLookup(Table, 1, 'Value', 5) <> KISTOCHKA_NO_SYMBOL) and
    (SymbolsLookup(Table, 2, 'Value', 5) <> KISTOCHKA_NO_SYMBOL));
  Check('unit symbol table passes invariants', SymbolsValidate(Table));
end;

begin
  TestProgramScopes;
  TestDuplicateDeclaration;
  TestUnitRoutineCompletion;
  TestDeepCompoundBlocks;

  if Failures <> 0 then
  begin
    Write('Kistochka resolver self-test: ');
    Write(Failures, ' failure(s) of ', Checks);
    WriteLn;
    Halt(1);
  end;

  Write('Kistochka resolver self-test: ');
  Write(Checks, ' checks passed');
  WriteLn;
end.
