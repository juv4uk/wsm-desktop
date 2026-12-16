{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест першого семантичного проходу Кісточки: декларації й області. }

program kistochka_semantics_selftest;

{$mode objfpc}{$H-}{$J-}

uses
  kistochka_parser, kistochka_ast, kistochka_semantics, kistochka_symbols;

const
  MaxSourceBytes = 16384;

  GoodProgram: PChar =
    'program SemanticOk;' + #10 +
    'const Limit = 10;' + #10 +
    'type TIndex = LongInt;' + #10 +
    'var Global: TIndex;' + #10 +
    'procedure Reset(var Value: TIndex);' + #10 +
    'var Local: TIndex;' + #10 +
    'begin Local := Limit; Value := Local; end;' + #10 +
    'function Add(LeftValue, RightValue: TIndex): TIndex;' + #10 +
    'begin Add := LeftValue + RightValue; end;' + #10 +
    'begin Global := Add(1, 2); end.';

  ShadowProgram: PChar =
    'program Shadow;' + #10 +
    'var Value: LongInt;' + #10 +
    'procedure Inner;' + #10 +
    'var Value: LongInt;' + #10 +
    'begin Value := 1; end;' + #10 +
    'begin Value := 2; end.';

  GoodUnit: PChar =
    'unit semantic.example;' + #10 +
    'interface' + #10 +
    'type TPair = record LeftValue: LongInt; RightValue: LongInt; end;' + #10 +
    'function Add(LeftValue, RightValue: LongInt): LongInt;' + #10 +
    'implementation' + #10 +
    'function Add(LeftValue, RightValue: LongInt): LongInt;' + #10 +
    'begin Add := LeftValue + RightValue; end;' + #10 +
    'end.';

  MissingUnitImplementation: PChar =
    'unit MissingImplementation;' + #10 +
    'interface' + #10 +
    'procedure MustBeImplemented;' + #10 +
    'implementation' + #10 +
    'end.';

  DuplicateVariables: PChar =
    'program Bad;' + #10 +
    'var Count, count: LongInt;' + #10 +
    'begin end.';

  DuplicateFields: PChar =
    'program Bad;' + #10 +
    'type TRecord = record Name: LongInt; name: LongInt; end;' + #10 +
    'begin end.';

  DuplicateParameters: PChar =
    'program Bad;' + #10 +
    'procedure Run(Value, value: LongInt); begin end;' + #10 +
    'begin end.';

  DuplicateRoutines: PChar =
    'program Bad;' + #10 +
    'procedure Run; begin end;' + #10 +
    'procedure run; begin end;' + #10 +
    'begin end.';

  UnknownType: PChar =
    'program BadType;' + #10 +
    'var Value: MissingType;' + #10 +
    'begin end.';

  MismatchedFunctionType: PChar =
    'unit BadSignature;' + #10 +
    'interface' + #10 +
    'function Value: LongInt;' + #10 +
    'implementation' + #10 +
    'function Value: QWord;' + #10 +
    'begin Value := 1; end;' + #10 +
    'end.';

  AliasCycle: PChar =
    'program Bad;' + #10 +
    'type TFirst = TSecond; TSecond = TFirst;' + #10 +
    'begin end.';

  SelfAliasCycle: PChar =
    'program Bad;' + #10 +
    'type TSelf = TSelf;' + #10 +
    'begin end.';

  CompositeTypes: PChar =
    'program Types;' + #10 +
    'type PByte = ^Byte;' + #10 +
    'TBytes = array[0..3] of Byte;' + #10 +
    'TRecord = record Count: LongInt; end;' + #10 +
    'TState = (stFree, stUsed);' + #10 +
    'var P: PByte; A: TBytes; R: TRecord; S: TState;' + #10 +
    'var AddressValue: PtrUInt;' + #10 +
    'begin end.';

  PredefinedSystemType: PChar =
    'program SystemTypes;' + #10 +
    'var Data: PByte;' + #10 +
    'begin end.';

  UnknownIdentifier: PChar =
    'program MissingValue;' + #10 +
    'var Value: LongInt;' + #10 +
    'begin Value := Missing; end.';

  UnknownRoutine: PChar =
    'program MissingRoutine;' + #10 +
    'begin Missing(); end.';

  NonCallableValue: PChar =
    'program NotCallable;' + #10 +
    'var Value: LongInt;' + #10 +
    'begin Value(); end.';

  KnownSystemIntrinsic: PChar =
    'program SystemIntrinsic;' + #10 +
    'begin Halt(0); end.';

  PredefinedPByteCast: PChar =
    'program PredefinedCast;' + #10 +
    'var AddressValue: PtrUInt; Data: PByte;' + #10 +
    'begin Data := PByte(AddressValue); end.';

  FieldAssignment: PChar =
    'program FieldAssignment;' + #10 +
    'type TItem = record Value: LongInt; end;' + #10 +
    'var Item: TItem;' + #10 +
    'begin Item. Value := 1; end.';

  ValidBooleanExpressions: PChar =
    'program Typed;' + #10 +
    'var Number: LongInt; WideNumber: QWord; Flag: Boolean;' + #10 +
    'begin' + #10 +
    '  Number := 1 + 2 * 3;' + #10 +
    '  Flag := Number <> 0;' + #10 +
    '  if WideNumber > High(QWord) then WideNumber := 0;' + #10 +
    '  if Flag then Number := 1 else Number := 0;' + #10 +
    '  while Flag do Flag := False;' + #10 +
    '  repeat Number := Number - 1; until Number = 0;' + #10 +
    'end.';

  BadOperatorTypes: PChar =
    'program BadOperator;' + #10 +
    'var Flag: Boolean; Number: LongInt;' + #10 +
    'begin Number := Flag + 1; end.';

  BadAssignmentType: PChar =
    'program BadAssignment;' + #10 +
    'var Flag: Boolean;' + #10 +
    'begin Flag := 1; end.';

  BadConditionType: PChar =
    'program BadCondition;' + #10 +
    'var Flag: LongInt;' + #10 +
    'begin if Flag then Flag := 1; end.';

  BadProcedureExpression: PChar =
    'program BadProcedureExpression;' + #10 +
    'var Number: LongInt;' + #10 +
    'procedure Stop; begin end;' + #10 +
    'begin Number := Stop(); end.';

  BadVoidIntrinsicExpression: PChar =
    'program BadVoidIntrinsic;' + #10 +
    'var Number: LongInt;' + #10 +
    'begin Number := Halt(0); end.';

  BadConstantAssignment: PChar =
    'program BadConstantAssignment;' + #10 +
    'const Limit = 10;' + #10 +
    'begin Limit := 11; end.';

  ConstantTypes: PChar =
    'program ConstantTypes;' + #10 +
    'const Answer = 42; Enabled = True; NextAnswer = Answer + 1;' + #10 +
    'var Number: LongInt; Flag: Boolean;' + #10 +
    'begin Number := NextAnswer; Flag := Enabled; end.';

  BadConstantAssignmentType: PChar =
    'program BadConstantAssignmentType;' + #10 +
    'const Answer = 42;' + #10 +
    'var Flag: Boolean;' + #10 +
    'begin Flag := Answer; end.';

  BadBareTypeValue: PChar =
    'program BadBareTypeValue;' + #10 +
    'var Number: LongInt;' + #10 +
    'begin Number := QWord; end.';

  FieldExpression: PChar =
    'program FieldExpression;' + #10 +
    'type TItem = record Value: LongInt; end;' + #10 +
    'var Item: TItem; Copy: LongInt;' + #10 +
    'begin Copy := Item.Value; end.';

type
  TSourceBuffer = array[0..MaxSourceBytes - 1] of Char;

var
  Source: TSourceBuffer;
  SourceLength: LongInt;
  Arena: TAstArena;
  RootId: TAstNodeId;
  ParseError: TParseError;
  SemanticError: TSemanticError;
  Table: TSymbolTable;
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

function NameLength(Name: PChar): LongInt;
begin
  Result := 0;
  if Name = nil then
    Exit;
  while Name[Result] <> #0 do
    Inc(Result);
end;

function FindNameOffset(Name: PChar): LongInt;
var
  I, J, LengthOfName: LongInt;
  Match: Boolean;
begin
  Result := -1;
  LengthOfName := NameLength(Name);
  if (LengthOfName <= 0) or (LengthOfName > SourceLength) then
    Exit;
  for I := 0 to SourceLength - LengthOfName do
  begin
    Match := True;
    for J := 0 to LengthOfName - 1 do
      if Source[I + J] <> Name[J] then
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

function ParseAndAnalyze(Text: PChar): Boolean;
begin
  LoadSource(Text);
  RootId := KISTOCHKA_AST_NO_NODE;
  if not ParseSourceWithAst(@Source[0], SourceLength, Arena,
    RootId, ParseError) then
  begin
    Result := False;
    Exit;
  end;
  Result := AnalyzeDeclarations(@Source[0], SourceLength, Arena,
    RootId, Table, SemanticError);
end;

procedure TestProgramDeclarations;
var
  LimitId, TypeId, GlobalId, ResetId, AddId, LocalId: TSymbolId;
  ValueId, LeftId, RightId: TSymbolId;
  Routine: TSymbol;
  ResetScope, AddScope: TSymbolScopeId;
  ScopeIndex: LongInt;
begin
  Check('program declarations and routine scopes are accepted',
    ParseAndAnalyze(GoodProgram));

  Check('symbol table invariants hold for the program',
    SymbolsValidate(Table));
  Check('root constants and types are collected',
    (SymbolsLookupLocal(Table, 0, FindNameOffset('Limit'), 5) <> KISTOCHKA_NO_SYMBOL) and
    (SymbolsLookupLocal(Table, 0, FindNameOffset('TIndex'), 6) <> KISTOCHKA_NO_SYMBOL));
  Check('root variable and routines are collected',
    (SymbolsLookupLocal(Table, 0, FindNameOffset('Global'), 6) <> KISTOCHKA_NO_SYMBOL) and
    (SymbolsLookupLocal(Table, 0, FindNameOffset('Reset'), 5) <> KISTOCHKA_NO_SYMBOL) and
    (SymbolsLookupLocal(Table, 0, FindNameOffset('Add'), 3) <> KISTOCHKA_NO_SYMBOL));

  LimitId := SymbolsLookupLocal(Table, 0, FindNameOffset('Limit'), 5);
  TypeId := SymbolsLookupLocal(Table, 0, FindNameOffset('TIndex'), 6);
  GlobalId := SymbolsLookupLocal(Table, 0, FindNameOffset('Global'), 6);
  ResetId := SymbolsLookupLocal(Table, 0, FindNameOffset('Reset'), 5);
  AddId := SymbolsLookupLocal(Table, 0, FindNameOffset('Add'), 3);
  Check('declaration kinds are preserved',
    SymbolsGet(Table, LimitId, Routine) and (Routine.Kind = skConstant) and
    SymbolsGet(Table, TypeId, Routine) and (Routine.Kind = skType) and
    SymbolsGet(Table, GlobalId, Routine) and (Routine.Kind = skVariable) and
    SymbolsGet(Table, ResetId, Routine) and (Routine.Kind = skProcedure) and
    SymbolsGet(Table, AddId, Routine) and (Routine.Kind = skFunction) and
    Routine.HasDefinition);

  Check('primitive type reaches the named type symbol',
    SymbolsGet(Table, TypeId, Routine) and
    (Routine.TypeKind = stLongInt));
  Check('variable retains its exact named type',
    SymbolsGet(Table, GlobalId, Routine) and
    (Routine.TypeKind = stNamed) and
    (Routine.TypeSymbolId = TypeId));
  Check('function result type is retained',
    SymbolsGet(Table, AddId, Routine) and
    (Routine.TypeKind = stNamed) and
    (Routine.TypeSymbolId = TypeId));

  ResetScope := KISTOCHKA_NO_SCOPE;
  for LocalId := 0 to Table.ScopeCount - 1 do
    if (Table.Scopes[LocalId].Parent = 0) and
       (SymbolsLookupLocal(Table, LocalId, FindNameOffset('Value'), 5) <>
         KISTOCHKA_NO_SYMBOL) then
      ResetScope := LocalId;
  Check('routine scope contains its parameter and local declaration',
    (ResetScope <> KISTOCHKA_NO_SCOPE) and
    (SymbolsLookupLocal(Table, ResetScope, FindNameOffset('Local'), 5) <>
      KISTOCHKA_NO_SYMBOL));

  ValueId := SymbolsLookupLocal(Table, ResetScope, FindNameOffset('Value'), 5);
  AddScope := KISTOCHKA_NO_SCOPE;
  for ScopeIndex := 0 to Table.ScopeCount - 1 do
    if (Table.Scopes[ScopeIndex].Parent = 0) and
       (SymbolsLookupLocal(Table, ScopeIndex, FindNameOffset('LeftValue'), 10) <>
         KISTOCHKA_NO_SYMBOL) and
       (SymbolsLookupLocal(Table, ScopeIndex, FindNameOffset('RightValue'), 11) <>
         KISTOCHKA_NO_SYMBOL) then
      AddScope := ScopeIndex;
  LeftId := SymbolsLookupLocal(Table, AddScope, FindNameOffset('LeftValue'), 10);
  RightId := SymbolsLookupLocal(Table, AddScope, FindNameOffset('RightValue'), 11);
  Check('parameters live in their routine scopes',
    (ValueId <> KISTOCHKA_NO_SYMBOL) and
    (LeftId <> KISTOCHKA_NO_SYMBOL) and
    (RightId <> KISTOCHKA_NO_SYMBOL));
end;

procedure TestShadowing;
var
  GlobalValue, LocalValue: TSymbolId;
  ChildScope: TSymbolScopeId;
begin
  Check('nested local shadowing is accepted', ParseAndAnalyze(ShadowProgram));
  GlobalValue := SymbolsLookupLocal(Table, 0, FindNameOffset('Value'), 5);
  ChildScope := KISTOCHKA_NO_SCOPE;
  for LocalValue := 0 to Table.ScopeCount - 1 do
    if (Table.Scopes[LocalValue].Parent = 0) and
       (SymbolsLookupLocal(Table, LocalValue, FindNameOffset('Value'), 5) <>
         KISTOCHKA_NO_SYMBOL) then
      ChildScope := LocalValue;
  LocalValue := SymbolsLookupLocal(Table, ChildScope, FindNameOffset('Value'), 5);
  Check('inner declaration shadows without replacing outer declaration',
    (GlobalValue <> KISTOCHKA_NO_SYMBOL) and
    (ChildScope <> KISTOCHKA_NO_SCOPE) and
    (LocalValue <> KISTOCHKA_NO_SYMBOL) and
    (GlobalValue <> LocalValue));
  Check('shadowed variable is resolved in the nearest scope',
    SymbolsLookup(Table, ChildScope, FindNameOffset('VALUE'), 5) = LocalValue);
end;

procedure TestMissingUnitImplementation;
begin
  Check('unit interface routine without implementation is rejected',
    not ParseAndAnalyze(MissingUnitImplementation));
  Check('missing unit implementation has a specific semantic error',
    SemanticError.Code = semRoutineMissingImplementation);
end;

procedure TestUnitForwardDefinition;
var
  RoutineId: TSymbolId;
  Routine: TSymbol;
  FieldScope: TSymbolScopeId;
  I: LongInt;
begin
  Check('unit interface declaration and implementation match',
    ParseAndAnalyze(GoodUnit));
  RoutineId := SymbolsLookupLocal(Table, 0, FindNameOffset('Add'), 3);
  Check('implementation marks the interface routine as defined',
    SymbolsGet(Table, RoutineId, Routine) and
    (Routine.Kind = skFunction) and Routine.HasDefinition);
  Check('interface and implementation preserve function result type',
    SymbolsGet(Table, RoutineId, Routine) and
    (Routine.TypeKind = stLongInt));
  FieldScope := KISTOCHKA_NO_SCOPE;
  for I := 0 to Table.SymbolCount - 1 do
    if Table.Symbols[I].Kind = skField then
      FieldScope := Table.Symbols[I].ScopeId;
  Check('record fields have their own scope',
    (FieldScope <> KISTOCHKA_NO_SCOPE) and
    (Table.Scopes[FieldScope].Parent = 0) and
    (SymbolsLookupLocal(Table, FieldScope, FindNameOffset('LeftValue'), 10) <>
      KISTOCHKA_NO_SYMBOL) and
    (SymbolsLookupLocal(Table, FieldScope, FindNameOffset('RightValue'), 11) <>
      KISTOCHKA_NO_SYMBOL));
  Check('unit symbol table invariants hold', SymbolsValidate(Table));
end;

procedure TestTypeFailure(Text: PChar; Expected: TSemanticErrorCode;
  const Label: PChar);
begin
  Check('invalid type/signature parses but fails semantic analysis',
    not ParseAndAnalyze(Text));
  Check(Label, SemanticError.Code = Expected);
end;


function NodeTextEquals(NodeId: TAstNodeId; Name: PChar): Boolean;
var
  I, NameLen, NodeLen: LongInt;
  A, B: Char;
begin
  Result := False;
  if (NodeId < 0) or (NodeId >= Arena.Count) or (Name = nil) then
    Exit;
  NameLen := 0;
  while Name[NameLen] <> #0 do
    Inc(NameLen);
  NodeLen := Arena.Nodes[NodeId].EndOffset -
    Arena.Nodes[NodeId].StartOffset;
  if (NodeLen <> NameLen) or (NameLen <= 0) then
    Exit;
  for I := 0 to NameLen - 1 do
  begin
    A := Source[Arena.Nodes[NodeId].StartOffset + I];
    B := Name[I];
    if (A >= 'A') and (A <= 'Z') then
      A := Chr(Ord(A) + 32);
    if (B >= 'A') and (B <= 'Z') then
      B := Chr(Ord(B) + 32);
    if A <> B then
      Exit;
  end;
  Result := True;
end;

function FindResolvedReference(Name: PChar): TSymbolId;
var
  I: LongInt;
begin
  Result := KISTOCHKA_NO_SYMBOL;
  for I := 0 to Arena.Count - 1 do
    if (Arena.Nodes[I].Kind = akIdentifier) and
       (Arena.Nodes[I].ResolvedSymbolId >= 0) and
       NodeTextEquals(I, Name) then
    begin
      Result := Arena.Nodes[I].ResolvedSymbolId;
      Exit;
    end;
end;

procedure TestReferenceFailure(Text: PChar; Expected: TSemanticErrorCode;
  const Label: PChar);
begin
  if ParseAndAnalyze(Text) then
  begin
    Check(Label, False);
    Exit;
  end;
  Check(Label, SemanticError.Code = Expected);
end;

procedure TestIdentifierResolution;
var
  AddId, GlobalId, LeftId: TSymbolId;
  I, CalleeId, ResolvedCount: LongInt;
  FoundIntrinsic: Boolean;
begin
  Check('identifiers across declarations and routine scopes are resolved',
    ParseAndAnalyze(GoodProgram));
  AddId := SymbolsLookupLocal(Table, 0, FindNameOffset('Add'), 3);
  GlobalId := SymbolsLookupLocal(Table, 0, FindNameOffset('Global'), 6);
  LeftId := KISTOCHKA_NO_SYMBOL;
  for I := 0 to Table.ScopeCount - 1 do
  begin
    LeftId := SymbolsLookupLocal(Table, I, FindNameOffset('LeftValue'), 10);
    if LeftId <> KISTOCHKA_NO_SYMBOL then
      Break;
  end;
  ResolvedCount := 0;
  for I := 0 to Arena.Count - 1 do
    if (Arena.Nodes[I].Kind = akIdentifier) and
       (Arena.Nodes[I].ResolvedSymbolId >= 0) then
      Inc(ResolvedCount);
  Check('AST retains resolved symbol IDs for identifier uses',
    ResolvedCount >= 8);
  Check('global reference binds to its declaration',
    (GlobalId <> KISTOCHKA_NO_SYMBOL) and
    (FindResolvedReference('Global') = GlobalId));
  Check('parameter reference binds to its routine declaration',
    (LeftId <> KISTOCHKA_NO_SYMBOL) and
    (FindResolvedReference('LeftValue') = LeftId));
  Check('function call target binds to its function declaration',
    (AddId <> KISTOCHKA_NO_SYMBOL) and
    (FindResolvedReference('Add') = AddId));

  Check('known System intrinsic call is accepted',
    ParseAndAnalyze(KnownSystemIntrinsic));
  FoundIntrinsic := False;
  for I := 0 to Arena.Count - 1 do
    if Arena.Nodes[I].Kind = akCallExpression then
    begin
      CalleeId := Arena.Nodes[I].FirstChild;
      if (CalleeId >= 0) and
         (Arena.Nodes[CalleeId].ResolvedSymbolId =
           KISTOCHKA_AST_INTRINSIC_SYMBOL) then
        FoundIntrinsic := True;
    end;
  Check('intrinsic call target is tagged without a fake user symbol',
    FoundIntrinsic);
  Check('predefined PByte cast is accepted',
    ParseAndAnalyze(PredefinedPByteCast));
end;


procedure TestFieldAssignmentBinding;
var
  ItemId: TSymbolId;
  I, ParentId: LongInt;
  FieldRemainsUnresolved, ExpressionFieldUnresolved: Boolean;
  ExpressionItemId: TSymbolId;
begin
  Check('record field assignment is accepted by name binding',
    ParseAndAnalyze(FieldAssignment));
  ItemId := SymbolsLookupLocal(Table, 0, FindNameOffset('Item'), 4);
  Check('field assignment base resolves to its variable',
    (ItemId <> KISTOCHKA_NO_SYMBOL) and
    (FindResolvedReference('Item') = ItemId));
  FieldRemainsUnresolved := False;
  for I := 0 to Arena.Count - 1 do
    if (Arena.Nodes[I].Kind = akIdentifier) and
       NodeTextEquals(I, 'Value') and
       (Arena.Nodes[I].ResolvedSymbolId = KISTOCHKA_AST_NO_RESOLVED_SYMBOL) then
    begin
      ParentId := Arena.Nodes[I].Parent;
      if (ParentId >= 0) and
         (Arena.Nodes[ParentId].Kind = akAssignment) then
        FieldRemainsUnresolved := True;
    end;
  Check('statement field selector is kept distinct from a variable reference',
    FieldRemainsUnresolved);

  Check('record field selector in an expression is parsed and bound safely',
    ParseAndAnalyze(FieldExpression));
  ExpressionItemId := SymbolsLookupLocal(Table, 0,
    FindNameOffset('Item'), 4);
  Check('expression field base resolves to the record variable',
    (ExpressionItemId <> KISTOCHKA_NO_SYMBOL) and
    (FindResolvedReference('Item') = ExpressionItemId));
  ExpressionFieldUnresolved := False;
  for I := 0 to Arena.Count - 1 do
    if (Arena.Nodes[I].Kind = akIdentifier) and
       NodeTextEquals(I, 'Value') and
       (Arena.Nodes[I].ResolvedSymbolId = KISTOCHKA_AST_NO_RESOLVED_SYMBOL) then
    begin
      ParentId := Arena.Nodes[I].Parent;
      if (ParentId >= 0) and
         (Arena.Nodes[ParentId].Kind = akFieldExpression) then
        ExpressionFieldUnresolved := True;
    end;
  Check('expression field selector remains a member lookup, not a variable',
    ExpressionFieldUnresolved);
end;



procedure TestConstantTypes;
var
  AnswerId, EnabledId, NextId: TSymbolId;
  Value: TSymbol;
begin
  Check('literal and dependent constant types are inferred',
    ParseAndAnalyze(ConstantTypes));
  AnswerId := SymbolsLookupLocal(Table, 0, FindNameOffset('Answer'), 6);
  EnabledId := SymbolsLookupLocal(Table, 0, FindNameOffset('Enabled'), 7);
  NextId := SymbolsLookupLocal(Table, 0, FindNameOffset('NextAnswer'), 10);
  Check('integer and Boolean constants retain inferred types',
    SymbolsGet(Table, AnswerId, Value) and (Value.TypeKind = stLongInt) and
    SymbolsGet(Table, EnabledId, Value) and (Value.TypeKind = stBoolean) and
    SymbolsGet(Table, NextId, Value) and (Value.TypeKind = stLongInt));
  TestTypeFailure(BadConstantAssignmentType, semAssignmentTypeMismatch,
    'Boolean assignment rejects an integer constant');
  TestTypeFailure(BadBareTypeValue, semUnknownType,
    'bare type descriptor is not a runtime value');
end;

procedure TestExpressionTyping;
begin
  Check('scalar arithmetic, comparisons and boolean conditions are accepted',
    ParseAndAnalyze(ValidBooleanExpressions));
  TestTypeFailure(BadOperatorTypes, semOperatorTypeMismatch,
    'boolean and integer operands cannot be added');
  TestTypeFailure(BadAssignmentType, semAssignmentTypeMismatch,
    'integer cannot be assigned to a Boolean variable');
  TestTypeFailure(BadConditionType, semConditionTypeMismatch,
    'if condition must be Boolean');
  TestTypeFailure(BadProcedureExpression, semNotCallable,
    'procedure call cannot produce an expression value');
  TestTypeFailure(BadVoidIntrinsicExpression, semNotCallable,
    'void System intrinsic cannot produce an expression value');
  TestTypeFailure(BadConstantAssignment, semNotAssignable,
    'constant cannot be used as an assignment target');
end;

procedure TestCompositeAliasAssignment;
const
  CompositeAliasAssignment: PChar =
    'program CompositeAliasAssignment;' + #10 +
    'type TRecord = record Value: LongInt; end;' + #10 +
    'TAlias = TRecord;' + #10 +
    'var Original: TRecord; CopyValue: TAlias;' + #10 +
    'begin Original := CopyValue; end.';
begin
  Check('a named record alias is assignment-compatible with its base type',
    ParseAndAnalyze(CompositeAliasAssignment));
end;

procedure TestCompositeTypes;
var
  PointerId, ArrayId, RecordId, EnumId, PtrUIntId: TSymbolId;
  Value: TSymbol;
begin
  Check('pointer, array, record and enumeration types are accepted',
    ParseAndAnalyze(CompositeTypes));
  PointerId := SymbolsLookupLocal(Table, 0, FindNameOffset('PByte'), 5);
  ArrayId := SymbolsLookupLocal(Table, 0, FindNameOffset('TBytes'), 6);
  RecordId := SymbolsLookupLocal(Table, 0, FindNameOffset('TRecord'), 7);
  EnumId := SymbolsLookupLocal(Table, 0, FindNameOffset('TState'), 6);
  PtrUIntId := SymbolsLookupLocal(Table, 0, FindNameOffset('AddressValue'), 12);
  Check('composite type kinds and PtrUInt are recorded distinctly',
    SymbolsGet(Table, PointerId, Value) and (Value.TypeKind = stPointer) and
    SymbolsGet(Table, ArrayId, Value) and (Value.TypeKind = stArray) and
    SymbolsGet(Table, RecordId, Value) and (Value.TypeKind = stRecord) and
    SymbolsGet(Table, EnumId, Value) and (Value.TypeKind = stEnumeration) and
    SymbolsGet(Table, PtrUIntId, Value) and (Value.TypeKind = stPtrUInt));
  Check('composite typed symbol table remains valid', SymbolsValidate(Table));
end;

procedure TestPredefinedSystemType;
var
  DataId: TSymbolId;
  Value: TSymbol;
begin
  Check('predefined System PByte type is accepted',
    ParseAndAnalyze(PredefinedSystemType));
  DataId := SymbolsLookupLocal(Table, 0, FindNameOffset('Data'), 4);
  Check('PByte is represented as a pointer type',
    SymbolsGet(Table, DataId, Value) and (Value.TypeKind = stPointer));
  Check('predefined type use preserves table invariants',
    SymbolsValidate(Table));
end;

procedure TestDuplicate(Text: PChar; const Label: PChar);
begin
  if ParseAndAnalyze(Text) then
  begin
    Check(Label, False);
    Exit;
  end;
  Check(Label, SemanticError.Code = semDuplicateDeclaration);
  Check('duplicate diagnostic points into the source',
    (SemanticError.Offset > 0) and
    (SemanticError.SymbolError = seDuplicateName));
end;

begin
  TestProgramDeclarations;
  TestIdentifierResolution;
  TestFieldAssignmentBinding;
  TestExpressionTyping;
  TestConstantTypes;
  TestReferenceFailure(UnknownIdentifier, semUnknownIdentifier,
    'unknown value reference is rejected');
  TestReferenceFailure(UnknownRoutine, semUnknownIdentifier,
    'unknown routine call is rejected');
  TestReferenceFailure(NonCallableValue, semNotCallable,
    'calling a non-callable variable is rejected');
  TestShadowing;
  TestUnitForwardDefinition;
  TestMissingUnitImplementation;
  TestDuplicate(DuplicateVariables,
    'same-scope variable duplicate is rejected');
  TestDuplicate(DuplicateFields,
    'same-record field duplicate is rejected');
  TestDuplicate(DuplicateParameters,
    'same-routine parameter duplicate is rejected');
  TestDuplicate(DuplicateRoutines,
    'duplicate routine definition is rejected');
  TestCompositeTypes;
  TestCompositeAliasAssignment;
  TestPredefinedSystemType;
  TestTypeFailure(UnknownType, semUnknownType,
    'undeclared type name is rejected');
  TestTypeFailure(MismatchedFunctionType, semTypeMismatch,
    'interface and implementation function result types must match');
  TestTypeFailure(AliasCycle, semSymbolTable,
    'mutually recursive named aliases are rejected');
  TestTypeFailure(SelfAliasCycle, semSymbolTable,
    'self-referential named alias is rejected');

  if Failures > 0 then
  begin
    Write('Kistochka semantics self-test: ');
    Write(Failures, ' failure(s) of ', Checks);
    WriteLn;
    Halt(1);
  end;

  Write('Kistochka semantics self-test: ');
  Write(Checks, ' checks passed');
  WriteLn;
end.
