{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест побудови таблиці символів із AST Кісточки. }

program kistochka_resolver_selftest;

{$mode fpc}{$H-}{$J-}{$CODEPAGE UTF8}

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
  IdentifierNodeId: TAstNodeId;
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
  for I := 1 to 100 do
    AppendText('begin ');
  for I := 1 to 100 do
    AppendText('end; ');
  AppendText('end.');
end;


function FindNameOffset(Name: PChar): LongInt;
var I,J,L:LongInt; C1,C2:Char; Match:Boolean;
begin
  FindNameOffset:=-1;L:=0;
  while Name[L]<>#0 do Inc(L);
  if (L=0) or (L>SourceLength) then Exit;
  for I:=0 to SourceLength-L do begin
    Match:=True;
    for J:=0 to L-1 do begin
      C1:=SourceBuffer[I+J];C2:=Name[J];
      if (C1>='A') and (C1<='Z') then C1:=Chr(Ord(C1)+32);
      if (C2>='A') and (C2<='Z') then C2:=Chr(Ord(C2)+32);
      if C1<>C2 then begin Match:=False;Break end;
    end;
    if Match then begin FindNameOffset := I; Exit; end;
  end;
end;

function LookupName(ScopeId: TSymbolScopeId; Name: PChar): TSymbolId;
var Offset,L:LongInt;
begin
  Offset:=FindNameOffset(Name);L:=0;
  while Name[L]<>#0 do Inc(L);
  if Offset<0 then begin LookupName := KISTOCHKA_NO_SYMBOL; Exit; end;
  LookupName:=SymbolsLookup(Table,ScopeId,Offset,L);
end;


function FindIdentifierNodeAt(Offset: LongInt): TAstNodeId;
var I:LongInt;
begin
  FindIdentifierNodeAt:=KISTOCHKA_AST_NO_NODE;
  for I:=0 to Arena.Count-1 do
    if (Arena.Nodes[I].Kind=akIdentifier) and
       (Arena.Nodes[I].StartOffset=Offset) then
      begin FindIdentifierNodeAt := I; Exit; end;
end;

function ParseCurrentSource: Boolean;
begin
  ParseCurrentSource := ParseSourceWithAst(@SourceBuffer[0], SourceLength,
    Arena, RootId, ParseError);
end;

function AllIdentifierBindingsUnresolved: Boolean;
var I:LongInt;
begin
  AllIdentifierBindingsUnresolved:=True;
  for I:=0 to Arena.Count-1 do
    if (Arena.Nodes[I].Kind=akIdentifier) and
       (Arena.Nodes[I].ResolvedSymbolId<>KISTOCHKA_AST_NO_RESOLVED_SYMBOL) then
      begin AllIdentifierBindingsUnresolved := False; Exit; end;
end;

function ResolveCurrentSource: Boolean;
begin
  ResolveCurrentSource := BuildSymbolTableFromAst(Arena, @SourceBuffer[0],
    SourceLength, Table, RootScope, ResolveError);
end;

procedure TestProgramScopes;
begin
  LoadSource(ProgramSource);
  Check('program source parses into AST', ParseCurrentSource);
  Check('program AST builds a symbol table', ResolveCurrentSource);
  Check('program has one root scope and three nested scopes',
    (RootScope = 0) and (Table.ScopeCount = 4));
  Check('all program declarations are collected', Table.SymbolCount = 13);
  Check('root scope registers a constant',
    LookupName(RootScope, 'limit') <> KISTOCHKA_NO_SYMBOL);
  SymbolId:=LookupName(RootScope,'Limit');
  IdentifierNodeId:=FindIdentifierNodeAt(FindNameOffset('Limit'));
  Check('declaration AST node records its exact symbol ID',
    (IdentifierNodeId<>KISTOCHKA_AST_NO_NODE) and
    (Arena.Nodes[IdentifierNodeId].ResolvedSymbolId=SymbolId));
  Check('root scope registers named types',
    (LookupName(RootScope, 'TCount') <> KISTOCHKA_NO_SYMBOL) and
    (LookupName(RootScope, 'TRange') <> KISTOCHKA_NO_SYMBOL));
  Check('enum values enter the enclosing lexical scope',
    (LookupName(RootScope, 'stFree') <> KISTOCHKA_NO_SYMBOL) and
    (LookupName(RootScope, 'STUSED') <> KISTOCHKA_NO_SYMBOL));
  Check('global variable is registered',
    LookupName(RootScope, 'Counter') <> KISTOCHKA_NO_SYMBOL);
  Check('procedure is registered as a defined routine',
    SymbolsGet(Table, LookupName(RootScope, 'Work'),
      SymbolValue) and (SymbolValue.Kind = skProcedure) and
      SymbolValue.HasDefinition);
  Check('function is registered as a defined routine',
    SymbolsGet(Table, LookupName(RootScope, 'ReadValue'),
      SymbolValue) and (SymbolValue.Kind = skFunction) and
      SymbolValue.HasDefinition);

  Check('record fields live in their own scope',
    (LookupName(1, 'First') <> KISTOCHKA_NO_SYMBOL) and
    (LookupName(1, 'Last') <> KISTOCHKA_NO_SYMBOL));
  Check('record field names do not leak into the program scope',
    LookupName(RootScope, 'First') = KISTOCHKA_NO_SYMBOL);
  Check('routine locals and parameters live in its scope',
    (LookupName(2, 'Local') <> KISTOCHKA_NO_SYMBOL) and
    (LookupName(2, 'Counter') <> KISTOCHKA_NO_SYMBOL));
  Check('routine parameter shadows global variable',
    LookupName(2, 'counter') <>
      LookupName(RootScope, 'Counter'));
  Check('routine scope can resolve outer constants',
    LookupName(2, 'Limit') =
      LookupName(RootScope, 'Limit'));
  Check('local names do not leak into the parent scope',
    LookupName(RootScope, 'Local') = KISTOCHKA_NO_SYMBOL);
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
  Check('failed declaration pass publishes no partial symbols',
    (Table.SymbolCount=0) and (RootScope=KISTOCHKA_NO_SCOPE));
  Check('failed declaration pass clears all partial AST bindings',
    AllIdentifierBindingsUnresolved);
end;

procedure TestDeepCompoundBlocks;
begin
  LoadDeepProgram;
  Check('100 nested compound blocks parse',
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
  SymbolId := LookupName(RootScope, 'ping');
  Check('unit has one routine symbol with a definition',
    SymbolsGet(Table, SymbolId, SymbolValue) and
    (SymbolValue.Kind = skProcedure) and SymbolValue.HasDefinition);
  Check('prototype and implementation parameters use separate scopes',
    (Table.ScopeCount = 3) and
    (LookupName(1, 'Value') <> KISTOCHKA_NO_SYMBOL) and
    (LookupName(2, 'Value') <> KISTOCHKA_NO_SYMBOL));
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
