{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест лексера Кісточки: межі токенів, позиції та відмови.
  Лише статична пам'ять і System; без SysUtils та Classes. }

program kistochka_lexer_selftest;

{$mode fpc}{$H-}{$J-}{$CODEPAGE UTF8}

uses
  kistochka_lexer;

const
  OperatorSource: PChar =
    '+ - * / = <> < <= > >= := : , ; . .. ( ) [ ] ^ @';
  NumberAndCharacterSource: PChar = '42 $FF ''Q''';
  HexSuffixSource: PChar = '70h 0C0h';
  { Дійсні літерали, h-суфікс і діапазон поруч: `1E9h` - ціле
    шістнадцяткове, `0..7` - ціле й tkRange, не дійсне. }
  RealLiteralSource: PChar = '0.3 1E9 1.6e-3 1E9h 0..7';
  PositionSource: PChar = 'A' + #13#10 + 'B';
  BadSource: PChar = '?';
  OverflowSource: PChar = '18446744073709551616';
  // Директиви перевірок пишу в лапках, а не в дужках: {$...} усередині
  // коментаря FPC прочитав би як справжню директиву.
  // Q- і R- гасяться: Кісточка не емітить ні перевірок переповнення, ні
  // перевірок діапазону, тож вимкнений стан - це рівно те, що вона робить.
  QuietChecksSource: PChar = '{$Q-}{$R-}A';
  AdvancedRecordsSwitchSource: PChar = '{$mode fpc}{
  OutModeSwitchSource: PChar = '{$mode fpc}{
  ResultModeSwitchSource: PChar = '{$mode fpc}{
  FpcOutIdentifierSource: PChar = '{$mode fpc}(out Name: LongInt)';
  ObjFpcOutModifierSource: PChar = '{$mode objfpc}(out Name: LongInt)';
  // Імена - лише ASCII; з директив кодування приймається тільки UTF8.
  HighByteSource: PChar = #$D0#$9F;
  Utf8CodePageSource: PChar = '{$codepage UTF8}A';
  ForeignCodePageSource: PChar = '{$codepage 1251}A';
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
  ExpectToken := LexerNext(L);
  Check(Name, (ExpectToken.Kind = Kind) and
    (ExpectToken.Offset = Offset) and (ExpectToken.Length = TokenLength) and
    (ExpectToken.Line = Line) and (ExpectToken.Column = Column));
  if (ExpectToken.Kind <> Kind) or (ExpectToken.Offset <> Offset) or
     (ExpectToken.Length <> TokenLength) or (ExpectToken.Line <> Line) or
     (ExpectToken.Column <> Column) then
  begin
    Write('  очікувалось kind/offset/length/line/column = ');
    Write(Ord(Kind), '/', Offset, '/', TokenLength, '/', Line, '/', Column);
    Write('; отримано ');
    Write(Ord(ExpectToken.Kind), '/', ExpectToken.Offset, '/', ExpectToken.Length, '/',
      ExpectToken.Line, '/', ExpectToken.Column);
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
    Token := ExpectToken(L, 'оператор має правильний тип і довжину',
      OperatorKinds[I], OperatorOffsets[I], OperatorLengths[I], 1,
      OperatorOffsets[I] + 1);
  Token := ExpectToken(L, 'після операторів настає EOF',
    tkEof, 48, 0, 1, 49);
end;

procedure TestNumbersAndCharacter;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, NumberAndCharacterSource, 10);

  Token := ExpectToken(L, 'десяткове ціле', tkInteger, 0, 2, 1, 1);
  Check('значення десяткового числа = 42', Token.NumberValue = 42);

  Token := ExpectToken(L, 'шістнадцяткове ціле', tkInteger, 3, 3, 1, 4);
  Check('значення $FF = 255', Token.NumberValue = 255);

  Token := ExpectToken(L, 'однобайтовий символьний літерал',
    tkCharacter, 7, 3, 1, 8);
  Check('значення символу Q', Token.NumberValue = Ord('Q'));

  Token := ExpectToken(L, 'після числа й символу настає EOF',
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

{ Дійсний літерал - окрема лексема tkReal; h-суфікс і `..` лишаються
  тим, чим були: шістнадцятковим цілим і діапазоном. }
procedure TestRealLiterals;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, RealLiteralSource, 24);
  Token := ExpectToken(L, 'дійсне 0.3', tkReal, 0, 3, 1, 1);
  Check('0.3 не має цілого значення', Token.NumberValue = 0);
  Token := ExpectToken(L, 'дійсне 1E9', tkReal, 4, 3, 1, 5);
  Token := ExpectToken(L, 'дійсне 1.6e-3', tkReal, 8, 6, 1, 9);
  Token := ExpectToken(L, '1E9h лишається шістнадцятковим цілим',
    tkInteger, 15, 4, 1, 16);
  Check('1E9h = $1E9', Token.NumberValue = 489);
  Token := ExpectToken(L, '0 у 0..7 лишається цілим', tkInteger, 20, 1, 1, 21);
  Token := ExpectToken(L, '.. у 0..7 лишається діапазоном', tkRange, 21, 2, 1, 22);
  Token := ExpectToken(L, '7 у 0..7 лишається цілим', tkInteger, 23, 1, 1, 24);
  Token := ExpectToken(L, 'після дійсних літералів настає EOF',
    tkEof, 24, 0, 1, 25);
end;

procedure TestPositions;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, PositionSource, 4);
  Token := ExpectToken(L, 'перший рядок', tkIdentifier, 0, 1, 1, 1);
  Token := ExpectToken(L, 'CRLF збільшує номер рядка один раз',
    tkIdentifier, 3, 1, 2, 1);
  Token := ExpectToken(L, 'EOF після CRLF',
    tkEof, 4, 0, 2, 2);
end;

procedure TestInvalidInput;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, BadSource, 1);
  Token := LexerNext(L);
  Check('невідомий символ відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leUnexpectedCharacter) and
    (L.ErrorOffset = 0) and (L.ErrorLine = 1) and (L.ErrorColumn = 1));

  LexerInit(L, OverflowSource, 20);
  Token := LexerNext(L);
  Check('переповнення QWord відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leIntegerOverflow));
end;

procedure TestDirectives;
var
  L: TLexer;
  Token: TToken;
begin
  { Вимкнені перевірки - no-op, ідентифікатор за ними читається далі. }
  LexerInit(L, OutModeSwitchSource, 29);
  Token := LexerNext(L);
  Check('{$modeswitch out} is rejected in the source profile',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, ResultModeSwitchSource, 32);
  Token := LexerNext(L);
  Check('{$modeswitch result} is rejected in the source profile',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, AdvancedRecordsSwitchSource, 41);
  Token := LexerNext(L);
  Check('{$modeswitch advancedrecords} is rejected in the source profile',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, FpcOutIdentifierSource, 30);
  Token := LexerNext(L);
  Token := LexerNext(L);
  Check('у чистому FPC out є звичайним ідентифікатором',
    (Token.Kind = tkIdentifier) and (Token.Offset = 12) and
    (Token.Length = 3) and (L.Error = leNone));

  LexerInit(L, ObjFpcOutModifierSource, 33);
  Token := LexerNext(L);
  Token := LexerNext(L);
  Check('явний ObjFPC зберігає модифікатор out',
    (Token.Kind = tkOut) and (Token.Offset = 15) and
    (Token.Length = 3) and (L.Error = leNone));

  LexerInit(L, QuietChecksSource, 11);
  Token := LexerNext(L);
  Check('{$Q-}{$R-} гасяться, ім''я далі читається',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (Token.Offset = 10) and (Token.Length = 1));

  { Увімкнені перевірки Кісточка не вміє - відмова, а не тиха губка. }
  LexerInit(L, LoudChecksSource, 6);
  Token := LexerNext(L);
  Check('{$Q+} відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, RangeChecksSource, 6);
  Token := LexerNext(L);
  Check('{$R+} відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  { Вимкнені перевірки, які підмножина справді виконує: стос, assert,
    коротке замикання. }
  LexerInit(L, '{$S-}{$C-}{$B-}A', 16);
  Token := LexerNext(L);
  Check('{$S-}{$C-}{$B-} гасяться, ім''я далі читається',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (Token.Offset = 15) and (Token.Length = 1));

  { Unsupported switches must not silently change language semantics:
    $T- changes typed @ semantics; $V- changes var-parameter checks. }
  LexerInit(L, '{$T-}A', 7);
  Token := LexerNext(L);
  Check('{$T-} відхиляється (типізований @)',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, '{$V-}A', 7);
  Token := LexerNext(L);
  Check('{$V-} відхиляється (перевірки var-рядків)',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  { Стеля вирівнювання запису: 1/2/4 приймаються й виставляють стан,
    DEFAULT повертає природне, інше число - відмова. }
  LexerInit(L, '{$PACKRECORDS 1}A', 17);
  Token := LexerNext(L);
  Check('{$PACKRECORDS 1} приймається і ставить стелю 1',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (L.PackRecords = 1) and (Token.Offset = 16) and (Token.Length = 1));

  LexerInit(L, '{$PACKRECORDS 4}{$PACKRECORDS DEFAULT}A', 39);
  Token := LexerNext(L);
  Check('{$PACKRECORDS DEFAULT} повертає природне вирівнювання',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (L.PackRecords = 0) and (Token.Offset = 38));

  LexerInit(L, '{$PACKRECORDS 3}A', 17);
  Token := LexerNext(L);
  Check('{$PACKRECORDS 3} відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));
end;

procedure TestEncoding;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, HighByteSource, 2);
  Token := LexerNext(L);
  Check('байт понад $7F не починає ім''я',
    (Token.Kind = tkInvalid) and (L.Error = leUnexpectedCharacter));

  LexerInit(L, Utf8CodePageSource, 17);
  Token := LexerNext(L);
  Check('{$codepage UTF8} гаситься, ім''я далі читається',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (Token.Offset = 16) and (Token.Length = 1));

  LexerInit(L, ForeignCodePageSource, 17);
  Token := LexerNext(L);
  Check('інша кодова сторінка відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));
end;

{ Рядковий літерал - байти, як у джерелі: 0x80..0xFF усередині лапок не
  перекодовуються. Перевіряємо саме це: токен покриває рівно введені байти, а
  буфер джерела після розбору побайтово той самий. }
procedure TestLiteralBytes;
var
  L: TLexer;
  Token: TToken;
  Src: array[0..255] of Char;
  Before: array[0..255] of Char;
  I, Total: LongInt;
  Same: Boolean;
begin
  { Лапка, усі 128 старших байтів, лапка. }
  Src[0] := #39;
  for I := 0 to 127 do
    Src[I + 1] := Char(Byte($80 + I));
  Src[129] := #39;
  Total := 130;
  for I := 0 to Total - 1 do
    Before[I] := Src[I];

  LexerInit(L, @Src[0], Total);
  Token := LexerNext(L);
  Check('літерал з усіма байтами 0x80..0xFF - один токен tkString',
    (Token.Kind = tkString) and (Token.Offset = 0) and
    (Token.Length = Total) and (L.Error = leNone));

  Same := True;
  for I := 0 to Total - 1 do
    if Src[I] <> Before[I] then
      Same := False;
  Check('байти літерала 0x80..0xFF не перекодовано', Same);

  { "Привіт" у UTF-8: 12 байтів між лапками. }
  Src[0] := #39;
  Src[1] := #$D0; Src[2] := #$9F; Src[3] := #$D1; Src[4] := #$80;
  Src[5] := #$D0; Src[6] := #$B8; Src[7] := #$D0; Src[8] := #$B2;
  Src[9] := #$D1; Src[10] := #$96; Src[11] := #$D1; Src[12] := #$82;
  Src[13] := #39;
  for I := 0 to 13 do
    Before[I] := Src[I];

  LexerInit(L, @Src[0], 14);
  Token := LexerNext(L);
  Check('"Привіт" у UTF-8 - літерал довжиною 14 байтів',
    (Token.Kind = tkString) and (Token.Offset = 0) and
    (Token.Length = 14) and (L.Error = leNone));

  Same := True;
  for I := 0 to 13 do
    if Src[I] <> Before[I] then
      Same := False;
  Check('"Привіт" лишається тими самими байтами', Same);
end;

procedure TestDefines;
const
  IfdefSource: PChar = '{$IFDEF WSM_KERNEL}A{$ELSE}B{$ENDIF}';
  DefineDirectiveSource: PChar =
    '{$DEFINE FROM_SOURCE}{$IFDEF FROM_SOURCE}A{$ELSE}B{$ENDIF}';
  InactiveDefineSource: PChar =
    '{$IFDEF NOPE}{$DEFINE INSIDE}{$ENDIF}{$IFDEF INSIDE}A{$ELSE}B{$ENDIF}';
var
  L: TLexer;
  Token: TToken;
begin
  { Без -d символ не визначений: IFDEF бере ELSE-гілку, як у FPC. }
  LexerResetDefines;
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('без -d IFDEF бере ELSE-гілку',
    (Token.Kind = tkIdentifier) and (Token.Offset = 27) and
    (Token.Length = 1) and (L.Error = leNone));

  { -dWSM_KERNEL робить символ визначеним: IFDEF бере гілку THEN. }
  LexerAddDefine('WSM_KERNEL');
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('-dWSM_KERNEL відкриває THEN-гілку IFDEF',
    (Token.Kind = tkIdentifier) and (Token.Offset = 19) and
    (Token.Length = 1) and (L.Error = leNone));

  { Регістр імені символу не має значення, як у FPC. }
  LexerResetDefines;
  LexerAddDefine('wsm_kernel');
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('ім''я символу порівнюється без урахування регістру',
    (Token.Kind = tkIdentifier) and (Token.Offset = 19));

  { Невідомий символ не визначений навіть після іншого -d. }
  LexerResetDefines;
  LexerAddDefine('SOMETHING_ELSE');
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('інший -d не вмикає WSM_KERNEL',
    (Token.Kind = tkIdentifier) and (Token.Offset = 27));
  LexerResetDefines;

  { Директива DEFINE у джерелі додає символ так само, як -dNAME. }
  LexerInit(L, DefineDirectiveSource, 58);
  Token := LexerNext(L);
  Check('директива DEFINE у джерелі вмикає IFDEF',
    (Token.Kind = tkIdentifier) and (Token.Offset = 41) and
    (Token.Length = 1) and (L.Error = leNone));

  { DEFINE у неактивній гілці IFDEF не виконується. }
  LexerResetDefines;
  LexerInit(L, InactiveDefineSource, 69);
  Token := LexerNext(L);
  Check('DEFINE у неактивній гілці не діє',
    (Token.Kind = tkIdentifier) and (Token.Offset = 60) and
    (Token.Length = 1) and (L.Error = leNone));
  LexerResetDefines;
end;

begin
  TestOperators;
  TestNumbersAndCharacter;
  TestHexSuffix;
  TestRealLiterals;
  TestPositions;
  TestInvalidInput;
  TestDirectives;
  TestEncoding;
  TestLiteralBytes;
  TestDefines;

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
 + 'modeswitch advancedrecords}A';
  OutModeSwitchSource: PChar = '{$mode fpc}{$modeswitch out}A';
  ResultModeSwitchSource: PChar = '{$mode fpc}{$modeswitch result}A';
  FpcOutIdentifierSource: PChar = '{$mode fpc}(out Name: LongInt)';
  ObjFpcOutModifierSource: PChar = '{$mode objfpc}(out Name: LongInt)';
  // Імена - лише ASCII; з директив кодування приймається тільки UTF8.
  HighByteSource: PChar = #$D0#$9F;
  Utf8CodePageSource: PChar = '{$codepage UTF8}A';
  ForeignCodePageSource: PChar = '{$codepage 1251}A';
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
  ExpectToken := LexerNext(L);
  Check(Name, (ExpectToken.Kind = Kind) and
    (ExpectToken.Offset = Offset) and (ExpectToken.Length = TokenLength) and
    (ExpectToken.Line = Line) and (ExpectToken.Column = Column));
  if (ExpectToken.Kind <> Kind) or (ExpectToken.Offset <> Offset) or
     (ExpectToken.Length <> TokenLength) or (ExpectToken.Line <> Line) or
     (ExpectToken.Column <> Column) then
  begin
    Write('  очікувалось kind/offset/length/line/column = ');
    Write(Ord(Kind), '/', Offset, '/', TokenLength, '/', Line, '/', Column);
    Write('; отримано ');
    Write(Ord(ExpectToken.Kind), '/', ExpectToken.Offset, '/', ExpectToken.Length, '/',
      ExpectToken.Line, '/', ExpectToken.Column);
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
    Token := ExpectToken(L, 'оператор має правильний тип і довжину',
      OperatorKinds[I], OperatorOffsets[I], OperatorLengths[I], 1,
      OperatorOffsets[I] + 1);
  Token := ExpectToken(L, 'після операторів настає EOF',
    tkEof, 48, 0, 1, 49);
end;

procedure TestNumbersAndCharacter;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, NumberAndCharacterSource, 10);

  Token := ExpectToken(L, 'десяткове ціле', tkInteger, 0, 2, 1, 1);
  Check('значення десяткового числа = 42', Token.NumberValue = 42);

  Token := ExpectToken(L, 'шістнадцяткове ціле', tkInteger, 3, 3, 1, 4);
  Check('значення $FF = 255', Token.NumberValue = 255);

  Token := ExpectToken(L, 'однобайтовий символьний літерал',
    tkCharacter, 7, 3, 1, 8);
  Check('значення символу Q', Token.NumberValue = Ord('Q'));

  Token := ExpectToken(L, 'після числа й символу настає EOF',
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

{ Дійсний літерал - окрема лексема tkReal; h-суфікс і `..` лишаються
  тим, чим були: шістнадцятковим цілим і діапазоном. }
procedure TestRealLiterals;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, RealLiteralSource, 24);
  Token := ExpectToken(L, 'дійсне 0.3', tkReal, 0, 3, 1, 1);
  Check('0.3 не має цілого значення', Token.NumberValue = 0);
  Token := ExpectToken(L, 'дійсне 1E9', tkReal, 4, 3, 1, 5);
  Token := ExpectToken(L, 'дійсне 1.6e-3', tkReal, 8, 6, 1, 9);
  Token := ExpectToken(L, '1E9h лишається шістнадцятковим цілим',
    tkInteger, 15, 4, 1, 16);
  Check('1E9h = $1E9', Token.NumberValue = 489);
  Token := ExpectToken(L, '0 у 0..7 лишається цілим', tkInteger, 20, 1, 1, 21);
  Token := ExpectToken(L, '.. у 0..7 лишається діапазоном', tkRange, 21, 2, 1, 22);
  Token := ExpectToken(L, '7 у 0..7 лишається цілим', tkInteger, 23, 1, 1, 24);
  Token := ExpectToken(L, 'після дійсних літералів настає EOF',
    tkEof, 24, 0, 1, 25);
end;

procedure TestPositions;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, PositionSource, 4);
  Token := ExpectToken(L, 'перший рядок', tkIdentifier, 0, 1, 1, 1);
  Token := ExpectToken(L, 'CRLF збільшує номер рядка один раз',
    tkIdentifier, 3, 1, 2, 1);
  Token := ExpectToken(L, 'EOF після CRLF',
    tkEof, 4, 0, 2, 2);
end;

procedure TestInvalidInput;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, BadSource, 1);
  Token := LexerNext(L);
  Check('невідомий символ відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leUnexpectedCharacter) and
    (L.ErrorOffset = 0) and (L.ErrorLine = 1) and (L.ErrorColumn = 1));

  LexerInit(L, OverflowSource, 20);
  Token := LexerNext(L);
  Check('переповнення QWord відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leIntegerOverflow));
end;

procedure TestDirectives;
var
  L: TLexer;
  Token: TToken;
begin
  { Вимкнені перевірки - no-op, ідентифікатор за ними читається далі. }
  LexerInit(L, OutModeSwitchSource, 29);
  Token := LexerNext(L);
  Check('{$modeswitch out} is rejected in the source profile',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, ResultModeSwitchSource, 32);
  Token := LexerNext(L);
  Check('{$modeswitch result} is rejected in the source profile',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, AdvancedRecordsSwitchSource, 41);
  Token := LexerNext(L);
  Check('{$modeswitch advancedrecords} is rejected in the source profile',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, FpcOutIdentifierSource, 30);
  Token := LexerNext(L);
  Token := LexerNext(L);
  Check('у чистому FPC out є звичайним ідентифікатором',
    (Token.Kind = tkIdentifier) and (Token.Offset = 12) and
    (Token.Length = 3) and (L.Error = leNone));

  LexerInit(L, ObjFpcOutModifierSource, 33);
  Token := LexerNext(L);
  Token := LexerNext(L);
  Check('явний ObjFPC зберігає модифікатор out',
    (Token.Kind = tkOut) and (Token.Offset = 15) and
    (Token.Length = 3) and (L.Error = leNone));

  LexerInit(L, QuietChecksSource, 11);
  Token := LexerNext(L);
  Check('{$Q-}{$R-} гасяться, ім''я далі читається',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (Token.Offset = 10) and (Token.Length = 1));

  { Увімкнені перевірки Кісточка не вміє - відмова, а не тиха губка. }
  LexerInit(L, LoudChecksSource, 6);
  Token := LexerNext(L);
  Check('{$Q+} відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, RangeChecksSource, 6);
  Token := LexerNext(L);
  Check('{$R+} відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  { Вимкнені перевірки, які підмножина справді виконує: стос, assert,
    коротке замикання. }
  LexerInit(L, '{$S-}{$C-}{$B-}A', 16);
  Token := LexerNext(L);
  Check('{$S-}{$C-}{$B-} гасяться, ім''я далі читається',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (Token.Offset = 15) and (Token.Length = 1));

  { Unsupported switches must not silently change language semantics:
    $T- changes typed @ semantics; $V- changes var-parameter checks. }
  LexerInit(L, '{$T-}A', 7);
  Token := LexerNext(L);
  Check('{$T-} відхиляється (типізований @)',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, '{$V-}A', 7);
  Token := LexerNext(L);
  Check('{$V-} відхиляється (перевірки var-рядків)',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  { Стеля вирівнювання запису: 1/2/4 приймаються й виставляють стан,
    DEFAULT повертає природне, інше число - відмова. }
  LexerInit(L, '{$PACKRECORDS 1}A', 17);
  Token := LexerNext(L);
  Check('{$PACKRECORDS 1} приймається і ставить стелю 1',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (L.PackRecords = 1) and (Token.Offset = 16) and (Token.Length = 1));

  LexerInit(L, '{$PACKRECORDS 4}{$PACKRECORDS DEFAULT}A', 39);
  Token := LexerNext(L);
  Check('{$PACKRECORDS DEFAULT} повертає природне вирівнювання',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (L.PackRecords = 0) and (Token.Offset = 38));

  LexerInit(L, '{$PACKRECORDS 3}A', 17);
  Token := LexerNext(L);
  Check('{$PACKRECORDS 3} відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));
end;

procedure TestEncoding;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, HighByteSource, 2);
  Token := LexerNext(L);
  Check('байт понад $7F не починає ім''я',
    (Token.Kind = tkInvalid) and (L.Error = leUnexpectedCharacter));

  LexerInit(L, Utf8CodePageSource, 17);
  Token := LexerNext(L);
  Check('{$codepage UTF8} гаситься, ім''я далі читається',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (Token.Offset = 16) and (Token.Length = 1));

  LexerInit(L, ForeignCodePageSource, 17);
  Token := LexerNext(L);
  Check('інша кодова сторінка відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));
end;

{ Рядковий літерал - байти, як у джерелі: 0x80..0xFF усередині лапок не
  перекодовуються. Перевіряємо саме це: токен покриває рівно введені байти, а
  буфер джерела після розбору побайтово той самий. }
procedure TestLiteralBytes;
var
  L: TLexer;
  Token: TToken;
  Src: array[0..255] of Char;
  Before: array[0..255] of Char;
  I, Total: LongInt;
  Same: Boolean;
begin
  { Лапка, усі 128 старших байтів, лапка. }
  Src[0] := #39;
  for I := 0 to 127 do
    Src[I + 1] := Char(Byte($80 + I));
  Src[129] := #39;
  Total := 130;
  for I := 0 to Total - 1 do
    Before[I] := Src[I];

  LexerInit(L, @Src[0], Total);
  Token := LexerNext(L);
  Check('літерал з усіма байтами 0x80..0xFF - один токен tkString',
    (Token.Kind = tkString) and (Token.Offset = 0) and
    (Token.Length = Total) and (L.Error = leNone));

  Same := True;
  for I := 0 to Total - 1 do
    if Src[I] <> Before[I] then
      Same := False;
  Check('байти літерала 0x80..0xFF не перекодовано', Same);

  { "Привіт" у UTF-8: 12 байтів між лапками. }
  Src[0] := #39;
  Src[1] := #$D0; Src[2] := #$9F; Src[3] := #$D1; Src[4] := #$80;
  Src[5] := #$D0; Src[6] := #$B8; Src[7] := #$D0; Src[8] := #$B2;
  Src[9] := #$D1; Src[10] := #$96; Src[11] := #$D1; Src[12] := #$82;
  Src[13] := #39;
  for I := 0 to 13 do
    Before[I] := Src[I];

  LexerInit(L, @Src[0], 14);
  Token := LexerNext(L);
  Check('"Привіт" у UTF-8 - літерал довжиною 14 байтів',
    (Token.Kind = tkString) and (Token.Offset = 0) and
    (Token.Length = 14) and (L.Error = leNone));

  Same := True;
  for I := 0 to 13 do
    if Src[I] <> Before[I] then
      Same := False;
  Check('"Привіт" лишається тими самими байтами', Same);
end;

procedure TestDefines;
const
  IfdefSource: PChar = '{$IFDEF WSM_KERNEL}A{$ELSE}B{$ENDIF}';
  DefineDirectiveSource: PChar =
    '{$DEFINE FROM_SOURCE}{$IFDEF FROM_SOURCE}A{$ELSE}B{$ENDIF}';
  InactiveDefineSource: PChar =
    '{$IFDEF NOPE}{$DEFINE INSIDE}{$ENDIF}{$IFDEF INSIDE}A{$ELSE}B{$ENDIF}';
var
  L: TLexer;
  Token: TToken;
begin
  { Без -d символ не визначений: IFDEF бере ELSE-гілку, як у FPC. }
  LexerResetDefines;
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('без -d IFDEF бере ELSE-гілку',
    (Token.Kind = tkIdentifier) and (Token.Offset = 27) and
    (Token.Length = 1) and (L.Error = leNone));

  { -dWSM_KERNEL робить символ визначеним: IFDEF бере гілку THEN. }
  LexerAddDefine('WSM_KERNEL');
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('-dWSM_KERNEL відкриває THEN-гілку IFDEF',
    (Token.Kind = tkIdentifier) and (Token.Offset = 19) and
    (Token.Length = 1) and (L.Error = leNone));

  { Регістр імені символу не має значення, як у FPC. }
  LexerResetDefines;
  LexerAddDefine('wsm_kernel');
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('ім''я символу порівнюється без урахування регістру',
    (Token.Kind = tkIdentifier) and (Token.Offset = 19));

  { Невідомий символ не визначений навіть після іншого -d. }
  LexerResetDefines;
  LexerAddDefine('SOMETHING_ELSE');
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('інший -d не вмикає WSM_KERNEL',
    (Token.Kind = tkIdentifier) and (Token.Offset = 27));
  LexerResetDefines;

  { Директива DEFINE у джерелі додає символ так само, як -dNAME. }
  LexerInit(L, DefineDirectiveSource, 58);
  Token := LexerNext(L);
  Check('директива DEFINE у джерелі вмикає IFDEF',
    (Token.Kind = tkIdentifier) and (Token.Offset = 41) and
    (Token.Length = 1) and (L.Error = leNone));

  { DEFINE у неактивній гілці IFDEF не виконується. }
  LexerResetDefines;
  LexerInit(L, InactiveDefineSource, 69);
  Token := LexerNext(L);
  Check('DEFINE у неактивній гілці не діє',
    (Token.Kind = tkIdentifier) and (Token.Offset = 60) and
    (Token.Length = 1) and (L.Error = leNone));
  LexerResetDefines;
end;

begin
  TestOperators;
  TestNumbersAndCharacter;
  TestHexSuffix;
  TestRealLiterals;
  TestPositions;
  TestInvalidInput;
  TestDirectives;
  TestEncoding;
  TestLiteralBytes;
  TestDefines;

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
 + 'modeswitch out}A';
  ResultModeSwitchSource: PChar = '{$mode fpc}{$modeswitch result}A';
  FpcOutIdentifierSource: PChar = '{$mode fpc}(out Name: LongInt)';
  ObjFpcOutModifierSource: PChar = '{$mode objfpc}(out Name: LongInt)';
  // Імена - лише ASCII; з директив кодування приймається тільки UTF8.
  HighByteSource: PChar = #$D0#$9F;
  Utf8CodePageSource: PChar = '{$codepage UTF8}A';
  ForeignCodePageSource: PChar = '{$codepage 1251}A';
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
  ExpectToken := LexerNext(L);
  Check(Name, (ExpectToken.Kind = Kind) and
    (ExpectToken.Offset = Offset) and (ExpectToken.Length = TokenLength) and
    (ExpectToken.Line = Line) and (ExpectToken.Column = Column));
  if (ExpectToken.Kind <> Kind) or (ExpectToken.Offset <> Offset) or
     (ExpectToken.Length <> TokenLength) or (ExpectToken.Line <> Line) or
     (ExpectToken.Column <> Column) then
  begin
    Write('  очікувалось kind/offset/length/line/column = ');
    Write(Ord(Kind), '/', Offset, '/', TokenLength, '/', Line, '/', Column);
    Write('; отримано ');
    Write(Ord(ExpectToken.Kind), '/', ExpectToken.Offset, '/', ExpectToken.Length, '/',
      ExpectToken.Line, '/', ExpectToken.Column);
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
    Token := ExpectToken(L, 'оператор має правильний тип і довжину',
      OperatorKinds[I], OperatorOffsets[I], OperatorLengths[I], 1,
      OperatorOffsets[I] + 1);
  Token := ExpectToken(L, 'після операторів настає EOF',
    tkEof, 48, 0, 1, 49);
end;

procedure TestNumbersAndCharacter;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, NumberAndCharacterSource, 10);

  Token := ExpectToken(L, 'десяткове ціле', tkInteger, 0, 2, 1, 1);
  Check('значення десяткового числа = 42', Token.NumberValue = 42);

  Token := ExpectToken(L, 'шістнадцяткове ціле', tkInteger, 3, 3, 1, 4);
  Check('значення $FF = 255', Token.NumberValue = 255);

  Token := ExpectToken(L, 'однобайтовий символьний літерал',
    tkCharacter, 7, 3, 1, 8);
  Check('значення символу Q', Token.NumberValue = Ord('Q'));

  Token := ExpectToken(L, 'після числа й символу настає EOF',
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

{ Дійсний літерал - окрема лексема tkReal; h-суфікс і `..` лишаються
  тим, чим були: шістнадцятковим цілим і діапазоном. }
procedure TestRealLiterals;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, RealLiteralSource, 24);
  Token := ExpectToken(L, 'дійсне 0.3', tkReal, 0, 3, 1, 1);
  Check('0.3 не має цілого значення', Token.NumberValue = 0);
  Token := ExpectToken(L, 'дійсне 1E9', tkReal, 4, 3, 1, 5);
  Token := ExpectToken(L, 'дійсне 1.6e-3', tkReal, 8, 6, 1, 9);
  Token := ExpectToken(L, '1E9h лишається шістнадцятковим цілим',
    tkInteger, 15, 4, 1, 16);
  Check('1E9h = $1E9', Token.NumberValue = 489);
  Token := ExpectToken(L, '0 у 0..7 лишається цілим', tkInteger, 20, 1, 1, 21);
  Token := ExpectToken(L, '.. у 0..7 лишається діапазоном', tkRange, 21, 2, 1, 22);
  Token := ExpectToken(L, '7 у 0..7 лишається цілим', tkInteger, 23, 1, 1, 24);
  Token := ExpectToken(L, 'після дійсних літералів настає EOF',
    tkEof, 24, 0, 1, 25);
end;

procedure TestPositions;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, PositionSource, 4);
  Token := ExpectToken(L, 'перший рядок', tkIdentifier, 0, 1, 1, 1);
  Token := ExpectToken(L, 'CRLF збільшує номер рядка один раз',
    tkIdentifier, 3, 1, 2, 1);
  Token := ExpectToken(L, 'EOF після CRLF',
    tkEof, 4, 0, 2, 2);
end;

procedure TestInvalidInput;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, BadSource, 1);
  Token := LexerNext(L);
  Check('невідомий символ відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leUnexpectedCharacter) and
    (L.ErrorOffset = 0) and (L.ErrorLine = 1) and (L.ErrorColumn = 1));

  LexerInit(L, OverflowSource, 20);
  Token := LexerNext(L);
  Check('переповнення QWord відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leIntegerOverflow));
end;

procedure TestDirectives;
var
  L: TLexer;
  Token: TToken;
begin
  { Вимкнені перевірки - no-op, ідентифікатор за ними читається далі. }
  LexerInit(L, OutModeSwitchSource, 29);
  Token := LexerNext(L);
  Check('{$modeswitch out} is rejected in the source profile',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, ResultModeSwitchSource, 32);
  Token := LexerNext(L);
  Check('{$modeswitch result} is rejected in the source profile',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, AdvancedRecordsSwitchSource, 41);
  Token := LexerNext(L);
  Check('{$modeswitch advancedrecords} is rejected in the source profile',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, FpcOutIdentifierSource, 30);
  Token := LexerNext(L);
  Token := LexerNext(L);
  Check('у чистому FPC out є звичайним ідентифікатором',
    (Token.Kind = tkIdentifier) and (Token.Offset = 12) and
    (Token.Length = 3) and (L.Error = leNone));

  LexerInit(L, ObjFpcOutModifierSource, 33);
  Token := LexerNext(L);
  Token := LexerNext(L);
  Check('явний ObjFPC зберігає модифікатор out',
    (Token.Kind = tkOut) and (Token.Offset = 15) and
    (Token.Length = 3) and (L.Error = leNone));

  LexerInit(L, QuietChecksSource, 11);
  Token := LexerNext(L);
  Check('{$Q-}{$R-} гасяться, ім''я далі читається',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (Token.Offset = 10) and (Token.Length = 1));

  { Увімкнені перевірки Кісточка не вміє - відмова, а не тиха губка. }
  LexerInit(L, LoudChecksSource, 6);
  Token := LexerNext(L);
  Check('{$Q+} відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, RangeChecksSource, 6);
  Token := LexerNext(L);
  Check('{$R+} відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  { Вимкнені перевірки, які підмножина справді виконує: стос, assert,
    коротке замикання. }
  LexerInit(L, '{$S-}{$C-}{$B-}A', 16);
  Token := LexerNext(L);
  Check('{$S-}{$C-}{$B-} гасяться, ім''я далі читається',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (Token.Offset = 15) and (Token.Length = 1));

  { Unsupported switches must not silently change language semantics:
    $T- changes typed @ semantics; $V- changes var-parameter checks. }
  LexerInit(L, '{$T-}A', 7);
  Token := LexerNext(L);
  Check('{$T-} відхиляється (типізований @)',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, '{$V-}A', 7);
  Token := LexerNext(L);
  Check('{$V-} відхиляється (перевірки var-рядків)',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  { Стеля вирівнювання запису: 1/2/4 приймаються й виставляють стан,
    DEFAULT повертає природне, інше число - відмова. }
  LexerInit(L, '{$PACKRECORDS 1}A', 17);
  Token := LexerNext(L);
  Check('{$PACKRECORDS 1} приймається і ставить стелю 1',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (L.PackRecords = 1) and (Token.Offset = 16) and (Token.Length = 1));

  LexerInit(L, '{$PACKRECORDS 4}{$PACKRECORDS DEFAULT}A', 39);
  Token := LexerNext(L);
  Check('{$PACKRECORDS DEFAULT} повертає природне вирівнювання',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (L.PackRecords = 0) and (Token.Offset = 38));

  LexerInit(L, '{$PACKRECORDS 3}A', 17);
  Token := LexerNext(L);
  Check('{$PACKRECORDS 3} відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));
end;

procedure TestEncoding;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, HighByteSource, 2);
  Token := LexerNext(L);
  Check('байт понад $7F не починає ім''я',
    (Token.Kind = tkInvalid) and (L.Error = leUnexpectedCharacter));

  LexerInit(L, Utf8CodePageSource, 17);
  Token := LexerNext(L);
  Check('{$codepage UTF8} гаситься, ім''я далі читається',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (Token.Offset = 16) and (Token.Length = 1));

  LexerInit(L, ForeignCodePageSource, 17);
  Token := LexerNext(L);
  Check('інша кодова сторінка відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));
end;

{ Рядковий літерал - байти, як у джерелі: 0x80..0xFF усередині лапок не
  перекодовуються. Перевіряємо саме це: токен покриває рівно введені байти, а
  буфер джерела після розбору побайтово той самий. }
procedure TestLiteralBytes;
var
  L: TLexer;
  Token: TToken;
  Src: array[0..255] of Char;
  Before: array[0..255] of Char;
  I, Total: LongInt;
  Same: Boolean;
begin
  { Лапка, усі 128 старших байтів, лапка. }
  Src[0] := #39;
  for I := 0 to 127 do
    Src[I + 1] := Char(Byte($80 + I));
  Src[129] := #39;
  Total := 130;
  for I := 0 to Total - 1 do
    Before[I] := Src[I];

  LexerInit(L, @Src[0], Total);
  Token := LexerNext(L);
  Check('літерал з усіма байтами 0x80..0xFF - один токен tkString',
    (Token.Kind = tkString) and (Token.Offset = 0) and
    (Token.Length = Total) and (L.Error = leNone));

  Same := True;
  for I := 0 to Total - 1 do
    if Src[I] <> Before[I] then
      Same := False;
  Check('байти літерала 0x80..0xFF не перекодовано', Same);

  { "Привіт" у UTF-8: 12 байтів між лапками. }
  Src[0] := #39;
  Src[1] := #$D0; Src[2] := #$9F; Src[3] := #$D1; Src[4] := #$80;
  Src[5] := #$D0; Src[6] := #$B8; Src[7] := #$D0; Src[8] := #$B2;
  Src[9] := #$D1; Src[10] := #$96; Src[11] := #$D1; Src[12] := #$82;
  Src[13] := #39;
  for I := 0 to 13 do
    Before[I] := Src[I];

  LexerInit(L, @Src[0], 14);
  Token := LexerNext(L);
  Check('"Привіт" у UTF-8 - літерал довжиною 14 байтів',
    (Token.Kind = tkString) and (Token.Offset = 0) and
    (Token.Length = 14) and (L.Error = leNone));

  Same := True;
  for I := 0 to 13 do
    if Src[I] <> Before[I] then
      Same := False;
  Check('"Привіт" лишається тими самими байтами', Same);
end;

procedure TestDefines;
const
  IfdefSource: PChar = '{$IFDEF WSM_KERNEL}A{$ELSE}B{$ENDIF}';
  DefineDirectiveSource: PChar =
    '{$DEFINE FROM_SOURCE}{$IFDEF FROM_SOURCE}A{$ELSE}B{$ENDIF}';
  InactiveDefineSource: PChar =
    '{$IFDEF NOPE}{$DEFINE INSIDE}{$ENDIF}{$IFDEF INSIDE}A{$ELSE}B{$ENDIF}';
var
  L: TLexer;
  Token: TToken;
begin
  { Без -d символ не визначений: IFDEF бере ELSE-гілку, як у FPC. }
  LexerResetDefines;
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('без -d IFDEF бере ELSE-гілку',
    (Token.Kind = tkIdentifier) and (Token.Offset = 27) and
    (Token.Length = 1) and (L.Error = leNone));

  { -dWSM_KERNEL робить символ визначеним: IFDEF бере гілку THEN. }
  LexerAddDefine('WSM_KERNEL');
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('-dWSM_KERNEL відкриває THEN-гілку IFDEF',
    (Token.Kind = tkIdentifier) and (Token.Offset = 19) and
    (Token.Length = 1) and (L.Error = leNone));

  { Регістр імені символу не має значення, як у FPC. }
  LexerResetDefines;
  LexerAddDefine('wsm_kernel');
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('ім''я символу порівнюється без урахування регістру',
    (Token.Kind = tkIdentifier) and (Token.Offset = 19));

  { Невідомий символ не визначений навіть після іншого -d. }
  LexerResetDefines;
  LexerAddDefine('SOMETHING_ELSE');
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('інший -d не вмикає WSM_KERNEL',
    (Token.Kind = tkIdentifier) and (Token.Offset = 27));
  LexerResetDefines;

  { Директива DEFINE у джерелі додає символ так само, як -dNAME. }
  LexerInit(L, DefineDirectiveSource, 58);
  Token := LexerNext(L);
  Check('директива DEFINE у джерелі вмикає IFDEF',
    (Token.Kind = tkIdentifier) and (Token.Offset = 41) and
    (Token.Length = 1) and (L.Error = leNone));

  { DEFINE у неактивній гілці IFDEF не виконується. }
  LexerResetDefines;
  LexerInit(L, InactiveDefineSource, 69);
  Token := LexerNext(L);
  Check('DEFINE у неактивній гілці не діє',
    (Token.Kind = tkIdentifier) and (Token.Offset = 60) and
    (Token.Length = 1) and (L.Error = leNone));
  LexerResetDefines;
end;

begin
  TestOperators;
  TestNumbersAndCharacter;
  TestHexSuffix;
  TestRealLiterals;
  TestPositions;
  TestInvalidInput;
  TestDirectives;
  TestEncoding;
  TestLiteralBytes;
  TestDefines;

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
 + 'modeswitch advancedrecords}A';
  OutModeSwitchSource: PChar = '{$mode fpc}{$modeswitch out}A';
  ResultModeSwitchSource: PChar = '{$mode fpc}{$modeswitch result}A';
  FpcOutIdentifierSource: PChar = '{$mode fpc}(out Name: LongInt)';
  ObjFpcOutModifierSource: PChar = '{$mode objfpc}(out Name: LongInt)';
  // Імена - лише ASCII; з директив кодування приймається тільки UTF8.
  HighByteSource: PChar = #$D0#$9F;
  Utf8CodePageSource: PChar = '{$codepage UTF8}A';
  ForeignCodePageSource: PChar = '{$codepage 1251}A';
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
  ExpectToken := LexerNext(L);
  Check(Name, (ExpectToken.Kind = Kind) and
    (ExpectToken.Offset = Offset) and (ExpectToken.Length = TokenLength) and
    (ExpectToken.Line = Line) and (ExpectToken.Column = Column));
  if (ExpectToken.Kind <> Kind) or (ExpectToken.Offset <> Offset) or
     (ExpectToken.Length <> TokenLength) or (ExpectToken.Line <> Line) or
     (ExpectToken.Column <> Column) then
  begin
    Write('  очікувалось kind/offset/length/line/column = ');
    Write(Ord(Kind), '/', Offset, '/', TokenLength, '/', Line, '/', Column);
    Write('; отримано ');
    Write(Ord(ExpectToken.Kind), '/', ExpectToken.Offset, '/', ExpectToken.Length, '/',
      ExpectToken.Line, '/', ExpectToken.Column);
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
    Token := ExpectToken(L, 'оператор має правильний тип і довжину',
      OperatorKinds[I], OperatorOffsets[I], OperatorLengths[I], 1,
      OperatorOffsets[I] + 1);
  Token := ExpectToken(L, 'після операторів настає EOF',
    tkEof, 48, 0, 1, 49);
end;

procedure TestNumbersAndCharacter;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, NumberAndCharacterSource, 10);

  Token := ExpectToken(L, 'десяткове ціле', tkInteger, 0, 2, 1, 1);
  Check('значення десяткового числа = 42', Token.NumberValue = 42);

  Token := ExpectToken(L, 'шістнадцяткове ціле', tkInteger, 3, 3, 1, 4);
  Check('значення $FF = 255', Token.NumberValue = 255);

  Token := ExpectToken(L, 'однобайтовий символьний літерал',
    tkCharacter, 7, 3, 1, 8);
  Check('значення символу Q', Token.NumberValue = Ord('Q'));

  Token := ExpectToken(L, 'після числа й символу настає EOF',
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

{ Дійсний літерал - окрема лексема tkReal; h-суфікс і `..` лишаються
  тим, чим були: шістнадцятковим цілим і діапазоном. }
procedure TestRealLiterals;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, RealLiteralSource, 24);
  Token := ExpectToken(L, 'дійсне 0.3', tkReal, 0, 3, 1, 1);
  Check('0.3 не має цілого значення', Token.NumberValue = 0);
  Token := ExpectToken(L, 'дійсне 1E9', tkReal, 4, 3, 1, 5);
  Token := ExpectToken(L, 'дійсне 1.6e-3', tkReal, 8, 6, 1, 9);
  Token := ExpectToken(L, '1E9h лишається шістнадцятковим цілим',
    tkInteger, 15, 4, 1, 16);
  Check('1E9h = $1E9', Token.NumberValue = 489);
  Token := ExpectToken(L, '0 у 0..7 лишається цілим', tkInteger, 20, 1, 1, 21);
  Token := ExpectToken(L, '.. у 0..7 лишається діапазоном', tkRange, 21, 2, 1, 22);
  Token := ExpectToken(L, '7 у 0..7 лишається цілим', tkInteger, 23, 1, 1, 24);
  Token := ExpectToken(L, 'після дійсних літералів настає EOF',
    tkEof, 24, 0, 1, 25);
end;

procedure TestPositions;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, PositionSource, 4);
  Token := ExpectToken(L, 'перший рядок', tkIdentifier, 0, 1, 1, 1);
  Token := ExpectToken(L, 'CRLF збільшує номер рядка один раз',
    tkIdentifier, 3, 1, 2, 1);
  Token := ExpectToken(L, 'EOF після CRLF',
    tkEof, 4, 0, 2, 2);
end;

procedure TestInvalidInput;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, BadSource, 1);
  Token := LexerNext(L);
  Check('невідомий символ відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leUnexpectedCharacter) and
    (L.ErrorOffset = 0) and (L.ErrorLine = 1) and (L.ErrorColumn = 1));

  LexerInit(L, OverflowSource, 20);
  Token := LexerNext(L);
  Check('переповнення QWord відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leIntegerOverflow));
end;

procedure TestDirectives;
var
  L: TLexer;
  Token: TToken;
begin
  { Вимкнені перевірки - no-op, ідентифікатор за ними читається далі. }
  LexerInit(L, OutModeSwitchSource, 29);
  Token := LexerNext(L);
  Check('{$modeswitch out} is rejected in the source profile',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, ResultModeSwitchSource, 32);
  Token := LexerNext(L);
  Check('{$modeswitch result} is rejected in the source profile',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, AdvancedRecordsSwitchSource, 41);
  Token := LexerNext(L);
  Check('{$modeswitch advancedrecords} is rejected in the source profile',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, FpcOutIdentifierSource, 30);
  Token := LexerNext(L);
  Token := LexerNext(L);
  Check('у чистому FPC out є звичайним ідентифікатором',
    (Token.Kind = tkIdentifier) and (Token.Offset = 12) and
    (Token.Length = 3) and (L.Error = leNone));

  LexerInit(L, ObjFpcOutModifierSource, 33);
  Token := LexerNext(L);
  Token := LexerNext(L);
  Check('явний ObjFPC зберігає модифікатор out',
    (Token.Kind = tkOut) and (Token.Offset = 15) and
    (Token.Length = 3) and (L.Error = leNone));

  LexerInit(L, QuietChecksSource, 11);
  Token := LexerNext(L);
  Check('{$Q-}{$R-} гасяться, ім''я далі читається',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (Token.Offset = 10) and (Token.Length = 1));

  { Увімкнені перевірки Кісточка не вміє - відмова, а не тиха губка. }
  LexerInit(L, LoudChecksSource, 6);
  Token := LexerNext(L);
  Check('{$Q+} відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, RangeChecksSource, 6);
  Token := LexerNext(L);
  Check('{$R+} відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  { Вимкнені перевірки, які підмножина справді виконує: стос, assert,
    коротке замикання. }
  LexerInit(L, '{$S-}{$C-}{$B-}A', 16);
  Token := LexerNext(L);
  Check('{$S-}{$C-}{$B-} гасяться, ім''я далі читається',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (Token.Offset = 15) and (Token.Length = 1));

  { Unsupported switches must not silently change language semantics:
    $T- changes typed @ semantics; $V- changes var-parameter checks. }
  LexerInit(L, '{$T-}A', 7);
  Token := LexerNext(L);
  Check('{$T-} відхиляється (типізований @)',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, '{$V-}A', 7);
  Token := LexerNext(L);
  Check('{$V-} відхиляється (перевірки var-рядків)',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  { Стеля вирівнювання запису: 1/2/4 приймаються й виставляють стан,
    DEFAULT повертає природне, інше число - відмова. }
  LexerInit(L, '{$PACKRECORDS 1}A', 17);
  Token := LexerNext(L);
  Check('{$PACKRECORDS 1} приймається і ставить стелю 1',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (L.PackRecords = 1) and (Token.Offset = 16) and (Token.Length = 1));

  LexerInit(L, '{$PACKRECORDS 4}{$PACKRECORDS DEFAULT}A', 39);
  Token := LexerNext(L);
  Check('{$PACKRECORDS DEFAULT} повертає природне вирівнювання',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (L.PackRecords = 0) and (Token.Offset = 38));

  LexerInit(L, '{$PACKRECORDS 3}A', 17);
  Token := LexerNext(L);
  Check('{$PACKRECORDS 3} відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));
end;

procedure TestEncoding;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, HighByteSource, 2);
  Token := LexerNext(L);
  Check('байт понад $7F не починає ім''я',
    (Token.Kind = tkInvalid) and (L.Error = leUnexpectedCharacter));

  LexerInit(L, Utf8CodePageSource, 17);
  Token := LexerNext(L);
  Check('{$codepage UTF8} гаситься, ім''я далі читається',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (Token.Offset = 16) and (Token.Length = 1));

  LexerInit(L, ForeignCodePageSource, 17);
  Token := LexerNext(L);
  Check('інша кодова сторінка відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));
end;

{ Рядковий літерал - байти, як у джерелі: 0x80..0xFF усередині лапок не
  перекодовуються. Перевіряємо саме це: токен покриває рівно введені байти, а
  буфер джерела після розбору побайтово той самий. }
procedure TestLiteralBytes;
var
  L: TLexer;
  Token: TToken;
  Src: array[0..255] of Char;
  Before: array[0..255] of Char;
  I, Total: LongInt;
  Same: Boolean;
begin
  { Лапка, усі 128 старших байтів, лапка. }
  Src[0] := #39;
  for I := 0 to 127 do
    Src[I + 1] := Char(Byte($80 + I));
  Src[129] := #39;
  Total := 130;
  for I := 0 to Total - 1 do
    Before[I] := Src[I];

  LexerInit(L, @Src[0], Total);
  Token := LexerNext(L);
  Check('літерал з усіма байтами 0x80..0xFF - один токен tkString',
    (Token.Kind = tkString) and (Token.Offset = 0) and
    (Token.Length = Total) and (L.Error = leNone));

  Same := True;
  for I := 0 to Total - 1 do
    if Src[I] <> Before[I] then
      Same := False;
  Check('байти літерала 0x80..0xFF не перекодовано', Same);

  { "Привіт" у UTF-8: 12 байтів між лапками. }
  Src[0] := #39;
  Src[1] := #$D0; Src[2] := #$9F; Src[3] := #$D1; Src[4] := #$80;
  Src[5] := #$D0; Src[6] := #$B8; Src[7] := #$D0; Src[8] := #$B2;
  Src[9] := #$D1; Src[10] := #$96; Src[11] := #$D1; Src[12] := #$82;
  Src[13] := #39;
  for I := 0 to 13 do
    Before[I] := Src[I];

  LexerInit(L, @Src[0], 14);
  Token := LexerNext(L);
  Check('"Привіт" у UTF-8 - літерал довжиною 14 байтів',
    (Token.Kind = tkString) and (Token.Offset = 0) and
    (Token.Length = 14) and (L.Error = leNone));

  Same := True;
  for I := 0 to 13 do
    if Src[I] <> Before[I] then
      Same := False;
  Check('"Привіт" лишається тими самими байтами', Same);
end;

procedure TestDefines;
const
  IfdefSource: PChar = '{$IFDEF WSM_KERNEL}A{$ELSE}B{$ENDIF}';
  DefineDirectiveSource: PChar =
    '{$DEFINE FROM_SOURCE}{$IFDEF FROM_SOURCE}A{$ELSE}B{$ENDIF}';
  InactiveDefineSource: PChar =
    '{$IFDEF NOPE}{$DEFINE INSIDE}{$ENDIF}{$IFDEF INSIDE}A{$ELSE}B{$ENDIF}';
var
  L: TLexer;
  Token: TToken;
begin
  { Без -d символ не визначений: IFDEF бере ELSE-гілку, як у FPC. }
  LexerResetDefines;
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('без -d IFDEF бере ELSE-гілку',
    (Token.Kind = tkIdentifier) and (Token.Offset = 27) and
    (Token.Length = 1) and (L.Error = leNone));

  { -dWSM_KERNEL робить символ визначеним: IFDEF бере гілку THEN. }
  LexerAddDefine('WSM_KERNEL');
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('-dWSM_KERNEL відкриває THEN-гілку IFDEF',
    (Token.Kind = tkIdentifier) and (Token.Offset = 19) and
    (Token.Length = 1) and (L.Error = leNone));

  { Регістр імені символу не має значення, як у FPC. }
  LexerResetDefines;
  LexerAddDefine('wsm_kernel');
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('ім''я символу порівнюється без урахування регістру',
    (Token.Kind = tkIdentifier) and (Token.Offset = 19));

  { Невідомий символ не визначений навіть після іншого -d. }
  LexerResetDefines;
  LexerAddDefine('SOMETHING_ELSE');
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('інший -d не вмикає WSM_KERNEL',
    (Token.Kind = tkIdentifier) and (Token.Offset = 27));
  LexerResetDefines;

  { Директива DEFINE у джерелі додає символ так само, як -dNAME. }
  LexerInit(L, DefineDirectiveSource, 58);
  Token := LexerNext(L);
  Check('директива DEFINE у джерелі вмикає IFDEF',
    (Token.Kind = tkIdentifier) and (Token.Offset = 41) and
    (Token.Length = 1) and (L.Error = leNone));

  { DEFINE у неактивній гілці IFDEF не виконується. }
  LexerResetDefines;
  LexerInit(L, InactiveDefineSource, 69);
  Token := LexerNext(L);
  Check('DEFINE у неактивній гілці не діє',
    (Token.Kind = tkIdentifier) and (Token.Offset = 60) and
    (Token.Length = 1) and (L.Error = leNone));
  LexerResetDefines;
end;

begin
  TestOperators;
  TestNumbersAndCharacter;
  TestHexSuffix;
  TestRealLiterals;
  TestPositions;
  TestInvalidInput;
  TestDirectives;
  TestEncoding;
  TestLiteralBytes;
  TestDefines;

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
 + 'modeswitch result}A';
  FpcOutIdentifierSource: PChar = '{$mode fpc}(out Name: LongInt)';
  ObjFpcOutModifierSource: PChar = '{$mode objfpc}(out Name: LongInt)';
  // Імена - лише ASCII; з директив кодування приймається тільки UTF8.
  HighByteSource: PChar = #$D0#$9F;
  Utf8CodePageSource: PChar = '{$codepage UTF8}A';
  ForeignCodePageSource: PChar = '{$codepage 1251}A';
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
  ExpectToken := LexerNext(L);
  Check(Name, (ExpectToken.Kind = Kind) and
    (ExpectToken.Offset = Offset) and (ExpectToken.Length = TokenLength) and
    (ExpectToken.Line = Line) and (ExpectToken.Column = Column));
  if (ExpectToken.Kind <> Kind) or (ExpectToken.Offset <> Offset) or
     (ExpectToken.Length <> TokenLength) or (ExpectToken.Line <> Line) or
     (ExpectToken.Column <> Column) then
  begin
    Write('  очікувалось kind/offset/length/line/column = ');
    Write(Ord(Kind), '/', Offset, '/', TokenLength, '/', Line, '/', Column);
    Write('; отримано ');
    Write(Ord(ExpectToken.Kind), '/', ExpectToken.Offset, '/', ExpectToken.Length, '/',
      ExpectToken.Line, '/', ExpectToken.Column);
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
    Token := ExpectToken(L, 'оператор має правильний тип і довжину',
      OperatorKinds[I], OperatorOffsets[I], OperatorLengths[I], 1,
      OperatorOffsets[I] + 1);
  Token := ExpectToken(L, 'після операторів настає EOF',
    tkEof, 48, 0, 1, 49);
end;

procedure TestNumbersAndCharacter;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, NumberAndCharacterSource, 10);

  Token := ExpectToken(L, 'десяткове ціле', tkInteger, 0, 2, 1, 1);
  Check('значення десяткового числа = 42', Token.NumberValue = 42);

  Token := ExpectToken(L, 'шістнадцяткове ціле', tkInteger, 3, 3, 1, 4);
  Check('значення $FF = 255', Token.NumberValue = 255);

  Token := ExpectToken(L, 'однобайтовий символьний літерал',
    tkCharacter, 7, 3, 1, 8);
  Check('значення символу Q', Token.NumberValue = Ord('Q'));

  Token := ExpectToken(L, 'після числа й символу настає EOF',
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

{ Дійсний літерал - окрема лексема tkReal; h-суфікс і `..` лишаються
  тим, чим були: шістнадцятковим цілим і діапазоном. }
procedure TestRealLiterals;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, RealLiteralSource, 24);
  Token := ExpectToken(L, 'дійсне 0.3', tkReal, 0, 3, 1, 1);
  Check('0.3 не має цілого значення', Token.NumberValue = 0);
  Token := ExpectToken(L, 'дійсне 1E9', tkReal, 4, 3, 1, 5);
  Token := ExpectToken(L, 'дійсне 1.6e-3', tkReal, 8, 6, 1, 9);
  Token := ExpectToken(L, '1E9h лишається шістнадцятковим цілим',
    tkInteger, 15, 4, 1, 16);
  Check('1E9h = $1E9', Token.NumberValue = 489);
  Token := ExpectToken(L, '0 у 0..7 лишається цілим', tkInteger, 20, 1, 1, 21);
  Token := ExpectToken(L, '.. у 0..7 лишається діапазоном', tkRange, 21, 2, 1, 22);
  Token := ExpectToken(L, '7 у 0..7 лишається цілим', tkInteger, 23, 1, 1, 24);
  Token := ExpectToken(L, 'після дійсних літералів настає EOF',
    tkEof, 24, 0, 1, 25);
end;

procedure TestPositions;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, PositionSource, 4);
  Token := ExpectToken(L, 'перший рядок', tkIdentifier, 0, 1, 1, 1);
  Token := ExpectToken(L, 'CRLF збільшує номер рядка один раз',
    tkIdentifier, 3, 1, 2, 1);
  Token := ExpectToken(L, 'EOF після CRLF',
    tkEof, 4, 0, 2, 2);
end;

procedure TestInvalidInput;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, BadSource, 1);
  Token := LexerNext(L);
  Check('невідомий символ відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leUnexpectedCharacter) and
    (L.ErrorOffset = 0) and (L.ErrorLine = 1) and (L.ErrorColumn = 1));

  LexerInit(L, OverflowSource, 20);
  Token := LexerNext(L);
  Check('переповнення QWord відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leIntegerOverflow));
end;

procedure TestDirectives;
var
  L: TLexer;
  Token: TToken;
begin
  { Вимкнені перевірки - no-op, ідентифікатор за ними читається далі. }
  LexerInit(L, OutModeSwitchSource, 29);
  Token := LexerNext(L);
  Check('{$modeswitch out} is rejected in the source profile',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, ResultModeSwitchSource, 32);
  Token := LexerNext(L);
  Check('{$modeswitch result} is rejected in the source profile',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, AdvancedRecordsSwitchSource, 41);
  Token := LexerNext(L);
  Check('{$modeswitch advancedrecords} is rejected in the source profile',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, FpcOutIdentifierSource, 30);
  Token := LexerNext(L);
  Token := LexerNext(L);
  Check('у чистому FPC out є звичайним ідентифікатором',
    (Token.Kind = tkIdentifier) and (Token.Offset = 12) and
    (Token.Length = 3) and (L.Error = leNone));

  LexerInit(L, ObjFpcOutModifierSource, 33);
  Token := LexerNext(L);
  Token := LexerNext(L);
  Check('явний ObjFPC зберігає модифікатор out',
    (Token.Kind = tkOut) and (Token.Offset = 15) and
    (Token.Length = 3) and (L.Error = leNone));

  LexerInit(L, QuietChecksSource, 11);
  Token := LexerNext(L);
  Check('{$Q-}{$R-} гасяться, ім''я далі читається',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (Token.Offset = 10) and (Token.Length = 1));

  { Увімкнені перевірки Кісточка не вміє - відмова, а не тиха губка. }
  LexerInit(L, LoudChecksSource, 6);
  Token := LexerNext(L);
  Check('{$Q+} відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, RangeChecksSource, 6);
  Token := LexerNext(L);
  Check('{$R+} відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  { Вимкнені перевірки, які підмножина справді виконує: стос, assert,
    коротке замикання. }
  LexerInit(L, '{$S-}{$C-}{$B-}A', 16);
  Token := LexerNext(L);
  Check('{$S-}{$C-}{$B-} гасяться, ім''я далі читається',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (Token.Offset = 15) and (Token.Length = 1));

  { Unsupported switches must not silently change language semantics:
    $T- changes typed @ semantics; $V- changes var-parameter checks. }
  LexerInit(L, '{$T-}A', 7);
  Token := LexerNext(L);
  Check('{$T-} відхиляється (типізований @)',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, '{$V-}A', 7);
  Token := LexerNext(L);
  Check('{$V-} відхиляється (перевірки var-рядків)',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  { Стеля вирівнювання запису: 1/2/4 приймаються й виставляють стан,
    DEFAULT повертає природне, інше число - відмова. }
  LexerInit(L, '{$PACKRECORDS 1}A', 17);
  Token := LexerNext(L);
  Check('{$PACKRECORDS 1} приймається і ставить стелю 1',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (L.PackRecords = 1) and (Token.Offset = 16) and (Token.Length = 1));

  LexerInit(L, '{$PACKRECORDS 4}{$PACKRECORDS DEFAULT}A', 39);
  Token := LexerNext(L);
  Check('{$PACKRECORDS DEFAULT} повертає природне вирівнювання',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (L.PackRecords = 0) and (Token.Offset = 38));

  LexerInit(L, '{$PACKRECORDS 3}A', 17);
  Token := LexerNext(L);
  Check('{$PACKRECORDS 3} відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));
end;

procedure TestEncoding;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, HighByteSource, 2);
  Token := LexerNext(L);
  Check('байт понад $7F не починає ім''я',
    (Token.Kind = tkInvalid) and (L.Error = leUnexpectedCharacter));

  LexerInit(L, Utf8CodePageSource, 17);
  Token := LexerNext(L);
  Check('{$codepage UTF8} гаситься, ім''я далі читається',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (Token.Offset = 16) and (Token.Length = 1));

  LexerInit(L, ForeignCodePageSource, 17);
  Token := LexerNext(L);
  Check('інша кодова сторінка відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));
end;

{ Рядковий літерал - байти, як у джерелі: 0x80..0xFF усередині лапок не
  перекодовуються. Перевіряємо саме це: токен покриває рівно введені байти, а
  буфер джерела після розбору побайтово той самий. }
procedure TestLiteralBytes;
var
  L: TLexer;
  Token: TToken;
  Src: array[0..255] of Char;
  Before: array[0..255] of Char;
  I, Total: LongInt;
  Same: Boolean;
begin
  { Лапка, усі 128 старших байтів, лапка. }
  Src[0] := #39;
  for I := 0 to 127 do
    Src[I + 1] := Char(Byte($80 + I));
  Src[129] := #39;
  Total := 130;
  for I := 0 to Total - 1 do
    Before[I] := Src[I];

  LexerInit(L, @Src[0], Total);
  Token := LexerNext(L);
  Check('літерал з усіма байтами 0x80..0xFF - один токен tkString',
    (Token.Kind = tkString) and (Token.Offset = 0) and
    (Token.Length = Total) and (L.Error = leNone));

  Same := True;
  for I := 0 to Total - 1 do
    if Src[I] <> Before[I] then
      Same := False;
  Check('байти літерала 0x80..0xFF не перекодовано', Same);

  { "Привіт" у UTF-8: 12 байтів між лапками. }
  Src[0] := #39;
  Src[1] := #$D0; Src[2] := #$9F; Src[3] := #$D1; Src[4] := #$80;
  Src[5] := #$D0; Src[6] := #$B8; Src[7] := #$D0; Src[8] := #$B2;
  Src[9] := #$D1; Src[10] := #$96; Src[11] := #$D1; Src[12] := #$82;
  Src[13] := #39;
  for I := 0 to 13 do
    Before[I] := Src[I];

  LexerInit(L, @Src[0], 14);
  Token := LexerNext(L);
  Check('"Привіт" у UTF-8 - літерал довжиною 14 байтів',
    (Token.Kind = tkString) and (Token.Offset = 0) and
    (Token.Length = 14) and (L.Error = leNone));

  Same := True;
  for I := 0 to 13 do
    if Src[I] <> Before[I] then
      Same := False;
  Check('"Привіт" лишається тими самими байтами', Same);
end;

procedure TestDefines;
const
  IfdefSource: PChar = '{$IFDEF WSM_KERNEL}A{$ELSE}B{$ENDIF}';
  DefineDirectiveSource: PChar =
    '{$DEFINE FROM_SOURCE}{$IFDEF FROM_SOURCE}A{$ELSE}B{$ENDIF}';
  InactiveDefineSource: PChar =
    '{$IFDEF NOPE}{$DEFINE INSIDE}{$ENDIF}{$IFDEF INSIDE}A{$ELSE}B{$ENDIF}';
var
  L: TLexer;
  Token: TToken;
begin
  { Без -d символ не визначений: IFDEF бере ELSE-гілку, як у FPC. }
  LexerResetDefines;
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('без -d IFDEF бере ELSE-гілку',
    (Token.Kind = tkIdentifier) and (Token.Offset = 27) and
    (Token.Length = 1) and (L.Error = leNone));

  { -dWSM_KERNEL робить символ визначеним: IFDEF бере гілку THEN. }
  LexerAddDefine('WSM_KERNEL');
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('-dWSM_KERNEL відкриває THEN-гілку IFDEF',
    (Token.Kind = tkIdentifier) and (Token.Offset = 19) and
    (Token.Length = 1) and (L.Error = leNone));

  { Регістр імені символу не має значення, як у FPC. }
  LexerResetDefines;
  LexerAddDefine('wsm_kernel');
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('ім''я символу порівнюється без урахування регістру',
    (Token.Kind = tkIdentifier) and (Token.Offset = 19));

  { Невідомий символ не визначений навіть після іншого -d. }
  LexerResetDefines;
  LexerAddDefine('SOMETHING_ELSE');
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('інший -d не вмикає WSM_KERNEL',
    (Token.Kind = tkIdentifier) and (Token.Offset = 27));
  LexerResetDefines;

  { Директива DEFINE у джерелі додає символ так само, як -dNAME. }
  LexerInit(L, DefineDirectiveSource, 58);
  Token := LexerNext(L);
  Check('директива DEFINE у джерелі вмикає IFDEF',
    (Token.Kind = tkIdentifier) and (Token.Offset = 41) and
    (Token.Length = 1) and (L.Error = leNone));

  { DEFINE у неактивній гілці IFDEF не виконується. }
  LexerResetDefines;
  LexerInit(L, InactiveDefineSource, 69);
  Token := LexerNext(L);
  Check('DEFINE у неактивній гілці не діє',
    (Token.Kind = tkIdentifier) and (Token.Offset = 60) and
    (Token.Length = 1) and (L.Error = leNone));
  LexerResetDefines;
end;

begin
  TestOperators;
  TestNumbersAndCharacter;
  TestHexSuffix;
  TestRealLiterals;
  TestPositions;
  TestInvalidInput;
  TestDirectives;
  TestEncoding;
  TestLiteralBytes;
  TestDefines;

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
 + 'modeswitch advancedrecords}A';
  OutModeSwitchSource: PChar = '{$mode fpc}{$modeswitch out}A';
  ResultModeSwitchSource: PChar = '{$mode fpc}{$modeswitch result}A';
  FpcOutIdentifierSource: PChar = '{$mode fpc}(out Name: LongInt)';
  ObjFpcOutModifierSource: PChar = '{$mode objfpc}(out Name: LongInt)';
  // Імена - лише ASCII; з директив кодування приймається тільки UTF8.
  HighByteSource: PChar = #$D0#$9F;
  Utf8CodePageSource: PChar = '{$codepage UTF8}A';
  ForeignCodePageSource: PChar = '{$codepage 1251}A';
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
  ExpectToken := LexerNext(L);
  Check(Name, (ExpectToken.Kind = Kind) and
    (ExpectToken.Offset = Offset) and (ExpectToken.Length = TokenLength) and
    (ExpectToken.Line = Line) and (ExpectToken.Column = Column));
  if (ExpectToken.Kind <> Kind) or (ExpectToken.Offset <> Offset) or
     (ExpectToken.Length <> TokenLength) or (ExpectToken.Line <> Line) or
     (ExpectToken.Column <> Column) then
  begin
    Write('  очікувалось kind/offset/length/line/column = ');
    Write(Ord(Kind), '/', Offset, '/', TokenLength, '/', Line, '/', Column);
    Write('; отримано ');
    Write(Ord(ExpectToken.Kind), '/', ExpectToken.Offset, '/', ExpectToken.Length, '/',
      ExpectToken.Line, '/', ExpectToken.Column);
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
    Token := ExpectToken(L, 'оператор має правильний тип і довжину',
      OperatorKinds[I], OperatorOffsets[I], OperatorLengths[I], 1,
      OperatorOffsets[I] + 1);
  Token := ExpectToken(L, 'після операторів настає EOF',
    tkEof, 48, 0, 1, 49);
end;

procedure TestNumbersAndCharacter;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, NumberAndCharacterSource, 10);

  Token := ExpectToken(L, 'десяткове ціле', tkInteger, 0, 2, 1, 1);
  Check('значення десяткового числа = 42', Token.NumberValue = 42);

  Token := ExpectToken(L, 'шістнадцяткове ціле', tkInteger, 3, 3, 1, 4);
  Check('значення $FF = 255', Token.NumberValue = 255);

  Token := ExpectToken(L, 'однобайтовий символьний літерал',
    tkCharacter, 7, 3, 1, 8);
  Check('значення символу Q', Token.NumberValue = Ord('Q'));

  Token := ExpectToken(L, 'після числа й символу настає EOF',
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

{ Дійсний літерал - окрема лексема tkReal; h-суфікс і `..` лишаються
  тим, чим були: шістнадцятковим цілим і діапазоном. }
procedure TestRealLiterals;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, RealLiteralSource, 24);
  Token := ExpectToken(L, 'дійсне 0.3', tkReal, 0, 3, 1, 1);
  Check('0.3 не має цілого значення', Token.NumberValue = 0);
  Token := ExpectToken(L, 'дійсне 1E9', tkReal, 4, 3, 1, 5);
  Token := ExpectToken(L, 'дійсне 1.6e-3', tkReal, 8, 6, 1, 9);
  Token := ExpectToken(L, '1E9h лишається шістнадцятковим цілим',
    tkInteger, 15, 4, 1, 16);
  Check('1E9h = $1E9', Token.NumberValue = 489);
  Token := ExpectToken(L, '0 у 0..7 лишається цілим', tkInteger, 20, 1, 1, 21);
  Token := ExpectToken(L, '.. у 0..7 лишається діапазоном', tkRange, 21, 2, 1, 22);
  Token := ExpectToken(L, '7 у 0..7 лишається цілим', tkInteger, 23, 1, 1, 24);
  Token := ExpectToken(L, 'після дійсних літералів настає EOF',
    tkEof, 24, 0, 1, 25);
end;

procedure TestPositions;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, PositionSource, 4);
  Token := ExpectToken(L, 'перший рядок', tkIdentifier, 0, 1, 1, 1);
  Token := ExpectToken(L, 'CRLF збільшує номер рядка один раз',
    tkIdentifier, 3, 1, 2, 1);
  Token := ExpectToken(L, 'EOF після CRLF',
    tkEof, 4, 0, 2, 2);
end;

procedure TestInvalidInput;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, BadSource, 1);
  Token := LexerNext(L);
  Check('невідомий символ відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leUnexpectedCharacter) and
    (L.ErrorOffset = 0) and (L.ErrorLine = 1) and (L.ErrorColumn = 1));

  LexerInit(L, OverflowSource, 20);
  Token := LexerNext(L);
  Check('переповнення QWord відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leIntegerOverflow));
end;

procedure TestDirectives;
var
  L: TLexer;
  Token: TToken;
begin
  { Вимкнені перевірки - no-op, ідентифікатор за ними читається далі. }
  LexerInit(L, OutModeSwitchSource, 29);
  Token := LexerNext(L);
  Check('{$modeswitch out} is rejected in the source profile',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, ResultModeSwitchSource, 32);
  Token := LexerNext(L);
  Check('{$modeswitch result} is rejected in the source profile',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, AdvancedRecordsSwitchSource, 41);
  Token := LexerNext(L);
  Check('{$modeswitch advancedrecords} is rejected in the source profile',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, FpcOutIdentifierSource, 30);
  Token := LexerNext(L);
  Token := LexerNext(L);
  Check('у чистому FPC out є звичайним ідентифікатором',
    (Token.Kind = tkIdentifier) and (Token.Offset = 12) and
    (Token.Length = 3) and (L.Error = leNone));

  LexerInit(L, ObjFpcOutModifierSource, 33);
  Token := LexerNext(L);
  Token := LexerNext(L);
  Check('явний ObjFPC зберігає модифікатор out',
    (Token.Kind = tkOut) and (Token.Offset = 15) and
    (Token.Length = 3) and (L.Error = leNone));

  LexerInit(L, QuietChecksSource, 11);
  Token := LexerNext(L);
  Check('{$Q-}{$R-} гасяться, ім''я далі читається',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (Token.Offset = 10) and (Token.Length = 1));

  { Увімкнені перевірки Кісточка не вміє - відмова, а не тиха губка. }
  LexerInit(L, LoudChecksSource, 6);
  Token := LexerNext(L);
  Check('{$Q+} відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, RangeChecksSource, 6);
  Token := LexerNext(L);
  Check('{$R+} відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  { Вимкнені перевірки, які підмножина справді виконує: стос, assert,
    коротке замикання. }
  LexerInit(L, '{$S-}{$C-}{$B-}A', 16);
  Token := LexerNext(L);
  Check('{$S-}{$C-}{$B-} гасяться, ім''я далі читається',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (Token.Offset = 15) and (Token.Length = 1));

  { Unsupported switches must not silently change language semantics:
    $T- changes typed @ semantics; $V- changes var-parameter checks. }
  LexerInit(L, '{$T-}A', 7);
  Token := LexerNext(L);
  Check('{$T-} відхиляється (типізований @)',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, '{$V-}A', 7);
  Token := LexerNext(L);
  Check('{$V-} відхиляється (перевірки var-рядків)',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  { Стеля вирівнювання запису: 1/2/4 приймаються й виставляють стан,
    DEFAULT повертає природне, інше число - відмова. }
  LexerInit(L, '{$PACKRECORDS 1}A', 17);
  Token := LexerNext(L);
  Check('{$PACKRECORDS 1} приймається і ставить стелю 1',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (L.PackRecords = 1) and (Token.Offset = 16) and (Token.Length = 1));

  LexerInit(L, '{$PACKRECORDS 4}{$PACKRECORDS DEFAULT}A', 39);
  Token := LexerNext(L);
  Check('{$PACKRECORDS DEFAULT} повертає природне вирівнювання',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (L.PackRecords = 0) and (Token.Offset = 38));

  LexerInit(L, '{$PACKRECORDS 3}A', 17);
  Token := LexerNext(L);
  Check('{$PACKRECORDS 3} відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));
end;

procedure TestEncoding;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, HighByteSource, 2);
  Token := LexerNext(L);
  Check('байт понад $7F не починає ім''я',
    (Token.Kind = tkInvalid) and (L.Error = leUnexpectedCharacter));

  LexerInit(L, Utf8CodePageSource, 17);
  Token := LexerNext(L);
  Check('{$codepage UTF8} гаситься, ім''я далі читається',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (Token.Offset = 16) and (Token.Length = 1));

  LexerInit(L, ForeignCodePageSource, 17);
  Token := LexerNext(L);
  Check('інша кодова сторінка відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));
end;

{ Рядковий літерал - байти, як у джерелі: 0x80..0xFF усередині лапок не
  перекодовуються. Перевіряємо саме це: токен покриває рівно введені байти, а
  буфер джерела після розбору побайтово той самий. }
procedure TestLiteralBytes;
var
  L: TLexer;
  Token: TToken;
  Src: array[0..255] of Char;
  Before: array[0..255] of Char;
  I, Total: LongInt;
  Same: Boolean;
begin
  { Лапка, усі 128 старших байтів, лапка. }
  Src[0] := #39;
  for I := 0 to 127 do
    Src[I + 1] := Char(Byte($80 + I));
  Src[129] := #39;
  Total := 130;
  for I := 0 to Total - 1 do
    Before[I] := Src[I];

  LexerInit(L, @Src[0], Total);
  Token := LexerNext(L);
  Check('літерал з усіма байтами 0x80..0xFF - один токен tkString',
    (Token.Kind = tkString) and (Token.Offset = 0) and
    (Token.Length = Total) and (L.Error = leNone));

  Same := True;
  for I := 0 to Total - 1 do
    if Src[I] <> Before[I] then
      Same := False;
  Check('байти літерала 0x80..0xFF не перекодовано', Same);

  { "Привіт" у UTF-8: 12 байтів між лапками. }
  Src[0] := #39;
  Src[1] := #$D0; Src[2] := #$9F; Src[3] := #$D1; Src[4] := #$80;
  Src[5] := #$D0; Src[6] := #$B8; Src[7] := #$D0; Src[8] := #$B2;
  Src[9] := #$D1; Src[10] := #$96; Src[11] := #$D1; Src[12] := #$82;
  Src[13] := #39;
  for I := 0 to 13 do
    Before[I] := Src[I];

  LexerInit(L, @Src[0], 14);
  Token := LexerNext(L);
  Check('"Привіт" у UTF-8 - літерал довжиною 14 байтів',
    (Token.Kind = tkString) and (Token.Offset = 0) and
    (Token.Length = 14) and (L.Error = leNone));

  Same := True;
  for I := 0 to 13 do
    if Src[I] <> Before[I] then
      Same := False;
  Check('"Привіт" лишається тими самими байтами', Same);
end;

procedure TestDefines;
const
  IfdefSource: PChar = '{$IFDEF WSM_KERNEL}A{$ELSE}B{$ENDIF}';
  DefineDirectiveSource: PChar =
    '{$DEFINE FROM_SOURCE}{$IFDEF FROM_SOURCE}A{$ELSE}B{$ENDIF}';
  InactiveDefineSource: PChar =
    '{$IFDEF NOPE}{$DEFINE INSIDE}{$ENDIF}{$IFDEF INSIDE}A{$ELSE}B{$ENDIF}';
var
  L: TLexer;
  Token: TToken;
begin
  { Без -d символ не визначений: IFDEF бере ELSE-гілку, як у FPC. }
  LexerResetDefines;
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('без -d IFDEF бере ELSE-гілку',
    (Token.Kind = tkIdentifier) and (Token.Offset = 27) and
    (Token.Length = 1) and (L.Error = leNone));

  { -dWSM_KERNEL робить символ визначеним: IFDEF бере гілку THEN. }
  LexerAddDefine('WSM_KERNEL');
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('-dWSM_KERNEL відкриває THEN-гілку IFDEF',
    (Token.Kind = tkIdentifier) and (Token.Offset = 19) and
    (Token.Length = 1) and (L.Error = leNone));

  { Регістр імені символу не має значення, як у FPC. }
  LexerResetDefines;
  LexerAddDefine('wsm_kernel');
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('ім''я символу порівнюється без урахування регістру',
    (Token.Kind = tkIdentifier) and (Token.Offset = 19));

  { Невідомий символ не визначений навіть після іншого -d. }
  LexerResetDefines;
  LexerAddDefine('SOMETHING_ELSE');
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('інший -d не вмикає WSM_KERNEL',
    (Token.Kind = tkIdentifier) and (Token.Offset = 27));
  LexerResetDefines;

  { Директива DEFINE у джерелі додає символ так само, як -dNAME. }
  LexerInit(L, DefineDirectiveSource, 58);
  Token := LexerNext(L);
  Check('директива DEFINE у джерелі вмикає IFDEF',
    (Token.Kind = tkIdentifier) and (Token.Offset = 41) and
    (Token.Length = 1) and (L.Error = leNone));

  { DEFINE у неактивній гілці IFDEF не виконується. }
  LexerResetDefines;
  LexerInit(L, InactiveDefineSource, 69);
  Token := LexerNext(L);
  Check('DEFINE у неактивній гілці не діє',
    (Token.Kind = tkIdentifier) and (Token.Offset = 60) and
    (Token.Length = 1) and (L.Error = leNone));
  LexerResetDefines;
end;

begin
  TestOperators;
  TestNumbersAndCharacter;
  TestHexSuffix;
  TestRealLiterals;
  TestPositions;
  TestInvalidInput;
  TestDirectives;
  TestEncoding;
  TestLiteralBytes;
  TestDefines;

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
 + 'modeswitch out}A';
  ResultModeSwitchSource: PChar = '{$mode fpc}{$modeswitch result}A';
  FpcOutIdentifierSource: PChar = '{$mode fpc}(out Name: LongInt)';
  ObjFpcOutModifierSource: PChar = '{$mode objfpc}(out Name: LongInt)';
  // Імена - лише ASCII; з директив кодування приймається тільки UTF8.
  HighByteSource: PChar = #$D0#$9F;
  Utf8CodePageSource: PChar = '{$codepage UTF8}A';
  ForeignCodePageSource: PChar = '{$codepage 1251}A';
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
  ExpectToken := LexerNext(L);
  Check(Name, (ExpectToken.Kind = Kind) and
    (ExpectToken.Offset = Offset) and (ExpectToken.Length = TokenLength) and
    (ExpectToken.Line = Line) and (ExpectToken.Column = Column));
  if (ExpectToken.Kind <> Kind) or (ExpectToken.Offset <> Offset) or
     (ExpectToken.Length <> TokenLength) or (ExpectToken.Line <> Line) or
     (ExpectToken.Column <> Column) then
  begin
    Write('  очікувалось kind/offset/length/line/column = ');
    Write(Ord(Kind), '/', Offset, '/', TokenLength, '/', Line, '/', Column);
    Write('; отримано ');
    Write(Ord(ExpectToken.Kind), '/', ExpectToken.Offset, '/', ExpectToken.Length, '/',
      ExpectToken.Line, '/', ExpectToken.Column);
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
    Token := ExpectToken(L, 'оператор має правильний тип і довжину',
      OperatorKinds[I], OperatorOffsets[I], OperatorLengths[I], 1,
      OperatorOffsets[I] + 1);
  Token := ExpectToken(L, 'після операторів настає EOF',
    tkEof, 48, 0, 1, 49);
end;

procedure TestNumbersAndCharacter;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, NumberAndCharacterSource, 10);

  Token := ExpectToken(L, 'десяткове ціле', tkInteger, 0, 2, 1, 1);
  Check('значення десяткового числа = 42', Token.NumberValue = 42);

  Token := ExpectToken(L, 'шістнадцяткове ціле', tkInteger, 3, 3, 1, 4);
  Check('значення $FF = 255', Token.NumberValue = 255);

  Token := ExpectToken(L, 'однобайтовий символьний літерал',
    tkCharacter, 7, 3, 1, 8);
  Check('значення символу Q', Token.NumberValue = Ord('Q'));

  Token := ExpectToken(L, 'після числа й символу настає EOF',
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

{ Дійсний літерал - окрема лексема tkReal; h-суфікс і `..` лишаються
  тим, чим були: шістнадцятковим цілим і діапазоном. }
procedure TestRealLiterals;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, RealLiteralSource, 24);
  Token := ExpectToken(L, 'дійсне 0.3', tkReal, 0, 3, 1, 1);
  Check('0.3 не має цілого значення', Token.NumberValue = 0);
  Token := ExpectToken(L, 'дійсне 1E9', tkReal, 4, 3, 1, 5);
  Token := ExpectToken(L, 'дійсне 1.6e-3', tkReal, 8, 6, 1, 9);
  Token := ExpectToken(L, '1E9h лишається шістнадцятковим цілим',
    tkInteger, 15, 4, 1, 16);
  Check('1E9h = $1E9', Token.NumberValue = 489);
  Token := ExpectToken(L, '0 у 0..7 лишається цілим', tkInteger, 20, 1, 1, 21);
  Token := ExpectToken(L, '.. у 0..7 лишається діапазоном', tkRange, 21, 2, 1, 22);
  Token := ExpectToken(L, '7 у 0..7 лишається цілим', tkInteger, 23, 1, 1, 24);
  Token := ExpectToken(L, 'після дійсних літералів настає EOF',
    tkEof, 24, 0, 1, 25);
end;

procedure TestPositions;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, PositionSource, 4);
  Token := ExpectToken(L, 'перший рядок', tkIdentifier, 0, 1, 1, 1);
  Token := ExpectToken(L, 'CRLF збільшує номер рядка один раз',
    tkIdentifier, 3, 1, 2, 1);
  Token := ExpectToken(L, 'EOF після CRLF',
    tkEof, 4, 0, 2, 2);
end;

procedure TestInvalidInput;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, BadSource, 1);
  Token := LexerNext(L);
  Check('невідомий символ відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leUnexpectedCharacter) and
    (L.ErrorOffset = 0) and (L.ErrorLine = 1) and (L.ErrorColumn = 1));

  LexerInit(L, OverflowSource, 20);
  Token := LexerNext(L);
  Check('переповнення QWord відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leIntegerOverflow));
end;

procedure TestDirectives;
var
  L: TLexer;
  Token: TToken;
begin
  { Вимкнені перевірки - no-op, ідентифікатор за ними читається далі. }
  LexerInit(L, OutModeSwitchSource, 29);
  Token := LexerNext(L);
  Check('{$modeswitch out} is rejected in the source profile',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, ResultModeSwitchSource, 32);
  Token := LexerNext(L);
  Check('{$modeswitch result} is rejected in the source profile',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, AdvancedRecordsSwitchSource, 41);
  Token := LexerNext(L);
  Check('{$modeswitch advancedrecords} is rejected in the source profile',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, FpcOutIdentifierSource, 30);
  Token := LexerNext(L);
  Token := LexerNext(L);
  Check('у чистому FPC out є звичайним ідентифікатором',
    (Token.Kind = tkIdentifier) and (Token.Offset = 12) and
    (Token.Length = 3) and (L.Error = leNone));

  LexerInit(L, ObjFpcOutModifierSource, 33);
  Token := LexerNext(L);
  Token := LexerNext(L);
  Check('явний ObjFPC зберігає модифікатор out',
    (Token.Kind = tkOut) and (Token.Offset = 15) and
    (Token.Length = 3) and (L.Error = leNone));

  LexerInit(L, QuietChecksSource, 11);
  Token := LexerNext(L);
  Check('{$Q-}{$R-} гасяться, ім''я далі читається',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (Token.Offset = 10) and (Token.Length = 1));

  { Увімкнені перевірки Кісточка не вміє - відмова, а не тиха губка. }
  LexerInit(L, LoudChecksSource, 6);
  Token := LexerNext(L);
  Check('{$Q+} відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, RangeChecksSource, 6);
  Token := LexerNext(L);
  Check('{$R+} відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  { Вимкнені перевірки, які підмножина справді виконує: стос, assert,
    коротке замикання. }
  LexerInit(L, '{$S-}{$C-}{$B-}A', 16);
  Token := LexerNext(L);
  Check('{$S-}{$C-}{$B-} гасяться, ім''я далі читається',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (Token.Offset = 15) and (Token.Length = 1));

  { Unsupported switches must not silently change language semantics:
    $T- changes typed @ semantics; $V- changes var-parameter checks. }
  LexerInit(L, '{$T-}A', 7);
  Token := LexerNext(L);
  Check('{$T-} відхиляється (типізований @)',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, '{$V-}A', 7);
  Token := LexerNext(L);
  Check('{$V-} відхиляється (перевірки var-рядків)',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  { Стеля вирівнювання запису: 1/2/4 приймаються й виставляють стан,
    DEFAULT повертає природне, інше число - відмова. }
  LexerInit(L, '{$PACKRECORDS 1}A', 17);
  Token := LexerNext(L);
  Check('{$PACKRECORDS 1} приймається і ставить стелю 1',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (L.PackRecords = 1) and (Token.Offset = 16) and (Token.Length = 1));

  LexerInit(L, '{$PACKRECORDS 4}{$PACKRECORDS DEFAULT}A', 39);
  Token := LexerNext(L);
  Check('{$PACKRECORDS DEFAULT} повертає природне вирівнювання',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (L.PackRecords = 0) and (Token.Offset = 38));

  LexerInit(L, '{$PACKRECORDS 3}A', 17);
  Token := LexerNext(L);
  Check('{$PACKRECORDS 3} відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));
end;

procedure TestEncoding;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, HighByteSource, 2);
  Token := LexerNext(L);
  Check('байт понад $7F не починає ім''я',
    (Token.Kind = tkInvalid) and (L.Error = leUnexpectedCharacter));

  LexerInit(L, Utf8CodePageSource, 17);
  Token := LexerNext(L);
  Check('{$codepage UTF8} гаситься, ім''я далі читається',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (Token.Offset = 16) and (Token.Length = 1));

  LexerInit(L, ForeignCodePageSource, 17);
  Token := LexerNext(L);
  Check('інша кодова сторінка відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));
end;

{ Рядковий літерал - байти, як у джерелі: 0x80..0xFF усередині лапок не
  перекодовуються. Перевіряємо саме це: токен покриває рівно введені байти, а
  буфер джерела після розбору побайтово той самий. }
procedure TestLiteralBytes;
var
  L: TLexer;
  Token: TToken;
  Src: array[0..255] of Char;
  Before: array[0..255] of Char;
  I, Total: LongInt;
  Same: Boolean;
begin
  { Лапка, усі 128 старших байтів, лапка. }
  Src[0] := #39;
  for I := 0 to 127 do
    Src[I + 1] := Char(Byte($80 + I));
  Src[129] := #39;
  Total := 130;
  for I := 0 to Total - 1 do
    Before[I] := Src[I];

  LexerInit(L, @Src[0], Total);
  Token := LexerNext(L);
  Check('літерал з усіма байтами 0x80..0xFF - один токен tkString',
    (Token.Kind = tkString) and (Token.Offset = 0) and
    (Token.Length = Total) and (L.Error = leNone));

  Same := True;
  for I := 0 to Total - 1 do
    if Src[I] <> Before[I] then
      Same := False;
  Check('байти літерала 0x80..0xFF не перекодовано', Same);

  { "Привіт" у UTF-8: 12 байтів між лапками. }
  Src[0] := #39;
  Src[1] := #$D0; Src[2] := #$9F; Src[3] := #$D1; Src[4] := #$80;
  Src[5] := #$D0; Src[6] := #$B8; Src[7] := #$D0; Src[8] := #$B2;
  Src[9] := #$D1; Src[10] := #$96; Src[11] := #$D1; Src[12] := #$82;
  Src[13] := #39;
  for I := 0 to 13 do
    Before[I] := Src[I];

  LexerInit(L, @Src[0], 14);
  Token := LexerNext(L);
  Check('"Привіт" у UTF-8 - літерал довжиною 14 байтів',
    (Token.Kind = tkString) and (Token.Offset = 0) and
    (Token.Length = 14) and (L.Error = leNone));

  Same := True;
  for I := 0 to 13 do
    if Src[I] <> Before[I] then
      Same := False;
  Check('"Привіт" лишається тими самими байтами', Same);
end;

procedure TestDefines;
const
  IfdefSource: PChar = '{$IFDEF WSM_KERNEL}A{$ELSE}B{$ENDIF}';
  DefineDirectiveSource: PChar =
    '{$DEFINE FROM_SOURCE}{$IFDEF FROM_SOURCE}A{$ELSE}B{$ENDIF}';
  InactiveDefineSource: PChar =
    '{$IFDEF NOPE}{$DEFINE INSIDE}{$ENDIF}{$IFDEF INSIDE}A{$ELSE}B{$ENDIF}';
var
  L: TLexer;
  Token: TToken;
begin
  { Без -d символ не визначений: IFDEF бере ELSE-гілку, як у FPC. }
  LexerResetDefines;
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('без -d IFDEF бере ELSE-гілку',
    (Token.Kind = tkIdentifier) and (Token.Offset = 27) and
    (Token.Length = 1) and (L.Error = leNone));

  { -dWSM_KERNEL робить символ визначеним: IFDEF бере гілку THEN. }
  LexerAddDefine('WSM_KERNEL');
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('-dWSM_KERNEL відкриває THEN-гілку IFDEF',
    (Token.Kind = tkIdentifier) and (Token.Offset = 19) and
    (Token.Length = 1) and (L.Error = leNone));

  { Регістр імені символу не має значення, як у FPC. }
  LexerResetDefines;
  LexerAddDefine('wsm_kernel');
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('ім''я символу порівнюється без урахування регістру',
    (Token.Kind = tkIdentifier) and (Token.Offset = 19));

  { Невідомий символ не визначений навіть після іншого -d. }
  LexerResetDefines;
  LexerAddDefine('SOMETHING_ELSE');
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('інший -d не вмикає WSM_KERNEL',
    (Token.Kind = tkIdentifier) and (Token.Offset = 27));
  LexerResetDefines;

  { Директива DEFINE у джерелі додає символ так само, як -dNAME. }
  LexerInit(L, DefineDirectiveSource, 58);
  Token := LexerNext(L);
  Check('директива DEFINE у джерелі вмикає IFDEF',
    (Token.Kind = tkIdentifier) and (Token.Offset = 41) and
    (Token.Length = 1) and (L.Error = leNone));

  { DEFINE у неактивній гілці IFDEF не виконується. }
  LexerResetDefines;
  LexerInit(L, InactiveDefineSource, 69);
  Token := LexerNext(L);
  Check('DEFINE у неактивній гілці не діє',
    (Token.Kind = tkIdentifier) and (Token.Offset = 60) and
    (Token.Length = 1) and (L.Error = leNone));
  LexerResetDefines;
end;

begin
  TestOperators;
  TestNumbersAndCharacter;
  TestHexSuffix;
  TestRealLiterals;
  TestPositions;
  TestInvalidInput;
  TestDirectives;
  TestEncoding;
  TestLiteralBytes;
  TestDefines;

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
 + 'modeswitch advancedrecords}A';
  OutModeSwitchSource: PChar = '{$mode fpc}{$modeswitch out}A';
  ResultModeSwitchSource: PChar = '{$mode fpc}{$modeswitch result}A';
  FpcOutIdentifierSource: PChar = '{$mode fpc}(out Name: LongInt)';
  ObjFpcOutModifierSource: PChar = '{$mode objfpc}(out Name: LongInt)';
  // Імена - лише ASCII; з директив кодування приймається тільки UTF8.
  HighByteSource: PChar = #$D0#$9F;
  Utf8CodePageSource: PChar = '{$codepage UTF8}A';
  ForeignCodePageSource: PChar = '{$codepage 1251}A';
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
  ExpectToken := LexerNext(L);
  Check(Name, (ExpectToken.Kind = Kind) and
    (ExpectToken.Offset = Offset) and (ExpectToken.Length = TokenLength) and
    (ExpectToken.Line = Line) and (ExpectToken.Column = Column));
  if (ExpectToken.Kind <> Kind) or (ExpectToken.Offset <> Offset) or
     (ExpectToken.Length <> TokenLength) or (ExpectToken.Line <> Line) or
     (ExpectToken.Column <> Column) then
  begin
    Write('  очікувалось kind/offset/length/line/column = ');
    Write(Ord(Kind), '/', Offset, '/', TokenLength, '/', Line, '/', Column);
    Write('; отримано ');
    Write(Ord(ExpectToken.Kind), '/', ExpectToken.Offset, '/', ExpectToken.Length, '/',
      ExpectToken.Line, '/', ExpectToken.Column);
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
    Token := ExpectToken(L, 'оператор має правильний тип і довжину',
      OperatorKinds[I], OperatorOffsets[I], OperatorLengths[I], 1,
      OperatorOffsets[I] + 1);
  Token := ExpectToken(L, 'після операторів настає EOF',
    tkEof, 48, 0, 1, 49);
end;

procedure TestNumbersAndCharacter;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, NumberAndCharacterSource, 10);

  Token := ExpectToken(L, 'десяткове ціле', tkInteger, 0, 2, 1, 1);
  Check('значення десяткового числа = 42', Token.NumberValue = 42);

  Token := ExpectToken(L, 'шістнадцяткове ціле', tkInteger, 3, 3, 1, 4);
  Check('значення $FF = 255', Token.NumberValue = 255);

  Token := ExpectToken(L, 'однобайтовий символьний літерал',
    tkCharacter, 7, 3, 1, 8);
  Check('значення символу Q', Token.NumberValue = Ord('Q'));

  Token := ExpectToken(L, 'після числа й символу настає EOF',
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

{ Дійсний літерал - окрема лексема tkReal; h-суфікс і `..` лишаються
  тим, чим були: шістнадцятковим цілим і діапазоном. }
procedure TestRealLiterals;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, RealLiteralSource, 24);
  Token := ExpectToken(L, 'дійсне 0.3', tkReal, 0, 3, 1, 1);
  Check('0.3 не має цілого значення', Token.NumberValue = 0);
  Token := ExpectToken(L, 'дійсне 1E9', tkReal, 4, 3, 1, 5);
  Token := ExpectToken(L, 'дійсне 1.6e-3', tkReal, 8, 6, 1, 9);
  Token := ExpectToken(L, '1E9h лишається шістнадцятковим цілим',
    tkInteger, 15, 4, 1, 16);
  Check('1E9h = $1E9', Token.NumberValue = 489);
  Token := ExpectToken(L, '0 у 0..7 лишається цілим', tkInteger, 20, 1, 1, 21);
  Token := ExpectToken(L, '.. у 0..7 лишається діапазоном', tkRange, 21, 2, 1, 22);
  Token := ExpectToken(L, '7 у 0..7 лишається цілим', tkInteger, 23, 1, 1, 24);
  Token := ExpectToken(L, 'після дійсних літералів настає EOF',
    tkEof, 24, 0, 1, 25);
end;

procedure TestPositions;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, PositionSource, 4);
  Token := ExpectToken(L, 'перший рядок', tkIdentifier, 0, 1, 1, 1);
  Token := ExpectToken(L, 'CRLF збільшує номер рядка один раз',
    tkIdentifier, 3, 1, 2, 1);
  Token := ExpectToken(L, 'EOF після CRLF',
    tkEof, 4, 0, 2, 2);
end;

procedure TestInvalidInput;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, BadSource, 1);
  Token := LexerNext(L);
  Check('невідомий символ відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leUnexpectedCharacter) and
    (L.ErrorOffset = 0) and (L.ErrorLine = 1) and (L.ErrorColumn = 1));

  LexerInit(L, OverflowSource, 20);
  Token := LexerNext(L);
  Check('переповнення QWord відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leIntegerOverflow));
end;

procedure TestDirectives;
var
  L: TLexer;
  Token: TToken;
begin
  { Вимкнені перевірки - no-op, ідентифікатор за ними читається далі. }
  LexerInit(L, OutModeSwitchSource, 29);
  Token := LexerNext(L);
  Check('{$modeswitch out} is rejected in the source profile',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, ResultModeSwitchSource, 32);
  Token := LexerNext(L);
  Check('{$modeswitch result} is rejected in the source profile',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, AdvancedRecordsSwitchSource, 41);
  Token := LexerNext(L);
  Check('{$modeswitch advancedrecords} is rejected in the source profile',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, FpcOutIdentifierSource, 30);
  Token := LexerNext(L);
  Token := LexerNext(L);
  Check('у чистому FPC out є звичайним ідентифікатором',
    (Token.Kind = tkIdentifier) and (Token.Offset = 12) and
    (Token.Length = 3) and (L.Error = leNone));

  LexerInit(L, ObjFpcOutModifierSource, 33);
  Token := LexerNext(L);
  Token := LexerNext(L);
  Check('явний ObjFPC зберігає модифікатор out',
    (Token.Kind = tkOut) and (Token.Offset = 15) and
    (Token.Length = 3) and (L.Error = leNone));

  LexerInit(L, QuietChecksSource, 11);
  Token := LexerNext(L);
  Check('{$Q-}{$R-} гасяться, ім''я далі читається',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (Token.Offset = 10) and (Token.Length = 1));

  { Увімкнені перевірки Кісточка не вміє - відмова, а не тиха губка. }
  LexerInit(L, LoudChecksSource, 6);
  Token := LexerNext(L);
  Check('{$Q+} відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, RangeChecksSource, 6);
  Token := LexerNext(L);
  Check('{$R+} відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  { Вимкнені перевірки, які підмножина справді виконує: стос, assert,
    коротке замикання. }
  LexerInit(L, '{$S-}{$C-}{$B-}A', 16);
  Token := LexerNext(L);
  Check('{$S-}{$C-}{$B-} гасяться, ім''я далі читається',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (Token.Offset = 15) and (Token.Length = 1));

  { Unsupported switches must not silently change language semantics:
    $T- changes typed @ semantics; $V- changes var-parameter checks. }
  LexerInit(L, '{$T-}A', 7);
  Token := LexerNext(L);
  Check('{$T-} відхиляється (типізований @)',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  LexerInit(L, '{$V-}A', 7);
  Token := LexerNext(L);
  Check('{$V-} відхиляється (перевірки var-рядків)',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));

  { Стеля вирівнювання запису: 1/2/4 приймаються й виставляють стан,
    DEFAULT повертає природне, інше число - відмова. }
  LexerInit(L, '{$PACKRECORDS 1}A', 17);
  Token := LexerNext(L);
  Check('{$PACKRECORDS 1} приймається і ставить стелю 1',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (L.PackRecords = 1) and (Token.Offset = 16) and (Token.Length = 1));

  LexerInit(L, '{$PACKRECORDS 4}{$PACKRECORDS DEFAULT}A', 39);
  Token := LexerNext(L);
  Check('{$PACKRECORDS DEFAULT} повертає природне вирівнювання',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (L.PackRecords = 0) and (Token.Offset = 38));

  LexerInit(L, '{$PACKRECORDS 3}A', 17);
  Token := LexerNext(L);
  Check('{$PACKRECORDS 3} відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));
end;

procedure TestEncoding;
var
  L: TLexer;
  Token: TToken;
begin
  LexerInit(L, HighByteSource, 2);
  Token := LexerNext(L);
  Check('байт понад $7F не починає ім''я',
    (Token.Kind = tkInvalid) and (L.Error = leUnexpectedCharacter));

  LexerInit(L, Utf8CodePageSource, 17);
  Token := LexerNext(L);
  Check('{$codepage UTF8} гаситься, ім''я далі читається',
    (Token.Kind = tkIdentifier) and (L.Error = leNone) and
    (Token.Offset = 16) and (Token.Length = 1));

  LexerInit(L, ForeignCodePageSource, 17);
  Token := LexerNext(L);
  Check('інша кодова сторінка відхиляється',
    (Token.Kind = tkInvalid) and (L.Error = leCompilerDirective));
end;

{ Рядковий літерал - байти, як у джерелі: 0x80..0xFF усередині лапок не
  перекодовуються. Перевіряємо саме це: токен покриває рівно введені байти, а
  буфер джерела після розбору побайтово той самий. }
procedure TestLiteralBytes;
var
  L: TLexer;
  Token: TToken;
  Src: array[0..255] of Char;
  Before: array[0..255] of Char;
  I, Total: LongInt;
  Same: Boolean;
begin
  { Лапка, усі 128 старших байтів, лапка. }
  Src[0] := #39;
  for I := 0 to 127 do
    Src[I + 1] := Char(Byte($80 + I));
  Src[129] := #39;
  Total := 130;
  for I := 0 to Total - 1 do
    Before[I] := Src[I];

  LexerInit(L, @Src[0], Total);
  Token := LexerNext(L);
  Check('літерал з усіма байтами 0x80..0xFF - один токен tkString',
    (Token.Kind = tkString) and (Token.Offset = 0) and
    (Token.Length = Total) and (L.Error = leNone));

  Same := True;
  for I := 0 to Total - 1 do
    if Src[I] <> Before[I] then
      Same := False;
  Check('байти літерала 0x80..0xFF не перекодовано', Same);

  { "Привіт" у UTF-8: 12 байтів між лапками. }
  Src[0] := #39;
  Src[1] := #$D0; Src[2] := #$9F; Src[3] := #$D1; Src[4] := #$80;
  Src[5] := #$D0; Src[6] := #$B8; Src[7] := #$D0; Src[8] := #$B2;
  Src[9] := #$D1; Src[10] := #$96; Src[11] := #$D1; Src[12] := #$82;
  Src[13] := #39;
  for I := 0 to 13 do
    Before[I] := Src[I];

  LexerInit(L, @Src[0], 14);
  Token := LexerNext(L);
  Check('"Привіт" у UTF-8 - літерал довжиною 14 байтів',
    (Token.Kind = tkString) and (Token.Offset = 0) and
    (Token.Length = 14) and (L.Error = leNone));

  Same := True;
  for I := 0 to 13 do
    if Src[I] <> Before[I] then
      Same := False;
  Check('"Привіт" лишається тими самими байтами', Same);
end;

procedure TestDefines;
const
  IfdefSource: PChar = '{$IFDEF WSM_KERNEL}A{$ELSE}B{$ENDIF}';
  DefineDirectiveSource: PChar =
    '{$DEFINE FROM_SOURCE}{$IFDEF FROM_SOURCE}A{$ELSE}B{$ENDIF}';
  InactiveDefineSource: PChar =
    '{$IFDEF NOPE}{$DEFINE INSIDE}{$ENDIF}{$IFDEF INSIDE}A{$ELSE}B{$ENDIF}';
var
  L: TLexer;
  Token: TToken;
begin
  { Без -d символ не визначений: IFDEF бере ELSE-гілку, як у FPC. }
  LexerResetDefines;
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('без -d IFDEF бере ELSE-гілку',
    (Token.Kind = tkIdentifier) and (Token.Offset = 27) and
    (Token.Length = 1) and (L.Error = leNone));

  { -dWSM_KERNEL робить символ визначеним: IFDEF бере гілку THEN. }
  LexerAddDefine('WSM_KERNEL');
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('-dWSM_KERNEL відкриває THEN-гілку IFDEF',
    (Token.Kind = tkIdentifier) and (Token.Offset = 19) and
    (Token.Length = 1) and (L.Error = leNone));

  { Регістр імені символу не має значення, як у FPC. }
  LexerResetDefines;
  LexerAddDefine('wsm_kernel');
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('ім''я символу порівнюється без урахування регістру',
    (Token.Kind = tkIdentifier) and (Token.Offset = 19));

  { Невідомий символ не визначений навіть після іншого -d. }
  LexerResetDefines;
  LexerAddDefine('SOMETHING_ELSE');
  LexerInit(L, IfdefSource, 36);
  Token := LexerNext(L);
  Check('інший -d не вмикає WSM_KERNEL',
    (Token.Kind = tkIdentifier) and (Token.Offset = 27));
  LexerResetDefines;

  { Директива DEFINE у джерелі додає символ так само, як -dNAME. }
  LexerInit(L, DefineDirectiveSource, 58);
  Token := LexerNext(L);
  Check('директива DEFINE у джерелі вмикає IFDEF',
    (Token.Kind = tkIdentifier) and (Token.Offset = 41) and
    (Token.Length = 1) and (L.Error = leNone));

  { DEFINE у неактивній гілці IFDEF не виконується. }
  LexerResetDefines;
  LexerInit(L, InactiveDefineSource, 69);
  Token := LexerNext(L);
  Check('DEFINE у неактивній гілці не діє',
    (Token.Kind = tkIdentifier) and (Token.Offset = 60) and
    (Token.Length = 1) and (L.Error = leNone));
  LexerResetDefines;
end;

begin
  TestOperators;
  TestNumbersAndCharacter;
  TestHexSuffix;
  TestRealLiterals;
  TestPositions;
  TestInvalidInput;
  TestDirectives;
  TestEncoding;
  TestLiteralBytes;
  TestDefines;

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
