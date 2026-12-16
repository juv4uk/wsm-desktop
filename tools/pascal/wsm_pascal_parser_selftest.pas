program wsm_pascal_parser_selftest;

{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }

{$mode objfpc}{$H+}

uses
  SysUtils, wsm_pascal_parser;

var
  Checks: LongInt = 0;
  Failures: LongInt = 0;

procedure Check(Condition: Boolean; const Description: AnsiString);
begin
  Inc(Checks);
  if not Condition then
  begin
    Inc(Failures);
    WriteLn('FAIL ', Description);
  end;
end;

procedure ExpectExpression(const Source, Description: AnsiString);
var
  ErrorText: AnsiString;
  ErrorLine, ErrorColumn: SizeInt;
begin
  Check(ParsePascalExpression(Source, ErrorText, ErrorLine, ErrorColumn),
    Description + ': accepted');
  Check(ErrorText = '', Description + ': no error left behind');
end;

procedure RejectExpression(const Source, Description: AnsiString);
var
  ErrorText: AnsiString;
  ErrorLine, ErrorColumn: SizeInt;
begin
  Check(not ParsePascalExpression(Source, ErrorText, ErrorLine, ErrorColumn),
    Description + ': rejected');
  Check(ErrorText <> '', Description + ': useful error is present');
  Check((ErrorLine > 0) and (ErrorColumn > 0),
    Description + ': error location is present');
end;

procedure ExpectBlock(const Source, Description: AnsiString);
var
  ErrorText: AnsiString;
  ErrorLine, ErrorColumn: SizeInt;
begin
  Check(ParsePascalBlock(Source, ErrorText, ErrorLine, ErrorColumn),
    Description + ': accepted');
  Check(ErrorText = '', Description + ': no error left behind');
end;

procedure RejectBlock(const Source, Description: AnsiString);
var
  ErrorText: AnsiString;
  ErrorLine, ErrorColumn: SizeInt;
begin
  Check(not ParsePascalBlock(Source, ErrorText, ErrorLine, ErrorColumn),
    Description + ': rejected');
  Check(ErrorText <> '', Description + ': useful error is present');
  Check((ErrorLine > 0) and (ErrorColumn > 0),
    Description + ': error location is present');
end;

procedure TestExpressions;
begin
  ExpectExpression('a + b * 3 = c shl 1',
    'multiplication and shift precedence');
  ExpectExpression('not ready or count >= 2',
    'boolean and relational operators');
  ExpectExpression('call(a, data[2].field^) + -$10',
    'calls, indexing, field selection and dereference');
  ExpectExpression('(left + right) * (high - low)',
    'parenthesized expressions');
  ExpectExpression('flag and (x <> 0)',
    'nested relation and boolean term');
  ExpectExpression(#39 + 'a' + #39 + #39 + 'b' + #39,
    'string with doubled quote');

  RejectExpression('a[]', 'empty index list');
  RejectExpression('a +', 'missing right operand');
  RejectExpression('f(1, )', 'missing call argument');
  RejectExpression('(a + b', 'missing closing parenthesis');
  RejectExpression('a b', 'trailing identifier');
  RejectExpression('a < b < c', 'chained relation');
  RejectExpression('not', 'missing unary operand');
  RejectExpression('1(2)', 'literal cannot be called');
  RejectExpression('123.field', 'integer literal cannot be selected');
  RejectExpression('true[0]', 'boolean literal cannot be indexed');
  RejectExpression('true.call()', 'boolean literal cannot be called');
  RejectExpression(#39 + 'x' + #39 + '[0]',
    'string literal cannot be indexed');
  RejectExpression('(a)[0]', 'parenthesized expression cannot be indexed');
end;

procedure TestStatements;
begin
  ExpectBlock('begin end', 'empty compound block');
  ExpectBlock('begin x := 1; y := x + 2 end.',
    'assignments and optional final period');
  ExpectBlock('begin if x < 3 then x := x + 1 else x := 0 end',
    'if then else');
  ExpectBlock('begin case n of 0: first; 1, 2: second(n); else other end end',
    'case with multiple labels and else');
  ExpectBlock('begin case key of $1: one; -2: two; otherwise fallback end end',
    'case with hex, signed labels and otherwise');
  ExpectBlock('begin while x <> 0 do x := x - 1 end',
    'while loop');
  ExpectBlock('begin repeat x := x + 1; until x = 4 end',
    'repeat until loop');
  ExpectBlock('begin for i := 0 to 3 do buffer[i] := i end',
    'for to loop');
  ExpectBlock('begin for i := 3 downto 0 do consume(i) end',
    'for downto loop');
  ExpectBlock('begin begin call(a, b); end; ptr^ := value end',
    'nested compound and procedure calls');
  ExpectBlock('begin first; second(); third end',
    'parameterless and explicit procedure calls');

  RejectBlock('begin if x > 0 x := 1 end',
    'missing THEN');
  RejectBlock('begin while x < 2 x := 3 end',
    'missing DO');
  RejectBlock('begin x := 1 y := 2 end',
    'missing statement separator');
  RejectBlock('begin a + b := 2 end',
    'expression cannot be assignment target');
  RejectBlock('begin buffer[] := 1 end',
    'empty index in assignment target');
  RejectBlock('begin x := end',
    'missing assignment expression');
  RejectBlock('begin repeat x := 1; end',
    'repeat must have UNTIL');
  RejectBlock('begin x := 1',
    'missing END');
  RejectBlock('begin x := 1 end extra',
    'trailing token after block');
  RejectBlock('begin case x of end end',
    'case requires at least one arm');
  RejectBlock('begin case x of 1 x := 2 end end',
    'case label requires colon');
  RejectBlock('begin case x of 1: one 2: two end end',
    'case arms require a separator');
end;

procedure TestErrorLocation;
var
  ErrorText: AnsiString;
  ErrorLine, ErrorColumn: SizeInt;
begin
  Check(not ParsePascalBlock('begin' + #10 + '  x := ; end',
    ErrorText, ErrorLine, ErrorColumn), 'malformed second line is rejected');
  Check((ErrorLine = 2) and (ErrorColumn = 8),
    'parser reports exact one-based source location');
end;

begin
  TestExpressions;
  TestStatements;
  TestErrorLocation;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
    Halt(1);
  WriteLn('PASCAL_SUBSET_PARSER_SELFTEST_OK');
end.
