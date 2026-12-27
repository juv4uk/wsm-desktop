{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Поведінкові тести expression parser -> AST. }

program kistochka_expression_selftest;

{$mode fpc}{$H-}{$J-}{$modeswitch result}{$CODEPAGE UTF8}

uses
  kistochka_lexer, kistochka_ast, kistochka_expression_parser;

var
  Arena: TAstArena;
  Root: TAstNodeId;
  Error: TExpressionError;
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

function Parse(Text: PChar): Boolean;
begin
  Result := ParseExpressionAst(Text, TextLength(Text), Arena, Root, Error);
end;

procedure TestPrecedence;
const
  Source: PChar = '1 + 2 * 3';
var
  LeftId, RightId, MulLeftId, MulRightId: TAstNodeId;
begin
  Check('arithmetic expression parses', Parse(Source));
  Check('AST structure is valid', AstValidate(Arena));
  Check('addition is the root operator',
    (Arena.Nodes[Root].Kind = akBinaryExpression) and
    (Arena.Nodes[Root].OperatorCode = Ord(tkPlus)));
  Check('root span covers the full expression',
    (Arena.Nodes[Root].StartOffset = 0) and
    (Arena.Nodes[Root].EndOffset = TextLength(Source)));

  LeftId := Arena.Nodes[Root].FirstChild;
  RightId := Arena.Nodes[LeftId].NextSibling;
  Check('left operand is integer 1',
    (Arena.Nodes[LeftId].Kind = akIntegerLiteral) and
    (Arena.Nodes[LeftId].Value = 1));
  Check('multiplication binds more tightly than addition',
    (Arena.Nodes[RightId].Kind = akBinaryExpression) and
    (Arena.Nodes[RightId].OperatorCode = Ord(tkStar)));

  MulLeftId := Arena.Nodes[RightId].FirstChild;
  MulRightId := Arena.Nodes[MulLeftId].NextSibling;
  Check('multiplication left operand is 2',
    Arena.Nodes[MulLeftId].Value = 2);
  Check('multiplication right operand is 3',
    Arena.Nodes[MulRightId].Value = 3);
end;

procedure TestUnaryPrecedence;
const
  Source: PChar = '-2 * 3 + 4';
var
  MulId, SumRightId, UnaryId, MulRightId, LiteralId: TAstNodeId;
begin
  Check('signed multiplication expression parses', Parse(Source));
  Check('addition remains the outer expression',
    (Arena.Nodes[Root].Kind = akBinaryExpression) and
    (Arena.Nodes[Root].OperatorCode = Ord(tkPlus)));

  MulId := Arena.Nodes[Root].FirstChild;
  SumRightId := Arena.Nodes[MulId].NextSibling;
  Check('left side of addition is multiplication',
    (Arena.Nodes[MulId].Kind = akBinaryExpression) and
    (Arena.Nodes[MulId].OperatorCode = Ord(tkStar)));
  Check('right side of addition is literal 4',
    (Arena.Nodes[SumRightId].Kind = akIntegerLiteral) and
    (Arena.Nodes[SumRightId].Value = 4));

  UnaryId := Arena.Nodes[MulId].FirstChild;
  MulRightId := Arena.Nodes[UnaryId].NextSibling;
  Check('unary minus binds to the first factor',
    (Arena.Nodes[UnaryId].Kind = akUnaryExpression) and
    (Arena.Nodes[UnaryId].OperatorCode = Ord(tkMinus)));
  LiteralId := Arena.Nodes[UnaryId].FirstChild;
  Check('unary operand is literal 2',
    (Arena.Nodes[LiteralId].Kind = akIntegerLiteral) and
    (Arena.Nodes[LiteralId].Value = 2));
  Check('second multiplication operand is literal 3',
    (Arena.Nodes[MulRightId].Kind = akIntegerLiteral) and
    (Arena.Nodes[MulRightId].Value = 3));
  Check('unary-precedence tree is structurally valid',
    AstValidate(Arena));
end;

procedure TestAssociativity;
const
  Source: PChar = '8 - 3 - 1';
var
  LeftId, RightId: TAstNodeId;
begin
  Check('left-associative expression parses', Parse(Source));
  Check('subtraction root is present',
    (Arena.Nodes[Root].Kind = akBinaryExpression) and
    (Arena.Nodes[Root].OperatorCode = Ord(tkMinus)));
  LeftId := Arena.Nodes[Root].FirstChild;
  RightId := Arena.Nodes[LeftId].NextSibling;
  Check('subtraction groups from the left',
    (Arena.Nodes[LeftId].Kind = akBinaryExpression) and
    (Arena.Nodes[LeftId].OperatorCode = Ord(tkMinus)));
  Check('rightmost operand remains 1',
    (Arena.Nodes[RightId].Kind = akIntegerLiteral) and
    (Arena.Nodes[RightId].Value = 1));
end;

procedure TestUnaryAndComparison;
const
  Source: PChar = '-A + not B <= C';
var
  LeftId, RightId, SumLeftId, SumRightId: TAstNodeId;
begin
  Check('unary and relational expression parses', Parse(Source));
  Check('less-or-equal is the root operator',
    Arena.Nodes[Root].OperatorCode = Ord(tkLessEqual));
  LeftId := Arena.Nodes[Root].FirstChild;
  RightId := Arena.Nodes[LeftId].NextSibling;
  Check('comparison right operand is identifier C',
    (Arena.Nodes[RightId].Kind = akIdentifier) and
    (Arena.Nodes[RightId].StartOffset = 14));

  Check('comparison left operand is addition',
    (Arena.Nodes[LeftId].Kind = akBinaryExpression) and
    (Arena.Nodes[LeftId].OperatorCode = Ord(tkPlus)));
  SumLeftId := Arena.Nodes[LeftId].FirstChild;
  SumRightId := Arena.Nodes[SumLeftId].NextSibling;
  Check('unary minus is represented explicitly',
    (Arena.Nodes[SumLeftId].Kind = akUnaryExpression) and
    (Arena.Nodes[SumLeftId].OperatorCode = Ord(tkMinus)));
  Check('not is represented explicitly',
    (Arena.Nodes[SumRightId].Kind = akUnaryExpression) and
    (Arena.Nodes[SumRightId].OperatorCode = Ord(tkNot)));
end;

procedure TestCallsAndDesignators;
const
  Source: PChar = 'pkg.fn(A[0], P^)';
var
  CalleeId, FirstArgId, SecondArgId: TAstNodeId;
begin
  Check('call with field, index and dereference parses', Parse(Source));
  Check('call expression is root',
    Arena.Nodes[Root].Kind = akCallExpression);
  CalleeId := Arena.Nodes[Root].FirstChild;
  FirstArgId := Arena.Nodes[CalleeId].NextSibling;
  SecondArgId := Arena.Nodes[FirstArgId].NextSibling;
  Check('qualified callee is a field expression',
    Arena.Nodes[CalleeId].Kind = akFieldExpression);
  Check('first argument is an index expression',
    Arena.Nodes[FirstArgId].Kind = akIndexExpression);
  Check('second argument is a dereference expression',
    Arena.Nodes[SecondArgId].Kind = akDereferenceExpression);
  Check('nested call tree passes structural validation',
    AstValidate(Arena));
end;

procedure TestParenthesizedSpans;
const
  Source: PChar = '(1 + 2) * 3';
var
  LeftId, RightId: TAstNodeId;
begin
  Check('parenthesized arithmetic parses', Parse(Source));
  Check('multiplication remains the root',
    Arena.Nodes[Root].OperatorCode = Ord(tkStar));
  LeftId := Arena.Nodes[Root].FirstChild;
  RightId := Arena.Nodes[LeftId].NextSibling;
  Check('parenthesized left operand keeps parentheses in its span',
    (Arena.Nodes[LeftId].StartOffset = 0) and
    (Arena.Nodes[LeftId].EndOffset = 7));
  Check('right operand span remains exact',
    (Arena.Nodes[RightId].StartOffset = 10) and
    (Arena.Nodes[RightId].EndOffset = 11));
end;

procedure TestLiteralValues;
const
  Source: PChar = '''Z'' and true';
var
  LeftId, RightId: TAstNodeId;
begin
  Check('character and boolean expression parses', Parse(Source));
  LeftId := Arena.Nodes[Root].FirstChild;
  RightId := Arena.Nodes[LeftId].NextSibling;
  Check('character literal stores its byte value',
    (Arena.Nodes[LeftId].Kind = akCharacterLiteral) and
    (Arena.Nodes[LeftId].Value = Ord('Z')));
  Check('boolean literal stores true as one',
    (Arena.Nodes[RightId].Kind = akBooleanLiteral) and
    (Arena.Nodes[RightId].Value = 1));
end;

procedure TestTypeCasts;
const
  CastSource: PChar = 'LongWord($FF) + QWord(7)';
  BareType: PChar = 'LongWord';
var
  CastId, TypeId, ArgumentId, RightId: TAstNodeId;
begin
  Check('built-in type casts parse', Parse(CastSource));
  Check('type cast is represented as a call expression',
    (Arena.Nodes[Root].Kind = akBinaryExpression) and
    (Arena.Nodes[Root].OperatorCode = Ord(tkPlus)));
  CastId := Arena.Nodes[Root].FirstChild;
  RightId := Arena.Nodes[CastId].NextSibling;
  Check('cast left operand is a call expression',
    Arena.Nodes[CastId].Kind = akCallExpression);
  TypeId := Arena.Nodes[CastId].FirstChild;
  ArgumentId := Arena.Nodes[TypeId].NextSibling;
  Check('cast stores its explicit named type node',
    (Arena.Nodes[TypeId].Kind = akNamedType) and
    (Arena.Nodes[TypeId].OperatorCode = Ord(tkLongWord)));
  Check('cast argument is the exact hexadecimal integer',
    (Arena.Nodes[ArgumentId].Kind = akIntegerLiteral) and
    (Arena.Nodes[ArgumentId].Value = $FF));
  Check('second cast uses QWord type',
    (Arena.Nodes[RightId].Kind = akCallExpression) and
    (Arena.Nodes[Arena.Nodes[RightId].FirstChild].OperatorCode = Ord(tkQWord)));
  Check('type-cast AST passes structural validation',
    AstValidate(Arena));

  Check('bare built-in type is not an expression',
    not Parse(BareType));
  Check('bare built-in type requires parentheses',
    Error.Code = epeUnexpectedToken);
end;

procedure TestNestingLimit;
var
  Source: array[0..321] of Char;
  I: LongInt;
begin
  for I := 0 to 159 do
    Source[I] := '(';
  Source[160] := '1';
  for I := 161 to 320 do
    Source[I] := ')';
  Source[321] := #0;

  Check('more than 128 nested parentheses are rejected',
    not Parse(@Source[0]));
  Check('deep expression reports the nesting diagnostic',
    Error.Code = epeNestingLimit);
end;

procedure TestRefusals;
const
  MissingOperand: PChar = '1 +';
  TrailingInput: PChar = '1 2';
  RealDivision: PChar = '7 / 2';
  BadCharacter: PChar = '?';
begin
  Check('missing operand is rejected',
    not Parse(MissingOperand));
  Check('missing operand reports unexpected token',
    Error.Code = epeUnexpectedToken);

  Check('trailing token is rejected',
    not Parse(TrailingInput));
  Check('trailing token has explicit diagnostic',
    Error.Code = epeTrailingInput);

  { `/` - законний оператор FPC mode; його відмовляє кодогенератор,
    а не розбір (див. compat/codegen/refuse_real_division.pas.txt). }
  Check('real division parses as a term operator', Parse(RealDivision));

  Check('unknown character is rejected',
    not Parse(BadCharacter));
  Check('unknown character reports lexical error',
    (Error.Code = epeLexical) and
    (Error.LexError = leUnexpectedCharacter));
end;

begin
  TestPrecedence;
  TestUnaryPrecedence;
  TestAssociativity;
  TestUnaryAndComparison;
  TestCallsAndDesignators;
  TestParenthesizedSpans;
  TestLiteralValues;
  TestTypeCasts;
  TestRefusals;
  TestNestingLimit;

  if Failures <> 0 then
  begin
    Write('Kistochka expression self-test: ');
    Write(Failures, ' failure(s) of ', Checks);
    WriteLn;
    Halt(1);
  end;

  Write('Kistochka expression self-test: ');
  Write(Checks, ' checks passed');
  WriteLn;
end.
