{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Поведінковий корпус першої Кісточки: прийняті й відхилені програми. }

program kistochka_selftest;

{$mode objfpc}{$H-}{$J-}

uses
  kistochka_parser, kistochka_ast;

const
  MaxFixtureBytes = 16384;

  GoodProgram: PChar =
    'program Arithmetic;' + #10 +
    '(* outer comment (* nested comment *) still outer *)' + #10 +
    'const MaxCount = 16; Mask = $FF; Marker = ''A'';' + #10 +
    'type TCount = LongInt;' + #10 +
    'var Count: TCount; Enabled: Boolean; Letter: Char;' + #10 +
    'procedure Clear(var Value: LongInt);' + #10 +
    'begin Value := 0; end;' + #10 +
    'function Add(A, B: LongInt): LongInt;' + #10 +
    'begin Add := A + B; end;' + #10 +
    'begin' + #10 +
    '  Count := Add(1, 2); Enabled := True; Letter := Marker;' + #10 +
    '  if Count > 0 then Count := Count - 1 else Count := 0;' + #10 +
    '  while Count > 0 do Count := Count - 1;' + #10 +
    '  repeat Count := Count + 1; until Count = 2;' + #10 +
    '  for Count := 0 to 3 do Count := Count + 1;' + #10 +
    '  Clear(Count);' + #10 +
    'end.';

  BadUnit: PChar =
    'unit Bad; interface implementation end.';

  BadUses: PChar =
    'program Bad; uses SysUtils; begin end.';

  BadEmptyConst: PChar =
    'program Bad; const var Value: LongInt; begin end.';

  BadEmptyType: PChar =
    'program Bad; type var Value: LongInt; begin end.';

  BadEmptyVar: PChar =
    'program Bad; var begin end.';

  BadArray: PChar =
    'program Bad; type Bytes = array[0..7] of Byte; begin end.';

  BadRecord: PChar =
    'program Bad; type TItem = record Value: LongInt; end; begin end.';

  BadEnum: PChar =
    'program Bad; type TState = (stFree, stUsed); begin end.';

  BadPointer: PChar =
    'program Bad; type PByte = ^Byte; begin end.';

  BadCase: PChar =
    'program Bad; var Value: LongInt; begin case Value of 0: Value := 1; end; end.';

  BadClass: PChar =
    'program Bad; type Thing = class end; begin end.';

  BadException: PChar =
    'program Bad; begin try begin end except end; end.';

  BadManagedString: PChar =
    'program Bad; var Text: string; begin end.';

  BadDirective: PChar =
    '{$mode objfpc} program Bad; begin end.';

  BadParenthesizedDirective: PChar =
    '(*$mode objfpc*) program Bad; begin end.';

  BadStringLiteral: PChar =
    'program Bad; begin Write(''hello''); end.';

  BadExpression: PChar =
    'program Bad;' + #10 +
    'begin' + #10 +
    '  Value := ;' + #10 +
    'end.';

  BadRealDivision: PChar =
    'program Bad; var A, B: LongInt; begin A := B / 2; end.';

  MaxIntegerProgram: PChar =
    'program MaxInteger; const Value = 18446744073709551615; begin end.';

  OverflowInteger: PChar =
    'program Bad; const Value = 18446744073709551616; begin end.';

  EmptyHexInteger: PChar =
    'program Bad; const Value = $; begin end.';

  BadCharacter: PChar =
    'program Bad;' + #10 +
    'begin' + #10 +
    '  ?' + #10 +
    'end.';

type
  TFixtureBuffer = array[0..MaxFixtureBytes - 1] of Char;

var
  Fixture: TFixtureBuffer;
  FixtureLength: LongInt;
  Failures: LongInt;
  AstArena: TAstArena;

procedure LoadFixture(Text: PChar);
begin
  FixtureLength := 0;
  while (Text[FixtureLength] <> #0) and
    (FixtureLength < MaxFixtureBytes) do
  begin
    Fixture[FixtureLength] := Text[FixtureLength];
    FixtureLength := FixtureLength + 1;
  end;
end;

procedure TestAccepted(Name, Text: PChar);
var
  Error: TParseError;
begin
  LoadFixture(Text);
  if ParseSource(@Fixture[0], FixtureLength, Error) then
    WriteLn('PASS: ', Name)
  else
  begin
    Write('FAIL: ', Name, ' unexpectedly rejected at ',
      Error.Line, ':', Error.Column, ' code=', Ord(Error.Code));
    WriteLn;
    Failures := Failures + 1;
  end;
end;

procedure TestRejected(Name, Text: PChar; Expected: TParseErrorCode);
var
  Error: TParseError;
begin
  LoadFixture(Text);
  if not ParseSource(@Fixture[0], FixtureLength, Error) then
  begin
    if Error.Code = Expected then
      WriteLn('PASS: ', Name)
    else
    begin
      Write('FAIL: ', Name, ' wrong error=', Ord(Error.Code),
        ' expected=', Ord(Expected));
      WriteLn;
      Failures := Failures + 1;
    end;
  end
  else
  begin
    WriteLn('FAIL: ', Name, ' unexpectedly accepted');
    Failures := Failures + 1;
  end;
end;

procedure TestLexRejected(Name, Text: PChar; Expected: TLexError);
var
  Error: TParseError;
begin
  LoadFixture(Text);
  if (not ParseSource(@Fixture[0], FixtureLength, Error)) and
     (Error.Code = peLexical) and (Error.LexError = Expected) then
    WriteLn('PASS: ', Name)
  else
  begin
    WriteLn('FAIL: ', Name, ' wrong parser/lexer error');
    Failures := Failures + 1;
  end;
end;

procedure TestLocation;
var
  Error: TParseError;
begin
  LoadFixture(BadCharacter);
  if (not ParseSource(@Fixture[0], FixtureLength, Error)) and
     (Error.Code = peLexical) and
     (Error.Line = 3) and (Error.Column = 3) then
    WriteLn('PASS: byte/line/column location')
  else
  begin
    WriteLn('FAIL: byte/line/column location');
    Failures := Failures + 1;
  end;
end;

procedure TestNestingLimit;
const
  Prefix = 'program Deep; begin Value := ';
  Suffix = '; end.';
var
  I: LongInt;
  Error: TParseError;
begin
  FixtureLength := 0;
  for I := 1 to Length(Prefix) do
  begin
    Fixture[FixtureLength] := Prefix[I];
    Inc(FixtureLength);
  end;

  for I := 1 to 129 do
  begin
    Fixture[FixtureLength] := '(';
    Inc(FixtureLength);
  end;

  Fixture[FixtureLength] := '1';
  Inc(FixtureLength);

  for I := 1 to 129 do
  begin
    Fixture[FixtureLength] := ')';
    Inc(FixtureLength);
  end;

  for I := 1 to Length(Suffix) do
  begin
    Fixture[FixtureLength] := Suffix[I];
    Inc(FixtureLength);
  end;

  if (not ParseSource(@Fixture[0], FixtureLength, Error)) and
     (Error.Code = peNestingLimit) then
    WriteLn('PASS: deeply nested expressions fail with a bounded parser error')
  else
  begin
    WriteLn('FAIL: deeply nested expression did not hit the nesting limit');
    Inc(Failures);
  end;
end;


function FindChildKind(const Arena: TAstArena; ParentId: TAstNodeId;
  Kind: TAstNodeKind): TAstNodeId;
var
  ChildId, Steps: LongInt;
begin
  Result := KISTOCHKA_AST_NO_NODE;
  if (ParentId < 0) or (ParentId >= Arena.Count) then Exit;
  ChildId := Arena.Nodes[ParentId].FirstChild;
  Steps := 0;
  while (ChildId <> KISTOCHKA_AST_NO_NODE) and (Steps < Arena.Count) do
  begin
    if (ChildId < 0) or (ChildId >= Arena.Count) then Exit;
    if Arena.Nodes[ChildId].Kind = Kind then
    begin
      Result := ChildId;
      Exit;
    end;
    ChildId := Arena.Nodes[ChildId].NextSibling;
    Inc(Steps);
  end;
end;

procedure TestProgramAst;
var
  Error: TParseError;
  RootId, NameId, BlockId, CompoundId, FirstStatementId: TAstNodeId;
  RejectedAstWasEmpty: Boolean;
  TargetId, ValueId, CalleeId, ArgumentOneId, ArgumentTwoId: TAstNodeId;
  IfId, ConditionId: TAstNodeId;
  ConstId, ConstNameId, ConstValueId, TypeId, TypeNameId, TypeNodeId: TAstNodeId;
  VarId, VarNameId, VarTypeId: TAstNodeId;
  RoutineId, RoutineNameId, ParameterId, ParameterNameId, ParameterTypeId,
    RoutineBodyId: TAstNodeId;
begin
  LoadFixture(GoodProgram);
  if not ParseSourceWithAst(@Fixture[0], FixtureLength, AstArena, Error) then
  begin
    WriteLn('FAIL: повна програма не побудувала AST');
    Inc(Failures);
    Exit;
  end;

  RootId := 0;
  Check('program AST структурно валідне', AstValidate(AstArena));
  Check('корінь AST має тип program',
    (AstArena.Count > 0) and (AstArena.Nodes[RootId].Kind = akProgram));

  NameId := AstArena.Nodes[RootId].FirstChild;
  if (NameId < 0) or (NameId >= AstArena.Count) then Exit;
  BlockId := AstArena.Nodes[NameId].NextSibling;
  if (BlockId < 0) or (BlockId >= AstArena.Count) then Exit;
  Check('program містить ім’я та block',
    (AstArena.Nodes[NameId].Kind = akIdentifier) and
    (AstArena.Nodes[BlockId].Kind = akBlock));

  ConstId := FindChildKind(AstArena, BlockId, akConstDeclaration);
  TypeId := FindChildKind(AstArena, BlockId, akTypeDeclaration);
  VarId := FindChildKind(AstArena, BlockId, akVariableDeclaration);
  RoutineId := FindChildKind(AstArena, BlockId, akRoutineDeclaration);
  CompoundId := FindChildKind(AstArena, BlockId, akCompoundStatement);

  Check('block зберігає const declaration',
    ConstId <> KISTOCHKA_AST_NO_NODE);
  Check('block зберігає type declaration',
    TypeId <> KISTOCHKA_AST_NO_NODE);
  Check('block зберігає variable declaration',
    VarId <> KISTOCHKA_AST_NO_NODE);
  Check('block зберігає procedure/function declaration',
    RoutineId <> KISTOCHKA_AST_NO_NODE);
  Check('block містить окремий compound statement',
    CompoundId <> KISTOCHKA_AST_NO_NODE);
  if (ConstId < 0) or (ConstId >= AstArena.Count) or
     (TypeId < 0) or (TypeId >= AstArena.Count) or
     (VarId < 0) or (VarId >= AstArena.Count) or
     (RoutineId < 0) or (RoutineId >= AstArena.Count) or
     (CompoundId < 0) or (CompoundId >= AstArena.Count) then Exit;

  ConstNameId := AstArena.Nodes[ConstId].FirstChild;
  if (ConstNameId < 0) or (ConstNameId >= AstArena.Count) then Exit;
  ConstValueId := AstArena.Nodes[ConstNameId].NextSibling;
  if (ConstValueId < 0) or (ConstValueId >= AstArena.Count) then Exit;
  Check('const зберігає ім’я та значення у власному піддереві',
    (AstArena.Nodes[ConstNameId].Kind = akIdentifier) and
    (AstArena.Nodes[ConstValueId].Kind = akIntegerLiteral) and
    (AstArena.Nodes[ConstValueId].Value = 16));

  TypeNameId := AstArena.Nodes[TypeId].FirstChild;
  if (TypeNameId < 0) or (TypeNameId >= AstArena.Count) then Exit;
  TypeNodeId := AstArena.Nodes[TypeNameId].NextSibling;
  if (TypeNodeId < 0) or (TypeNodeId >= AstArena.Count) then Exit;
  Check('type alias зберігає ім’я та типове посилання',
    (AstArena.Nodes[TypeNameId].Kind = akIdentifier) and
    (AstArena.Nodes[TypeNodeId].Kind = akNamedType));

  VarNameId := AstArena.Nodes[VarId].FirstChild;
  if (VarNameId < 0) or (VarNameId >= AstArena.Count) then Exit;
  VarTypeId := FindChildKind(AstArena, VarId, akNamedType);
  Check('var declaration зберігає ім’я та тип',
    (AstArena.Nodes[VarNameId].Kind = akIdentifier) and
    (VarTypeId <> KISTOCHKA_AST_NO_NODE));

  RoutineNameId := AstArena.Nodes[RoutineId].FirstChild;
  if (RoutineNameId < 0) or (RoutineNameId >= AstArena.Count) then Exit;
  ParameterId := FindChildKind(AstArena, RoutineId, akParameter);
  RoutineBodyId := FindChildKind(AstArena, RoutineId, akCompoundStatement);
  Check('routine declaration зберігає ім’я, параметри й тіло',
    (AstArena.Nodes[RoutineNameId].Kind = akIdentifier) and
    (ParameterId <> KISTOCHKA_AST_NO_NODE) and
    (RoutineBodyId <> KISTOCHKA_AST_NO_NODE));
  if ParameterId <> KISTOCHKA_AST_NO_NODE then
  begin
    ParameterNameId := AstArena.Nodes[ParameterId].FirstChild;
    if (ParameterNameId >= 0) and (ParameterNameId < AstArena.Count) then
    begin
      ParameterTypeId := FindChildKind(AstArena, ParameterId, akNamedType);
      Check('parameter зберігає ім’я та тип',
        (AstArena.Nodes[ParameterNameId].Kind = akIdentifier) and
        (ParameterTypeId <> KISTOCHKA_AST_NO_NODE));
    end;
  end;

  FirstStatementId := AstArena.Nodes[CompoundId].FirstChild;
  if (FirstStatementId < 0) or (FirstStatementId >= AstArena.Count) then Exit;
  Check('перше присвоєння має коректний AST-вузол',
    AstArena.Nodes[FirstStatementId].Kind = akAssignment);

  TargetId := AstArena.Nodes[FirstStatementId].FirstChild;
  if (TargetId < 0) or (TargetId >= AstArena.Count) then Exit;
  ValueId := AstArena.Nodes[TargetId].NextSibling;
  if (ValueId < 0) or (ValueId >= AstArena.Count) then Exit;
  Check('присвоєння зберігає ціль і вираз-виклик',
    (AstArena.Nodes[TargetId].Kind = akIdentifier) and
    (AstArena.Nodes[ValueId].Kind = akCallExpression));

  CalleeId := AstArena.Nodes[ValueId].FirstChild;
  if (CalleeId < 0) or (CalleeId >= AstArena.Count) then Exit;
  Check('вузол виклику зберігає callee',
    AstArena.Nodes[CalleeId].Kind = akIdentifier);
  ArgumentOneId := AstArena.Nodes[CalleeId].NextSibling;
  if (ArgumentOneId < 0) or (ArgumentOneId >= AstArena.Count) then Exit;
  ArgumentTwoId := AstArena.Nodes[ArgumentOneId].NextSibling;
  if (ArgumentTwoId < 0) or (ArgumentTwoId >= AstArena.Count) then Exit;
  Check('аргументи виклику 1 і 2 збережено як вузли-літерали',
    (AstArena.Nodes[ArgumentOneId].Kind = akIntegerLiteral) and
    (AstArena.Nodes[ArgumentOneId].Value = 1) and
    (AstArena.Nodes[ArgumentTwoId].Kind = akIntegerLiteral) and
    (AstArena.Nodes[ArgumentTwoId].Value = 2));

  IfId := FindChildKind(AstArena, CompoundId, akIfStatement);
  Check('AST містить if', IfId <> KISTOCHKA_AST_NO_NODE);
  if IfId <> KISTOCHKA_AST_NO_NODE then
  begin
    ConditionId := AstArena.Nodes[IfId].FirstChild;
    Check('умова if є бінарним виразом',
      (ConditionId >= 0) and (ConditionId < AstArena.Count) and
      (AstArena.Nodes[ConditionId].Kind = akBinaryExpression));
  end;
  Check('AST містить while',
    FindChildKind(AstArena, CompoundId, akWhileStatement) <> KISTOCHKA_AST_NO_NODE);
  Check('AST містить repeat/until',
    FindChildKind(AstArena, CompoundId, akRepeatStatement) <> KISTOCHKA_AST_NO_NODE);
  Check('AST містить for',
    FindChildKind(AstArena, CompoundId, akForStatement) <> KISTOCHKA_AST_NO_NODE);

  LoadFixture(BadExpression);
  Check('некоректна програма відхиляється і не лишає часткового AST',
    not ParseSourceWithAst(@Fixture[0], FixtureLength, AstArena, Error));
  RejectedAstWasEmpty := (AstArena.Count = 0) and AstValidate(AstArena);
  Check('після відмови арена чиста й структурно валідна',
    RejectedAstWasEmpty);
end;


begin
  Failures := 0;
  TestAccepted('program grammar, types, routines and statements', GoodProgram);
  TestAccepted('maximum unsigned 64-bit integer', MaxIntegerProgram);
  TestProgramAst;

  TestLexRejected('unsigned 64-bit integer overflow is rejected',
    OverflowInteger, leIntegerOverflow);
  TestLexRejected('empty hexadecimal integer is rejected',
    EmptyHexInteger, leUnexpectedCharacter);

  TestRejected('class is forbidden', BadClass, peForbiddenConstruct);
  TestRejected('exceptions are forbidden', BadException, peForbiddenConstruct);
  TestRejected('managed string is forbidden', BadManagedString, peForbiddenConstruct);
  TestRejected('unit programs are outside the first profile', BadUnit, peForbiddenConstruct);
  TestRejected('uses clauses are outside the first profile', BadUses, peForbiddenConstruct);
  TestRejected('empty const sections are rejected', BadEmptyConst, peExpectedIdentifier);
  TestRejected('empty type sections are rejected', BadEmptyType, peExpectedIdentifier);
  TestRejected('empty var sections are rejected', BadEmptyVar, peExpectedIdentifier);
  TestRejected('arrays are outside the first profile', BadArray, peForbiddenConstruct);
  TestRejected('records are outside the first profile', BadRecord, peForbiddenConstruct);
  TestRejected('enumerations are outside the first profile', BadEnum, peExpectedType);
  TestRejected('pointers are outside the first profile', BadPointer, peExpectedType);
  TestRejected('case statements are outside the first profile', BadCase, peForbiddenConstruct);
  TestRejected('brace compiler directive is rejected', BadDirective, peLexical);
  TestRejected('parenthesized compiler directive is rejected',
    BadParenthesizedDirective, peLexical);
  TestRejected('multi-byte string literal is rejected', BadStringLiteral, peLexical);
  TestRejected('malformed expression is rejected', BadExpression, peUnexpectedToken);
  TestRejected('real division is outside integer-only subset', BadRealDivision,
    peUnexpectedToken);
  TestLocation;
  TestNestingLimit;

  if Failures <> 0 then
  begin
    Write('Kistochka self-test: ');
    Write(Failures);
    WriteLn(' failure(s)');
    Halt(1);
  end;

  WriteLn('Kistochka self-test: all checks passed');
end.
