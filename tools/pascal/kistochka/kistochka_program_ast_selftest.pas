{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ End-to-end program parser -> AST regression tests. }

program kistochka_program_ast_selftest;

{$mode objfpc}{$H-}{$J-}

uses
  kistochka_ast, kistochka_parser;

const
  SourceText: PChar =
    'program Demo;' + #10 +
    'const StartValue = 19;' + #10 +
    'type TCount = LongInt;' + #10 +
    'var LeftValue: TCount;' + #10 +
    'function Add(A, B: LongInt): LongInt;' + #10 +
    'begin' + #10 +
    '  Add := A + B;' + #10 +
    'end;' + #10 +
    'begin' + #10 +
    '  LeftValue := Add(StartValue, 23);' + #10 +
    '  if LeftValue > 0 then' + #10 +
    '    LeftValue := LeftValue - 1;' + #10 +
    '  for LeftValue := 0 to 2 do' + #10 +
    '    LeftValue := LeftValue + 1;' + #10 +
    '  while LeftValue > 0 do' + #10 +
    '    LeftValue := LeftValue - 1;' + #10 +
    '  repeat' + #10 +
    '    LeftValue := LeftValue + 1;' + #10 +
    '  until LeftValue > 3;' + #10 +
    'end.';

var
  Arena: TAstArena;
  RootId: TAstNodeId;
  Error: TParseError;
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

function CountKind(Kind: TAstNodeKind): LongInt;
var
  I: LongInt;
begin
  Result := 0;
  for I := 0 to Arena.Count - 1 do
    if Arena.Nodes[I].Kind = Kind then
      Inc(Result);
end;

function ParentSpansContainChildren: Boolean;
var
  I, ParentId: LongInt;
begin
  Result := False;
  for I := 0 to Arena.Count - 1 do
  begin
    ParentId := Arena.Nodes[I].Parent;
    if ParentId <> KISTOCHKA_AST_NO_NODE then
      if (Arena.Nodes[ParentId].StartOffset > Arena.Nodes[I].StartOffset) or
         (Arena.Nodes[ParentId].EndOffset < Arena.Nodes[I].EndOffset) then
        Exit;
  end;
  Result := True;
end;

procedure TestProgramTree;
var
  Ok: Boolean;
begin
  Ok := ParseSourceWithAst(SourceText, TextLength(SourceText),
    Arena, RootId, Error);
  Check('program parser builds a complete AST', Ok);
  Check('root is a program node',
    (RootId >= 0) and (RootId < Arena.Count) and
    (Arena.Nodes[RootId].Kind = akProgram));
  Check('program source span covers the complete source',
    (Arena.Nodes[RootId].StartOffset = 0) and
    (Arena.Nodes[RootId].EndOffset = TextLength(SourceText)));
  Check('program AST passes structural validation', AstValidate(Arena));
  Check('every parent source span contains its children',
    ParentSpansContainChildren);

  Check('constant section and declaration are represented',
    (CountKind(akConstSection) = 1) and
    (CountKind(akConstDeclaration) = 1));
  Check('type alias, variable section and declaration are represented',
    (CountKind(akTypeSection) = 1) and
    (CountKind(akTypeDeclaration) = 1) and
    (CountKind(akVarSection) = 1) and
    (CountKind(akVariableDeclaration) = 1));
  Check('routine and parameter group are represented',
    (CountKind(akRoutineDeclaration) = 1) and
    (CountKind(akParameter) = 1));
  Check('routine and main compound statements are represented',
    CountKind(akCompoundStatement) = 2);
  Check('assignments and control-flow statements are represented',
    (CountKind(akAssignment) = 6) and
    (CountKind(akIfStatement) = 1) and
    (CountKind(akForStatement) = 1) and
    (CountKind(akWhileStatement) = 1) and
    (CountKind(akRepeatStatement) = 1));
  Check('expression parser is integrated into program AST',
    (CountKind(akBinaryExpression) = 8) and
    (CountKind(akCallExpression) = 1) and
    (CountKind(akIntegerLiteral) = 11));
  Check('type names are represented as AST leaves',
    CountKind(akNamedType) = 4);
end;

procedure TestUnsupportedExpressionIsRejected;
const
  BadDesignator: PChar =
    'program Bad; var Value: LongInt; begin Value := Item.Field; end.';
var
  BadArena: TAstArena;
  BadRoot: TAstNodeId;
begin
  Check('field designator outside the profile is rejected',
    not ParseSourceWithAst(BadDesignator,
      TextLength(BadDesignator), BadArena, BadRoot, Error));
  Check('failed parse discards its partial AST',
    (BadRoot = KISTOCHKA_AST_NO_NODE) and
    (BadArena.Count = 0) and AstValidate(BadArena));
  Check('unsupported expression has an explicit refusal',
    Error.Code = peForbiddenConstruct);
end;

begin
  TestProgramTree;
  TestUnsupportedExpressionIsRejected;

  if Failures <> 0 then
  begin
    Write('Kistochka program AST self-test: ');
    Write(Failures, ' failure(s) of ', Checks);
    WriteLn;
    Halt(1);
  end;

  Write('Kistochka program AST self-test: ');
  Write(Checks, ' checks passed');
  WriteLn;
end.
