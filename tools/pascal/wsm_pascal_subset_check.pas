{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 VOLNOSTI authors }
{ Регресійні перевірки лексера та граматики Pascal Core. }
program wsm_pascal_subset_check;

{$mode objfpc}{$H+}

uses
  SysUtils, vp_lexer, vp_parser;

const
  SrcBasic: PChar = 'program P; begin x := 1 + 2 * 3 end.';
  SrcControl: PChar =
    'program P; var i: U8; begin ' +
    'i := 0; for i := 1 to 10 do if i mod 2 = 0 then i := i + 1; ' +
    'while i > 0 do i := i - 1; repeat i := i + 1 until i >= 10; ' +
    'case i of 1: i := 2; 2, 3: i := 4; else i := 0 end end.';
  SrcDeclarations: PChar =
    'program P; const Max = 15; ' +
    'type U8 = byte; TMode = (low, mid, high); ' +
    'TCell = record row: U8; col: U8; end; ' +
    'TBuf = array[0..Max] of U8; PCell = ^TCell; ' +
    'var buf: TBuf; cell: PCell; mode: TMode; ' +
    'procedure Bump(var x: U8); begin x := x + 1 end; ' +
    'function Next(x: U8): U8; begin Next := x + 1 end; ' +
    'begin buf[0] := Next(1); cell^.row := buf[0]; Bump(cell^.col) end.';
  SrcComments: PChar =
    'program P; { header } var c: char; begin ' +
    'c := ''a''''b''; // line comment' + #10 +
    '(* block comment *) c := ''z'' end.';
  SrcBits: PChar =
    'PROGRAM P; BEGIN x := NOT mask AND (mask SHL 2) XOR 1 OR 3 END.';
  SrcPointerOps: PChar =
    'program P; type PByte = ^byte; var p: PByte; b: byte; ' +
    'begin p := @b; b := p^ end.';
  SrcBadExpr: PChar = 'program P; begin x := ; end.';
  SrcBadIf: PChar = 'program P; begin if a thenx := 1 end.';
  SrcTrailing: PChar = 'program P; begin x := 1 end. garbage';
  SrcMissingSeparator: PChar = 'program P; begin x := 1 y := 2 end.';
  SrcBadString: PChar = 'program P; begin c := ''open end.';
  SrcBadComment: PChar = 'program P; begin x := 1 { never closed';
  SrcDirective: PChar = 'program P; {$mode delphi} begin end.';
  SrcClass: PChar = 'program P; type T = class end; begin end.';
  SrcDynamicArray: PChar = 'program P; type T = array of byte; begin end.';
  SrcManagedString: PChar = 'program P; type T = string; begin end.';
  SrcPointerManaged: PChar = 'program P; type PText = ^string; begin end.';

var
  Failures: LongInt;

procedure Check(const Name: PChar; Passed: Boolean);
begin
  if Passed then
    WriteLn(Name, ': PASS')
  else
  begin
    Inc(Failures);
    WriteLn(Name, ': FAIL');
  end;
end;

procedure RunParse(const Name, Source: PChar; WantOk: Boolean);
var
  P: TParser;
  Actual: Boolean;
begin
  ParseInit(P, Source, StrLen(Source));
  Actual := ParseProgram(P);
  if Actual = WantOk then
    Check(Name, True)
  else
  begin
    Write(Name, ': expected=', Ord(WantOk), ' actual=', Ord(Actual));
    if P.Failed then
      Write(' offset=', P.ErrorAt, ' token=', KindName(P.ErrorKind));
    WriteLn;
    Check(Name, False);
  end;
end;

procedure TestHexLiteral;
var
  S: TScanner;
  T: TToken;
begin
  ScanInit(S, PChar('$FF'), 3);
  T := ScanNext(S);
  Check('hex $FF', (T.Kind = tkNumber) and (T.Value = 255) and (T.Len = 3));
end;

procedure TestRangeAndCaret;
var
  S: TScanner;
  T: TToken;
begin
  ScanInit(S, PChar('..^'), 3);
  T := ScanNext(S);
  Check('array range token', T.Kind = tkRange);
  T := ScanNext(S);
  Check('pointer dereference token', T.Kind = tkCaret);
end;

procedure TestDecimalOverflow;
var
  S: TScanner;
  T: TToken;
  Source: PChar;
begin
  Source := PChar('9223372036854775808');
  ScanInit(S, Source, StrLen(Source));
  T := ScanNext(S);
  Check('reject decimal Int64 overflow', T.Kind = tkBad);
end;

procedure TestIntegerOverflow;
var
  S: TScanner;
  T: TToken;
  Source: PChar;
begin
  Source := PChar('$8000000000000000');
  ScanInit(S, Source, StrLen(Source));
  T := ScanNext(S);
  Check('reject Int64 overflow', T.Kind = tkBad);
end;

begin
  Failures := 0;

  TestHexLiteral;
  TestRangeAndCaret;
  TestIntegerOverflow;
  TestDecimalOverflow;

  RunParse('arithmetic precedence', SrcBasic, True);
  RunParse('if/while/for/repeat/case', SrcControl, True);
  RunParse('const/type/enum/record/array/pointer/procedure/function',
    SrcDeclarations, True);
  RunParse('comments and doubled quote', SrcComments, True);
  RunParse('case-insensitive keywords and bit operators', SrcBits, True);
  RunParse('address-of and pointer dereference', SrcPointerOps, True);

  RunParse('reject incomplete expression', SrcBadExpr, False);
  RunParse('reject malformed if', SrcBadIf, False);
  RunParse('reject text after final dot', SrcTrailing, False);
  RunParse('require statement separator', SrcMissingSeparator, False);
  RunParse('reject unterminated string', SrcBadString, False);
  RunParse('reject unterminated comment', SrcBadComment, False);
  RunParse('reject compiler directives', SrcDirective, False);
  RunParse('reject class type', SrcClass, False);
  RunParse('reject dynamic array', SrcDynamicArray, False);
  RunParse('reject managed string type', SrcManagedString, False);
  RunParse('reject pointer to managed string', SrcPointerManaged, False);

  WriteLn('vp_subset_failures=', Failures);
  if Failures <> 0 then
    Halt(1);
  WriteLn('vp_subset: all checks passed');
end.
