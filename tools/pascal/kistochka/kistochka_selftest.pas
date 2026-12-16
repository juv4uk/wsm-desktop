{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Поведінковий корпус першої Кісточки: прийняті й відхилені програми. }

program kistochka_selftest;

{$mode objfpc}{$H-}{$J-}

uses
  kistochka_parser;

const
  MaxFixtureBytes = 16384;

  GoodProgram: PChar =
    'program Arithmetic;' + #10 +
    '(* outer comment (* nested comment *) still outer *)' + #10 +
    'const MaxCount = 16; Mask = $FF; Marker = ''A'';' + #10 +
    'var Count: LongInt; Enabled: Boolean; Letter: Char;' + #10 +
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

begin
  Failures := 0;
  TestAccepted('program grammar, types, routines and statements', GoodProgram);
  TestAccepted('maximum unsigned 64-bit integer', MaxIntegerProgram);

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
