program wsm_pascal_lexer_selftest;

{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, wsm_pascal_lexer;

const
  MaxSourceBytes = 16 * 1024 * 1024;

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

function ScanSource(const Source: AnsiString;
  out TokenCount: SizeInt; out ErrorText: AnsiString;
  out ErrorLine, ErrorColumn: SizeInt): Boolean;
var
  Lexer: TPascalLexer;
  Token: TPascalToken;
begin
  TokenCount := 0;
  ErrorText := '';
  ErrorLine := 0;
  ErrorColumn := 0;
  InitPascalLexer(Lexer, Source);

  while True do
  begin
    if not NextPascalToken(Lexer, Token) then
    begin
      ErrorText := Lexer.Error;
      ErrorLine := Lexer.ErrorLine;
      ErrorColumn := Lexer.ErrorColumn;
      Exit(False);
    end;
    if Token.Kind = ptEof then
      Break;
    Inc(TokenCount);
  end;

  Result := True;
end;

function HasToken(const Source, Lexeme: AnsiString;
  Kind: TPascalTokenKind): Boolean;
var
  Lexer: TPascalLexer;
  Token: TPascalToken;
begin
  InitPascalLexer(Lexer, Source);
  while NextPascalToken(Lexer, Token) do
  begin
    if (Token.Kind = Kind) and (Token.Lexeme = Lexeme) then
      Exit(True);
    if Token.Kind = ptEof then
      Break;
  end;
  Result := False;
end;

procedure ExpectRejected(const Source, ExpectedError,
  Description: AnsiString);
var
  TokenCount, ErrorLine, ErrorColumn: SizeInt;
  ErrorText: AnsiString;
begin
  Check(not ScanSource(Source, TokenCount, ErrorText,
    ErrorLine, ErrorColumn), Description + ': invalid source rejected');
  Check(Pos(ExpectedError, ErrorText) > 0,
    Description + ': deterministic error reported');
end;

procedure TestBasicSubset;
var
  Source, ErrorText: AnsiString;
  TokenCount, ErrorLine, ErrorColumn: SizeInt;
begin
  Source :=
    'unit Demo;' + #10 +
    'interface' + #10 +
    'type TBytes = array[0..3] of Byte;' + #10 +
    'implementation' + #10 +
    'procedure Fill(var X: Byte);' + #10 +
    'begin X := X + $01; end;' + #10;

  Check(ScanSource(Source, TokenCount, ErrorText,
    ErrorLine, ErrorColumn), 'valid unit scans without errors');
  Check(TokenCount > 25, 'valid unit produces a non-empty token stream');
  Check(HasToken(Source, 'array', ptKeyword), 'array is a keyword');
  Check(HasToken(Source, '..', ptSymbol), 'array range is one symbol');
  Check(HasToken(Source, ':=', ptSymbol), 'assignment is one symbol');
  Check(HasToken(Source, '$01', ptInteger), 'hex integer is preserved');
  Check(HasToken('uNiT Demo;', 'uNiT', ptKeyword),
    'keywords are matched case-insensitively');
end;

procedure TestTriviaAndStrings;
var
  Source: AnsiString;
  TokenCount, ErrorLine, ErrorColumn: SizeInt;
  ErrorText: AnsiString;
begin
  Source :=
    '{ brace comment } (* parenthesis comment *) // line comment' + #10 +
    'const S = ' + #39 + 'a' + #39 + #39 + 'b' + #39 + ';';

  Check(ScanSource(Source, TokenCount, ErrorText,
    ErrorLine, ErrorColumn), 'three comment forms and string scan');
  Check(HasToken(Source, #39 + 'a' + #39 + #39 + 'b' + #39, ptString),
    'doubled quote remains inside one string token');
end;

procedure TestRejectedSyntax;
begin
  ExpectRejected('{' + '$mode objfpc}', 'compiler directives',
    'compiler directive');
  ExpectRejected('(*' + '$mode objfpc*)', 'compiler directives',
    'parenthesis compiler directive');
  ExpectRejected('const X = 1.25;', 'real literals',
    'decimal real literal');
  ExpectRejected('const X = 1e3;', 'real literals',
    'exponent real literal');
  ExpectRejected('const X = $;', 'hex integer requires',
    'empty hexadecimal integer');
  ExpectRejected('const X = $2G;', 'invalid character in hexadecimal',
    'malformed hexadecimal integer');
  ExpectRejected(#39 + 'unfinished', 'unterminated string literal',
    'unterminated string');
  ExpectRejected('(* unfinished', 'unterminated parenthesis comment',
    'unterminated block comment');
  ExpectRejected('{ outer (* inner *) }', 'nested block comments',
    'nested block comment');
  ExpectRejected('const X = ?;', 'character is not in strict subset',
    'unknown punctuation');
  ExpectRejected('const X = ' + #39 + 'a' + #10 + 'b' + #39 + ';',
    'newline in string literal', 'newline in string');
  ExpectRejected('unit ' + AnsiChar($D0) + AnsiChar($A0) + ';',
    'non-ASCII byte outside a string', 'non-ASCII identifier');
end;

procedure TestErrorLocation;
var
  TokenCount, ErrorLine, ErrorColumn: SizeInt;
  ErrorText: AnsiString;
begin
  Check(not ScanSource('unit Demo;' + #10 + '  ?', TokenCount,
    ErrorText, ErrorLine, ErrorColumn),
    'unknown character makes scan fail');
  Check((ErrorLine = 2) and (ErrorColumn = 3),
    'error location is a one-based byte column on the correct line');
end;

function LoadSource(const Path: AnsiString;
  out Source, ErrorText: AnsiString): Boolean;
var
  Stream: TFileStream;
begin
  Result := False;
  Source := '';
  ErrorText := '';
  try
    Stream := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
    try
      if Stream.Size > MaxSourceBytes then
      begin
        ErrorText := 'source exceeds 16 MiB limit';
        Exit(False);
      end;
      SetLength(Source, SizeInt(Stream.Size));
      if Length(Source) > 0 then
        Stream.ReadBuffer(Source[1], Length(Source));
    finally
      Stream.Free;
    end;
    Result := True;
  except
    on E: Exception do
    begin
      ErrorText := E.Message;
      Result := False;
    end;
  end;
end;

procedure RunSelfTests;
begin
  TestBasicSubset;
  TestTriviaAndStrings;
  TestRejectedSyntax;
  TestErrorLocation;

  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
    Halt(1);
  WriteLn('PASCAL_SUBSET_LEXER_SELFTEST_OK');
end;

procedure LexFile(const Path: AnsiString);
var
  Source, ErrorText: AnsiString;
  Lexer: TPascalLexer;
  Token: TPascalToken;
begin
  if not LoadSource(Path, Source, ErrorText) then
  begin
    WriteLn('ERROR: cannot read source: ', ErrorText);
    Halt(2);
  end;

  InitPascalLexer(Lexer, Source);
  while True do
  begin
    if not NextPascalToken(Lexer, Token) then
    begin
      WriteLn('ERROR ', Lexer.ErrorLine, ':', Lexer.ErrorColumn,
        ': ', Lexer.Error);
      Halt(1);
    end;
    if Token.Kind = ptEof then
      Break;
    WriteLn(Token.Line, ':', Token.Column, ' ',
      PascalTokenKindName(Token.Kind), ' ', Token.Lexeme);
  end;
end;

begin
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
    RunSelfTests
  else if ParamCount = 1 then
    LexFile(ParamStr(1))
  else
  begin
    WriteLn('Використання: wsm-pascal-lexer-selftest --selftest');
    WriteLn('        або: wsm-pascal-lexer-selftest FILE.pas');
    Halt(2);
  end;
end.
