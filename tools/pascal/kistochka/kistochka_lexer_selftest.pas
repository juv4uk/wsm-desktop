{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест лексера К╕сточки: меж╕ токен╕в, позиц╕╖ та в╕дмови.
  Лише статична пам'ять ╕ System; без SysUtils та Classes. }

program kistochka_lexer_selftest;

{$mode objfpc}{$H-}{$J-}

uses
  kistochka_lexer;

const
  OperatorSource: PChar =
    '+ - * / = <> < <= > >= := : , ; . .. ( ) [ ] ^ @';
  NumberAndCharacterSource: PChar = '42 $FF ''Q''';
  HexSuffixSource: PChar = '70h 0C0h';
  PositionSource: PChar = 'A' + #13#10 + 'B';
  BadSource: PChar = '?';
  OverflowSource: PChar = '18446744073709551616';
  // Директиви перев╕рок пишу в лапках, а не в дужках: {$...} усередин╕
  // коментаря FPC прочитав би як справжню директиву.
  // Q- ╕ R- гасяться: К╕сточка не ем╕тить н╕ перев╕рок переповнення, н╕
  // перев╕рок д╕апазону, тож вимкнений стан - це р╕вно те, що вона робить.
  QuietChecksSource: PChar = '{$Q-}{$R-}A';
  // Джерела Вишн╕ - байти KOI8-U (RFC 2319). #192=П, #210=Р, #201=И, #207=К,
  // #215=Л; #128 - псевдограф╕ка, не л╕тера. Директиву кодування перев╕ря╓мо
  // як текст: FPC не зна╓ "codepage KOI8U", тож у ф╕кстур╕ ╖╖ тримати не можна.
  Koi8UIdentSource: PChar = #192#210#201#207#215;
  Koi8UMixedSource: PChar = 'A'#192#210;
  Koi8UPseudoSource: PChar = #128;
  Koi8UCodePageSource: PChar = '{$codepage KOI8U}A';
  LoudChecksSource: PChar = '{$Q+}A';
  RangeChecksSource: PChar = '{$R+}A';

  OperatorKinds: array[0..21] of TTokenKind = (
    tkPlus, tkMinus, tkStar, tkSlash, tkEqual, tkNotEqual,
    tkLess, tkLessEqual, tkGreater, tkGreaterEqual, tkAssign,
    tkColon, tkComma, tkSemicolon, tkDot, tkRange,
    tkLParen, tkRParen, tkLBracket, tkRBracket, tkCaret, tkAt
  );

  OperatorOffsets: array[0..21] of LongInt = (
    0, 2, 4, 6, 8, 10, 13, 15, 18, 20, 23,
    26, 28, 30, 32, 34, 37, 39, 41, 43, 45, 47
  );

  OperatorLengths: array[0..21] of LongInt = (
    1, 1, 1, 1, 1, 2, 1, 2, 1, 2, 2,
    1, 1, 1, 1, 2, 1, 1, 1, 1, 1, 1
  );

var
  Checks: LongInt = 0;
  Failures: LongInt = 0;

procedure Check(const Name: PChar; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('PASS: ', Name)
  else
  begin
    WriteLn('FAIL: ', Name);
    Inc(Failures);
  end;
end;

function ExpectToken(var L: TLexer; const Name: PChar;
  Kind: TTokenKind; Offset, TokenLength, Line, Column: LongInt): TToken;
begin
  Result := LexerNext(L);
  Check(Name, (Result.Kind = Kind) and
    (Result.Offset = Offset) and (Result.Length = TokenLength) and
    (Result.Line = Line) and (Result.Column = Column));
  if (Result.Kind <> Kind) or (Result.Offset <> Offset) or
     (Result.Length <> TokenLength) or (Result.Line <> Line) or
     (Result.Column <> Column) then
  begin
    Write('  '#$CF#$DE#$A6#$CB#$D5#$D7#$C1#$CC#$CF#$D3#$D8' kind/offset/length/line/column = ');
    Write(Ord(Kind), '/', Offset, '/', TokenLength, '/', Line, '/', Column);
    Write('; '#$CF#$D4#$D2#$C9#$CD#$C1#$CE#$CF' ');
    Write(Ord(Result.Kind), '/', Result.Offset, '/', Result.Length, '/',
      Result.Line, '/', Result.Column);
    WriteLn;
  end;
end;

procedure TestOperators;
var
  L: TLexer;
  Token: TToken;
  I: LongInt;
begin
  LexerInit(L, OperatorSource, 48);
  for I := Low(OperatorKinds) to High(OperatorKinds) do
    Token := ExpectToken(L, #$CF#$D0#$C5#$D2#$C1#$D4#$CF#$D2' '#$CD#$C1#$A4' '#$D0#$D2#$C1#$D7#$C9#$CC#$D8#$CE#$C9#$CA' '#$D4#$C9#$D0' '#$A6' '#$C4#$CF#$D7#$D6#$C9#$CE#$D5'',
      OperatorKinds[I], OperatorOffsets[I], OperatorLengths[I], 1,
      OperatorOffsets[I] + 1);
  Token := ExpectToken(L, #$D0#$A6#$D3#$CC#$D1' '#$CF#$D0#$C5#$D2#$C1#$D4#$CF#$D2#$A6#$D7' '#$CE#$C1#$D3#$D4#$C1#$A4' EOF',
    tkEof, 48, 0, 1, 49);
end;

procedure TestNumbersAndCharacter;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, NumberAndCharacterSource, 10);

  Token := ExpectToken(L, #$C4#$C5#$D3#$D1#$D4#$CB#$CF#$D7#$C5' '#$C3#$A6#$CC#$C5'', tkInteger, 0, 2, 1, 1);
  Check(#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$C4#$C5#$D3#$D1#$D4#$CB#$CF#$D7#$CF#$C7#$CF' '#$DE#$C9#$D3#$CC#$C1' = 42', Token.NumberValue = 42);

  Token := ExpectToken(L, #$DB#$A6#$D3#$D4#$CE#$C1#$C4#$C3#$D1#$D4#$CB#$CF#$D7#$C5' '#$C3#$A6#$CC#$C5'', tkInteger, 3, 3, 1, 4);
  Check(#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' $FF = 255', Token.NumberValue = 255);

  Token := ExpectToken(L, #$CF#$C4#$CE#$CF#$C2#$C1#$CA#$D4#$CF#$D7#$C9#$CA' '#$D3#$C9#$CD#$D7#$CF#$CC#$D8#$CE#$C9#$CA' '#$CC#$A6#$D4#$C5#$D2#$C1#$CC'',
    tkCharacter, 7, 3, 1, 8);
  Check(#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$D3#$C9#$CD#$D7#$CF#$CC#$D5' Q', Token.NumberValue = Ord('Q'));

  Token := ExpectToken(L, #$D0#$A6#$D3#$CC#$D1' '#$DE#$C9#$D3#$CC#$C1' '#$CA' '#$D3#$C9#$CD#$D7#$CF#$CC#$D5' '#$CE#$C1#$D3#$D4#$C1#$A4' EOF',
    tkEof, 10, 0, 1, 11);
end;

procedure TestHexSuffix;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, HexSuffixSource, 8);
  Token := ExpectToken(L, 'hex suffix literal 70h', tkInteger, 0, 3, 1, 1);
  Check('70h is hexadecimal 112', Token.NumberValue = 112);
  Token := ExpectToken(L, 'hex suffix literal 0C0h', tkInteger, 4, 4, 1, 5);
  Check('0C0h is hexadecimal 192', Token.NumberValue = 192);
  Token := ExpectToken(L, 'EOF after suffix hexadecimal literals', tkEof, 8, 0, 1, 9);
end;

procedure TestPositions;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, PositionSource, 4);
  Token := ExpectToken(L, #$D0#$C5#$D2#$DB#$C9#$CA' '#$D2#$D1#$C4#$CF#$CB'', tkIdentifier, 0, 1, 1, 1);
  Token := ExpectToken(L, 'CRLF '#$DA#$C2#$A6#$CC#$D8#$DB#$D5#$A4' '#$CE#$CF#$CD#$C5#$D2' '#$D2#$D1#$C4#$CB#$C1' '#$CF#$C4#$C9#$CE' '#$D2#$C1#$DA'',
    tkIdentifier, 3, 1, 2, 1);
  Token := ExpectToken(L, 'EOF '#$D0#$A6#$D3#$CC#$D1' CRLF',
    tkEof, 4, 0, 2, 2);
end;

procedure TestInvalidInput;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, BadSource, 1);
  Token := LexerNext(L);
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$D3#$C9#$CD#$D7#$CF#$CC' '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    (Token.Kind = tkInvalid) and (L.Error = leUnexpectedCharacter) and
    (L.ErrorOffset = 0) and (L.ErrorLine = 1) and (L.ErrorColumn = 1));

  LexerInit(L, OverflowSource, 20);
  Token := LexerNext(L);
  Check(#$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C5#$CE#$CE#$D1' QWord '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    (Token.Kind = tkInvalid) and (L.Error = leIntegerOverflow));
end;

procedure TestDirectives;
var
  L: TLexer;
  Token: TToken;
begin
  { Вимкнен╕ перев╕рки - no-op, ╕дентиф╕катор за ними чита╓ться дал╕. }
  LexerInit(L, QuietChecksSource, 11);
  Token := LexerNext(L);
  Check('{$Q-}{$R-} '#$C7#$C1#$D3#$D1#$D4#$D8#$D3#$D1', '#$A6#$CD''''#$D1' '#$C4#$C1#$CC#$A6' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1'',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (Token.Offset = 10) and (Token.Length = 1));

  { Ув╕мкнен╕ перев╕рки К╕сточка не вм╕╓ - в╕дмова, а не тиха губка. }
  LexerInit(L, LoudChecksSource, 6);
  Token := LexerNext(L);
  Check('{$Q+} '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, RangeChecksSource, 6);
  Token := LexerNext(L);
  Check('{$R+} '#$D7#$A6#$C4#$C8#$C9#$CC#$D1#$A4#$D4#$D8#$D3#$D1'',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));
end;

{ Л╕тери KOI8-U в ╕менах: байти $A3..$FF, кр╕м псевдограф╕ки $80..$9F.
  Наб╕р зв╕рено з кодеком koi8_u (Python), який сл╕ду╓ RFC 2319. }
procedure TestKoi8UIdentifiers;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, Koi8UIdentSource, 5);
  Token := LexerNext(L);
  Check(#$CB#$C9#$D2#$C9#$CC#$C9#$C3#$D1' KOI8-U '#$D7' '#$A6#$CD#$C5#$CE#$A6': '#$C3#$A6#$CC#$C5' '#$A6#$CD''''#$D1' '#$CF#$C4#$CE#$C9#$CD' '#$D4#$CF#$CB#$C5#$CE#$CF#$CD'',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (Token.Offset = 0) and (Token.Length = 5));

  LexerInit(L, Koi8UMixedSource, 3);
  Token := LexerNext(L);
  Check(#$CC#$C1#$D4#$C9#$CE#$C9#$C3#$D1' '#$CA' '#$CB#$C9#$D2#$C9#$CC#$C9#$C3#$D1' KOI8-U '#$D7' '#$CF#$C4#$CE#$CF#$CD#$D5' '#$A6#$CD#$C5#$CE#$A6'',
    (Token.Kind = tkIdentifier) and (Token.Offset = 0) and
    (Token.Length = 3));

  LexerInit(L, Koi8UPseudoSource, 1);
  Token := LexerNext(L);
  Check(#$D0#$D3#$C5#$D7#$C4#$CF#$C7#$D2#$C1#$C6#$A6#$CB#$C1' KOI8-U ($80) '#$CE#$C5' '#$D0#$CF#$DE#$C9#$CE#$C1#$A4' '#$A6#$CD''''#$D1'',
    (Token.Kind = tkInvalid) and (L.Error = leUnexpectedCharacter));

  LexerInit(L, Koi8UCodePageSource, 18);
  Token := LexerNext(L);
  Check('{$codepage KOI8U} '#$C7#$C1#$D3#$C9#$D4#$D8#$D3#$D1', '#$A6#$CD''''#$D1' '#$C4#$C1#$CC#$A6' '#$DE#$C9#$D4#$C1#$A4#$D4#$D8#$D3#$D1'',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (Token.Offset = 17) and (Token.Length = 1));
end;

{ Рядковий л╕терал - байти KOI8-U, а не текст у якомусь кодуванн╕.

  К╕сточка чита╓ джерело як байти: 0x80..0xFF усередин╕ лапок не проходять
  жодно╖ перев╕рки UTF-8 ╕ не перекодовуються. Перев╕ря╓мо саме це: токен
  покрива╓ р╕вно введен╕ байти, а буфер джерела п╕сля розбору побайтово
  той самий. }
procedure TestKoi8uLiteralBytes;
var
  L: TLexer;
  Token: TToken;
  Src: array[0..255] of Char;
  Before: array[0..255] of Char;
  I, Total: LongInt;
  Same: Boolean;
begin
  { Лапка, ус╕ 128 старших байт╕в, лапка. }
  Src[0] := #39;
  for I := 0 to 127 do
    Src[I + 1] := Char(Byte($80 + I));
  Src[129] := #39;
  Total := 130;
  for I := 0 to Total - 1 do
    Before[I] := Src[I];

  LexerInit(L, @Src[0], Total);
  Token := LexerNext(L);
  Check(#$CC#$A6#$D4#$C5#$D2#$C1#$CC' '#$DA' '#$D5#$D3#$A6#$CD#$C1' '#$C2#$C1#$CA#$D4#$C1#$CD#$C9' 0x80..0xFF - '#$CF#$C4#$C9#$CE' '#$D4#$CF#$CB#$C5#$CE' tkString',
    (Token.Kind = tkString) and (Token.Offset = 0) and
    (Token.Length = Total) and (L.Error = leNone));

  Same := True;
  for I := 0 to Total - 1 do
    if Src[I] <> Before[I] then
      Same := False;
  Check(#$C2#$C1#$CA#$D4#$C9' '#$CC#$A6#$D4#$C5#$D2#$C1#$CC#$C1' 0x80..0xFF '#$CE#$C5' '#$D0#$C5#$D2#$C5#$CB#$CF#$C4#$CF#$D7#$C1#$CE#$CF'', Same);

  { Укра╖нське слово в KOI8-U: "Прив╕т" = F0 D2 C9 D7 A6 D4. }
  Src[0] := #39;
  Src[1] := Char(Byte($F0));
  Src[2] := Char(Byte($D2));
  Src[3] := Char(Byte($C9));
  Src[4] := Char(Byte($D7));
  Src[5] := Char(Byte($A6));
  Src[6] := Char(Byte($D4));
  Src[7] := #39;
  for I := 0 to 7 do
    Before[I] := Src[I];

  LexerInit(L, @Src[0], 8);
  Token := LexerNext(L);
  Check('"'#$F0#$D2#$C9#$D7#$A6#$D4'" '#$D5' KOI8-U - '#$CC#$A6#$D4#$C5#$D2#$C1#$CC' '#$C4#$CF#$D7#$D6#$C9#$CE#$CF#$C0' 8 '#$C2#$C1#$CA#$D4#$A6#$D7'',
    (Token.Kind = tkString) and (Token.Offset = 0) and
    (Token.Length = 8) and (L.Error = leNone));

  Same := True;
  for I := 0 to 7 do
    if Src[I] <> Before[I] then
      Same := False;
  Check('"'#$F0#$D2#$C9#$D7#$A6#$D4'" '#$D5' KOI8-U '#$CC#$C9#$DB#$C1#$A4#$D4#$D8#$D3#$D1' '#$D4#$C9#$CD#$C9' '#$D3#$C1#$CD#$C9#$CD#$C9' '#$C2#$C1#$CA#$D4#$C1#$CD#$C9'', Same);

  { Байт 0xA6 (╕) не ста╓ парою байт╕в UTF-8 ╕ не в╕дхиля╓ться. }
  Check(#$C2#$C1#$CA#$D4' 0xA6 '#$CE#$C5' '#$D0#$CF#$C4#$D7#$CF#$A4#$CE#$CF'', Src[5] = Char(Byte($A6)));
end;

begin
  TestOperators;
  TestNumbersAndCharacter;
  TestHexSuffix;
  TestPositions;
  TestInvalidInput;
  TestDirectives;
  TestKoi8UIdentifiers;
  TestKoi8uLiteralBytes;

  if Failures <> 0 then
  begin
    Write('Kistochka lexer self-test: ');
    Write(Failures);
    WriteLn(' failure(s) of ', Checks);
    Halt(1);
  end;

  Write('Kistochka lexer self-test: ');
  Write(Checks);
  WriteLn(' checks passed');
end.
