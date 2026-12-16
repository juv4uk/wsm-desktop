{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест збору оголошень Кісточки з AST у вкладену таблицю символів. }

program kistochka_semantic_selftest;

{$mode objfpc}{$H-}{$J-}

uses
  kistochka_parser, kistochka_ast, kistochka_symbols,
  kistochka_semantic;

const
  ProgramSource: PChar =
    'program Semantic;' + #10 +
    'const Limit = 10;' + #10 +
    'type PInteger = ^LongInt;' + #10 +
    '  TMode = (mFast, mSafe);' + #10 +
    '  TRecord = record CellValue: LongInt; end;' + #10 +
    'var Count: LongInt;' + #10 +
    'procedure Adjust(var Value: LongInt);' + #10 +
    'var Limit: LongInt; Local: Boolean;' + #10 +
    'begin Value := Value + Limit; Local := True; end;' + #10 +
    'function ReadValue: LongInt;' + #10 +
    'begin Result := Count; end;' + #10 +
    'begin Adjust(Count); end.';

  DuplicateSource: PChar =
    'program Duplicate;' + #10 +
    'var Value, value: LongInt;' + #10 +
    'begin end.';

const
  MaxSourceBytes = 4096;

type
  TSourceBuffer = array[0..MaxSourceBytes - 1] of Char;

var
  Source: TSourceBuffer;
  SourceLength: LongInt;
  Arena: TAstArena;
  Table: TSymbolTable;
  ParseError: TParseError;
  SemanticError: TSemanticError;
  RootScope: TSymbolScopeId;
  LimitSymbol, CountSymbol, AdjustSymbol, ReadValueSymbol: TSymbolId;
  AdjustScope, ReadValueScope, RecordScope: TSymbolScopeId;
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

procedure LoadSource(Text: PChar);
begin
  SourceLength := 0;
  while (Text[SourceLength] <> #0) and
    (SourceLength < MaxSourceBytes) do
  begin
    Source[SourceLength] := Text[SourceLength];
    Inc(SourceLength);
  end;
end;

procedure TestCollectedProgram;
var
  FoundValue, FoundLocal, FoundResult, FoundField: Boolean;
begin
  LoadSource(ProgramSource);
  Check('program AST is built',
    ParseSourceWithAst(@Source[0], SourceLength, Arena,
      RootScope, ParseError));

  Check('symbol collector accepts the program AST',
    CollectAstSymbols(@Source[0], SourceLength, Arena, Table,
      RootScope, SemanticError));

  Check('root symbol scope is created',
    RootScope = 0);
  Check('symbol table invariants hold',
    SymbolsValidate(Table));

  LimitSymbol := SymbolsLookupLocal(Table, RootScope, 'Limit', 5);
  CountSymbol := SymbolsLookupLocal(Table, RootScope, 'Count', 5);
  AdjustSymbol := SymbolsLookupLocal(Table, RootScope, 'Adjust', 6);
  ReadValueSymbol := SymbolsLookupLocal(Table, RootScope, 'ReadValue', 9);

  Check('constant declaration enters root scope',
    LimitSymbol <> KISTOCHKA_NO_SYMBOL);
  Check('variable declaration enters root scope',
    CountSymbol <> KISTOCHKA_NO_SYMBOL);
  Check('procedure declaration enters root scope',
    AdjustSymbol <> KISTOCHKA_NO_SYMBOL);
  Check('function declaration enters root scope',
    ReadValueSymbol <> KISTOCHKA_NO_SYMBOL);

  Check('type aliases enter root scope',
    (SymbolsLookupLocal(Table, RootScope, 'PInteger', 8) <>
      KISTOCHKA_NO_SYMBOL) and
    (SymbolsLookupLocal(Table, RootScope, 'TMode', 5) <>
      KISTOCHKA_NO_SYMBOL) and
    (SymbolsLookupLocal(Table, RootScope, 'TRecord', 7) <>
      KISTOCHKA_NO_SYMBOL));

  Check('enumeration values enter the enclosing scope',
    (SymbolsLookupLocal(Table, RootScope, 'mFast', 5) <>
      KISTOCHKA_NO_SYMBOL) and
    (SymbolsLookupLocal(Table, RootScope, 'mSafe', 5) <>
      KISTOCHKA_NO_SYMBOL));

  Check('record fields do not leak into the root scope',
    SymbolsLookupLocal(Table, RootScope, 'CellValue', 9) =
      KISTOCHKA_NO_SYMBOL);

  AdjustScope := KISTOCHKA_NO_SCOPE;
  ReadValueScope := KISTOCHKA_NO_SCOPE;
  RecordScope := KISTOCHKA_NO_SCOPE;
  FoundValue := False;
  FoundLocal := False;
  FoundResult := False;
  FoundField := False;

  for I := 0 to Table.ScopeCount - 1 do
  begin
    if Table.Scopes[I].Parent = RootScope then
    begin
      if SymbolsLookupLocal(Table, I, 'Value', 5) <>
         KISTOCHKA_NO_SYMBOL then
      begin
        AdjustScope := I;
        FoundValue := True;
      end;
      if SymbolsLookupLocal(Table, I, 'Result', 6) <>
         KISTOCHKA_NO_SYMBOL then
      begin
        ReadValueScope := I;
        FoundResult := True;
      end;
      if SymbolsLookupLocal(Table, I, 'CellValue', 9) <>
         KISTOCHKA_NO_SYMBOL then
      begin
        RecordScope := I;
        FoundField := True;
      end;
      if SymbolsLookupLocal(Table, I, 'Local', 5) <>
         KISTOCHKA_NO_SYMBOL then
        FoundLocal := True;
    end;
  end;

  Check('procedure parameters receive their own scope',
    FoundValue and (AdjustScope <> KISTOCHKA_NO_SCOPE));
  Check('procedure local variables enter the procedure scope',
    FoundLocal);
  Check('function Result receives its own function scope',
    FoundResult and (ReadValueScope <> KISTOCHKA_NO_SCOPE));
  Check('record fields receive a separate record scope',
    FoundField and (RecordScope <> KISTOCHKA_NO_SCOPE));

  Check('nested procedure scope can shadow a root constant',
    (SymbolsLookup(Table, AdjustScope, 'Limit', 5) <>
      KISTOCHKA_NO_SYMBOL) and
    (SymbolsLookup(Table, AdjustScope, 'Limit', 5) <> LimitSymbol));
  Check('function scope can resolve the root variable',
    SymbolsLookup(Table, ReadValueScope, 'Count', 5) = CountSymbol);
  Check('record field is found only in its record scope',
    (SymbolsLookupLocal(Table, RecordScope, 'CellValue', 9) <>
      KISTOCHKA_NO_SYMBOL) and
    (SymbolsLookupLocal(Table, RootScope, 'CellValue', 9) =
      KISTOCHKA_NO_SYMBOL));
end;

procedure TestDuplicateDeclaration;
begin
  LoadSource(DuplicateSource);
  Check('duplicate fixture AST is syntactically valid',
    ParseSourceWithAst(@Source[0], SourceLength, Arena, RootScope,
      ParseError));

  Check('duplicate declarations are rejected',
    not CollectAstSymbols(@Source[0], SourceLength, Arena, Table,
      RootScope, SemanticError));
  Check('duplicate diagnostic identifies the symbol-table rule',
    (SemanticError.Code = smeSymbolDeclaration) and
    (SemanticError.SymbolError = seDuplicateName));
  Check('duplicate diagnostic points to the second declaration',
    SemanticError.Offset > 0);
end;

begin
  TestCollectedProgram;
  TestDuplicateDeclaration;

  if Failures <> 0 then
  begin
    Write('Kistochka semantic self-test: ');
    Write(Failures, ' failure(s) of ', Checks);
    WriteLn;
    Halt(1);
  end;

  Write('Kistochka semantic self-test: ');
  Write(Checks, ' checks passed');
  WriteLn;
end.
