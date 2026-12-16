{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Кісточка: лексичний аналізатор строгого Pascal nucleus.
  Лише статична пам'ять і System; без SysUtils, Classes, рядків чи винятків. }

unit kistochka_lexer;

{$mode objfpc}{$H-}{$J-}

interface

type
  TTokenKind = (
    tkInvalid, tkEof, tkIdentifier, tkInteger, tkCharacter,
    tkProgram, tkUnit, tkInterface, tkImplementation, tkUses,
    tkConst, tkType, tkVar, tkOut, tkProcedure, tkFunction,
    tkBegin, tkEnd, tkIf, tkThen, tkElse, tkCase, tkOf,
    tkWhile, tkDo, tkFor, tkTo, tkDownto, tkRepeat, tkUntil,
    tkArray, tkRecord, tkPacked, tkAsm,
    tkNot, tkAnd, tkOr, tkXor, tkShl, tkShr, tkDiv, tkMod,
    tkByte, tkWord, tkLongWord, tkQWord, tkLongInt, tkInt64,
    tkBoolean, tkChar, tkPointer, tkPtrUInt,
    tkTrue, tkFalse, tkNil,
    tkForbidden,
    tkPlus, tkMinus, tkStar, tkSlash,
    tkEqual, tkNotEqual, tkLess, tkLessEqual, tkGreater, tkGreaterEqual,
    tkAssign, tkColon, tkSemicolon, tkComma, tkDot, tkRange,
    tkLParen, tkRParen, tkLBracket, tkRBracket, tkCaret, tkAt
  );

  TLexError = (
    leNone,
    leInvalidSource,
    leUnexpectedCharacter,
    leUnterminatedComment,
    leCompilerDirective,
    leBadCharacterLiteral,
    leUnterminatedCharacter,
    leIntegerOverflow
  );

  TToken = record
    Kind: TTokenKind;
    Offset: LongInt;
    Length: LongInt;
    Line: LongInt;
    Column: LongInt;
    NumberValue: QWord;
  end;

  TLexer = record
    Source: PChar;
    SourceLength: LongInt;
    Offset: LongInt;
    Line: LongInt;
    Column: LongInt;
    Error: TLexError;
    ErrorOffset: LongInt;
    ErrorLine: LongInt;
    ErrorColumn: LongInt;
    AsmModeIntel: Boolean;
  end;

procedure LexerInit(var L: TLexer; Source: PChar; SourceLength: LongInt);
function LexerNext(var L: TLexer): TToken;

implementation

procedure LexerInit(var L: TLexer; Source: PChar; SourceLength: LongInt);
begin
  L.Source := Source;
  L.SourceLength := SourceLength;
  L.Offset := 0;
  L.Line := 1;
  L.Column := 1;
  L.Error := leNone;
  L.ErrorOffset := 0;
  L.ErrorLine := 1;
  L.ErrorColumn := 1;
  L.AsmModeIntel := False;
  if (SourceLength < 0) or ((SourceLength > 0) and (Source = nil)) then
  begin
    L.Error := leInvalidSource;
    L.ErrorOffset := 0;
    L.ErrorLine := 1;
    L.ErrorColumn := 1;
  end;
end;

function At(const L: TLexer; Delta: LongInt): Char;
var
  I: LongInt;
begin
  I := L.Offset + Delta;
  if (L.Source = nil) or (I < 0) or (I >= L.SourceLength) then
    Result := #0
  else
    Result := L.Source[I];
end;

procedure Advance(var L: TLexer);
var
  C: Char;
begin
  if (L.Source = nil) or (L.Offset >= L.SourceLength) then
    Exit;

  C := L.Source[L.Offset];
  L.Offset := L.Offset + 1;
  if C = #10 then
  begin
    L.Line := L.Line + 1;
    L.Column := 1;
  end
  else if C = #13 then
  begin
    if At(L, 0) <> #10 then
      L.Line := L.Line + 1;
    L.Column := 1;
  end
  else
    L.Column := L.Column + 1;
end;

procedure SetLexError(var L: TLexer; Error: TLexError);
begin
  if L.Error <> leNone then
    Exit;
  L.Error := Error;
  L.ErrorOffset := L.Offset;
  L.ErrorLine := L.Line;
  L.ErrorColumn := L.Column;
end;

function IsSpace(C: Char): Boolean;
begin
  Result := (C = ' ') or (C = #9) or (C = #10) or (C = #13);
end;

function IsDigit(C: Char): Boolean;
begin
  Result := (C >= '0') and (C <= '9');
end;

function IsHexDigit(C: Char): Boolean;
begin
  Result := IsDigit(C) or ((C >= 'a') and (C <= 'f')) or
    ((C >= 'A') and (C <= 'F'));
end;

function HexValue(C: Char): LongInt;
begin
  if IsDigit(C) then
    Result := Ord(C) - Ord('0')
  else if (C >= 'a') and (C <= 'f') then
    Result := Ord(C) - Ord('a') + 10
  else
    Result := Ord(C) - Ord('A') + 10;
end;

function IsIdentifierStart(C: Char): Boolean;
begin
  Result := ((C >= 'a') and (C <= 'z')) or
    ((C >= 'A') and (C <= 'Z')) or (C = '_');
end;

function IsIdentifierPart(C: Char): Boolean;
begin
  Result := IsIdentifierStart(C) or IsDigit(C);
end;

{ Скінченний список директив, які не змінюють граматику підмножини.
  Декларація codepage UTF8 потрібна для джерел ядра з українськими коментарями.
  Умовна компіляція, include та асемблерні директиви лишаються забороненими. }
function IsSupportedDirective(const L: TLexer): Boolean;
const
  Allowed: array[0..6] of PChar =
    ('{$mode objfpc}', '{$H+}', '{$H-}', '{$J+}', '{$J-}',
     '{$codepage UTF8}', '{$asmmode intel}');
var
  I, J: LongInt;
begin
  for I := Low(Allowed) to High(Allowed) do
  begin
    J := 0;
    while (Allowed[I][J] <> #0) and (At(L, J) = Allowed[I][J]) do
      Inc(J);
    if Allowed[I][J] = #0 then
      Exit(True);
  end;
  Result := False;
end;

function IsIntelAsmModeDirective(const L: TLexer): Boolean;
const
  Directive: PChar = '{$asmmode intel}';
var
  I: LongInt;
begin
  I := 0;
  while Directive[I] <> #0 do
  begin
    if At(L, I) <> Directive[I] then
      Exit(False);
    Inc(I);
  end;
  Result := True;
end;

procedure SkipTrivia(var L: TLexer);
var
  Depth: LongInt;
  KeepSkipping: Boolean;
begin
  KeepSkipping := True;
  while (L.Error = leNone) and (L.Offset < L.SourceLength) and
    KeepSkipping do
  begin
    if IsSpace(At(L, 0)) then
      Advance(L)
    else if (At(L, 0) = '/') and (At(L, 1) = '/') then
    begin
      Advance(L);
      Advance(L);
      while (L.Offset < L.SourceLength) and
        (At(L, 0) <> #10) and (At(L, 0) <> #13) do
        Advance(L);
    end
    else if At(L, 0) = '{' then
    begin
      if (At(L, 1) = '$') and not IsSupportedDirective(L) then
        SetLexError(L, leCompilerDirective)
      else
      begin
        if IsIntelAsmModeDirective(L) then
          L.AsmModeIntel := True;
        Advance(L);
        while (L.Offset < L.SourceLength) and (At(L, 0) <> '}') do
          Advance(L);
        if At(L, 0) <> '}' then
          SetLexError(L, leUnterminatedComment)
        else
          Advance(L);
      end;
    end
    else if (At(L, 0) = '(') and (At(L, 1) = '*') then
    begin
      { Pascal compiler directives also use the (*$...*) comment form. }
      if At(L, 2) = '$' then
        SetLexError(L, leCompilerDirective)
      else
      begin
        Advance(L);
        Advance(L);
        Depth := 1;
        while (L.Offset < L.SourceLength) and (Depth > 0) do
        begin
          if (At(L, 0) = '(') and (At(L, 1) = '*') then
          begin
            Depth := Depth + 1;
            Advance(L);
            Advance(L);
          end
          else if (At(L, 0) = '*') and (At(L, 1) = ')') then
          begin
            Depth := Depth - 1;
            Advance(L);
            Advance(L);
          end
          else
            Advance(L);
        end;
        if Depth <> 0 then
          SetLexError(L, leUnterminatedComment);
      end;
    end
    else
      KeepSkipping := False;
  end;
end;

function WordIsAt(const L: TLexer; StartAt, WordLength: LongInt;
  Word: PChar): Boolean;
var
  I, ExpectedLength: LongInt;
  A, B: Char;
begin
  Result := False;
  ExpectedLength := 0;
  while Word[ExpectedLength] <> #0 do
    ExpectedLength := ExpectedLength + 1;
  if WordLength <> ExpectedLength then
    Exit;
  for I := 0 to WordLength - 1 do
  begin
    A := L.Source[StartAt + I];
    B := Word[I];
    if (A >= 'A') and (A <= 'Z') then
      A := Chr(Ord(A) + 32);
    if (B >= 'A') and (B <= 'Z') then
      B := Chr(Ord(B) + 32);
    if A <> B then
      Exit;
  end;
  Result := True;
end;

function KeywordKind(const L: TLexer; StartAt, WordLength: LongInt): TTokenKind;
begin
  Result := tkIdentifier;
  if WordIsAt(L, StartAt, WordLength, 'program') then Result := tkProgram
  else if WordIsAt(L, StartAt, WordLength, 'unit') then Result := tkUnit
  else if WordIsAt(L, StartAt, WordLength, 'interface') then Result := tkInterface
  else if WordIsAt(L, StartAt, WordLength, 'implementation') then Result := tkImplementation
  else if WordIsAt(L, StartAt, WordLength, 'uses') then Result := tkUses
  else if WordIsAt(L, StartAt, WordLength, 'const') then Result := tkConst
  else if WordIsAt(L, StartAt, WordLength, 'type') then Result := tkType
  else if WordIsAt(L, StartAt, WordLength, 'var') then Result := tkVar
  else if WordIsAt(L, StartAt, WordLength, 'out') then Result := tkOut
  else if WordIsAt(L, StartAt, WordLength, 'procedure') then Result := tkProcedure
  else if WordIsAt(L, StartAt, WordLength, 'function') then Result := tkFunction
  else if WordIsAt(L, StartAt, WordLength, 'begin') then Result := tkBegin
  else if WordIsAt(L, StartAt, WordLength, 'end') then Result := tkEnd
  else if WordIsAt(L, StartAt, WordLength, 'if') then Result := tkIf
  else if WordIsAt(L, StartAt, WordLength, 'then') then Result := tkThen
  else if WordIsAt(L, StartAt, WordLength, 'else') then Result := tkElse
  else if WordIsAt(L, StartAt, WordLength, 'case') then Result := tkCase
  else if WordIsAt(L, StartAt, WordLength, 'of') then Result := tkOf
  else if WordIsAt(L, StartAt, WordLength, 'while') then Result := tkWhile
  else if WordIsAt(L, StartAt, WordLength, 'do') then Result := tkDo
  else if WordIsAt(L, StartAt, WordLength, 'for') then Result := tkFor
  else if WordIsAt(L, StartAt, WordLength, 'to') then Result := tkTo
  else if WordIsAt(L, StartAt, WordLength, 'downto') then Result := tkDownto
  else if WordIsAt(L, StartAt, WordLength, 'repeat') then Result := tkRepeat
  else if WordIsAt(L, StartAt, WordLength, 'until') then Result := tkUntil
  else if WordIsAt(L, StartAt, WordLength, 'array') then Result := tkArray
  else if WordIsAt(L, StartAt, WordLength, 'record') then Result := tkRecord
  else if WordIsAt(L, StartAt, WordLength, 'packed') then Result := tkPacked
  else if WordIsAt(L, StartAt, WordLength, 'asm') then Result := tkAsm
  else if WordIsAt(L, StartAt, WordLength, 'not') then Result := tkNot
  else if WordIsAt(L, StartAt, WordLength, 'and') then Result := tkAnd
  else if WordIsAt(L, StartAt, WordLength, 'or') then Result := tkOr
  else if WordIsAt(L, StartAt, WordLength, 'xor') then Result := tkXor
  else if WordIsAt(L, StartAt, WordLength, 'shl') then Result := tkShl
  else if WordIsAt(L, StartAt, WordLength, 'shr') then Result := tkShr
  else if WordIsAt(L, StartAt, WordLength, 'div') then Result := tkDiv
  else if WordIsAt(L, StartAt, WordLength, 'mod') then Result := tkMod
  else if WordIsAt(L, StartAt, WordLength, 'byte') then Result := tkByte
  else if WordIsAt(L, StartAt, WordLength, 'word') then Result := tkWord
  else if WordIsAt(L, StartAt, WordLength, 'longword') then Result := tkLongWord
  else if WordIsAt(L, StartAt, WordLength, 'qword') then Result := tkQWord
  else if WordIsAt(L, StartAt, WordLength, 'longint') then Result := tkLongInt
  else if WordIsAt(L, StartAt, WordLength, 'int64') then Result := tkInt64
  else if WordIsAt(L, StartAt, WordLength, 'boolean') then Result := tkBoolean
  else if WordIsAt(L, StartAt, WordLength, 'char') then Result := tkChar
  else if WordIsAt(L, StartAt, WordLength, 'pointer') then Result := tkPointer
  else if WordIsAt(L, StartAt, WordLength, 'ptruint') then Result := tkPtrUInt
  else if WordIsAt(L, StartAt, WordLength, 'true') then Result := tkTrue
  else if WordIsAt(L, StartAt, WordLength, 'false') then Result := tkFalse
  else if WordIsAt(L, StartAt, WordLength, 'nil') then Result := tkNil
  else if WordIsAt(L, StartAt, WordLength, 'class') or
    WordIsAt(L, StartAt, WordLength, 'object') or
    WordIsAt(L, StartAt, WordLength, 'try') or
    WordIsAt(L, StartAt, WordLength, 'except') or
    WordIsAt(L, StartAt, WordLength, 'finally') or
    WordIsAt(L, StartAt, WordLength, 'raise') or
    WordIsAt(L, StartAt, WordLength, 'overload') or
    WordIsAt(L, StartAt, WordLength, 'override') or
    WordIsAt(L, StartAt, WordLength, 'virtual') or
    WordIsAt(L, StartAt, WordLength, 'dynamic') or
    WordIsAt(L, StartAt, WordLength, 'generic') or
    WordIsAt(L, StartAt, WordLength, 'specialize') or
    WordIsAt(L, StartAt, WordLength, 'property') or
    WordIsAt(L, StartAt, WordLength, 'constructor') or
    WordIsAt(L, StartAt, WordLength, 'destructor') or
    WordIsAt(L, StartAt, WordLength, 'operator') or
    WordIsAt(L, StartAt, WordLength, 'helper') or
    WordIsAt(L, StartAt, WordLength, 'helpers') or
    WordIsAt(L, StartAt, WordLength, 'string') or
    WordIsAt(L, StartAt, WordLength, 'ansistring') or
    WordIsAt(L, StartAt, WordLength, 'unicodestring') or
    WordIsAt(L, StartAt, WordLength, 'widestring') or
    WordIsAt(L, StartAt, WordLength, 'variant') or
    WordIsAt(L, StartAt, WordLength, 'set') or
    WordIsAt(L, StartAt, WordLength, 'new') or
    WordIsAt(L, StartAt, WordLength, 'dispose') then
    Result := tkForbidden;
end;

function MakeToken(const L: TLexer; Kind: TTokenKind;
  StartAt, StartLine, StartColumn: LongInt): TToken;
begin
  Result.Kind := Kind;
  Result.Offset := StartAt;
  Result.Length := L.Offset - StartAt;
  Result.Line := StartLine;
  Result.Column := StartColumn;
  Result.NumberValue := 0;
end;

function ReadIdentifier(var L: TLexer): TToken;
var
  StartAt, StartLine, StartColumn: LongInt;
begin
  StartAt := L.Offset;
  StartLine := L.Line;
  StartColumn := L.Column;
  while IsIdentifierPart(At(L, 0)) do
    Advance(L);
  Result := MakeToken(L, KeywordKind(L, StartAt, L.Offset - StartAt),
    StartAt, StartLine, StartColumn);
  if (Result.Kind = tkAsm) and not L.AsmModeIntel then
    Result.Kind := tkForbidden;
end;

function ReadInteger(var L: TLexer): TToken;
var
  StartAt, StartLine, StartColumn, Base, Digit, Probe: LongInt;
  Value: QWord;
  C: Char;
  HasDigit, KeepReading: Boolean;
begin
  StartAt := L.Offset;
  StartLine := L.Line;
  StartColumn := L.Column;
  Base := 10;
  if At(L, 0) = '$' then
  begin
    Base := 16;
    Advance(L);
  end
  else
  begin
    { Free Pascal also accepts hexadecimal literals with an H suffix, e.g. 70h. }
    Probe := 0;
    while IsHexDigit(At(L, Probe)) do
      Inc(Probe);
    if (At(L, Probe) = 'h') or (At(L, Probe) = 'H') then
      Base := 16;
  end;

  Value := 0;
  HasDigit := False;
  KeepReading := True;
  while (L.Offset < L.SourceLength) and KeepReading and
    (L.Error = leNone) do
  begin
    C := At(L, 0);
    if Base = 10 then
    begin
      if IsDigit(C) then
        Digit := Ord(C) - Ord('0')
      else
        KeepReading := False;
    end
    else
    begin
      if IsHexDigit(C) then
        Digit := HexValue(C)
      else
        KeepReading := False;
    end;

    if KeepReading then
    begin
      HasDigit := True;
      if Value > (QWord($FFFFFFFFFFFFFFFF) - QWord(Digit)) div QWord(Base) then
        SetLexError(L, leIntegerOverflow)
      else
      begin
        Value := Value * QWord(Base) + QWord(Digit);
        Advance(L);
      end;
      if L.Error <> leNone then
        KeepReading := False;
    end;
  end;

  if HasDigit and (Base = 16) and
     ((At(L, 0) = 'h') or (At(L, 0) = 'H')) then
    Advance(L);

  if not HasDigit then
  begin
    SetLexError(L, leUnexpectedCharacter);
    L.ErrorOffset := StartAt;
    L.ErrorLine := StartLine;
    L.ErrorColumn := StartColumn;
  end;

  Result := MakeToken(L, tkInteger, StartAt, StartLine, StartColumn);
  Result.NumberValue := Value;
  if L.Error <> leNone then
    Result.Kind := tkInvalid;
end;

function ReadCharacter(var L: TLexer): TToken;
var
  StartAt, StartLine, StartColumn: LongInt;
  Value: QWord;
begin
  StartAt := L.Offset;
  StartLine := L.Line;
  StartColumn := L.Column;
  Advance(L);

  if L.Offset >= L.SourceLength then
  begin
    SetLexError(L, leUnterminatedCharacter);
    Result := MakeToken(L, tkInvalid, StartAt, StartLine, StartColumn);
    Exit;
  end;

  if At(L, 0) = '''' then
  begin
    Advance(L);
    if At(L, 0) = '''' then
    begin
      Value := Ord('''');
      Advance(L);
    end
    else
    begin
      SetLexError(L, leBadCharacterLiteral);
      Result := MakeToken(L, tkInvalid, StartAt, StartLine, StartColumn);
      Exit;
    end;
  end
  else
  begin
    if (At(L, 0) = #10) or (At(L, 0) = #13) then
    begin
      SetLexError(L, leBadCharacterLiteral);
      Result := MakeToken(L, tkInvalid, StartAt, StartLine, StartColumn);
      Exit;
    end;
    Value := Ord(At(L, 0));
    Advance(L);
  end;

  if At(L, 0) <> '''' then
  begin
    SetLexError(L, leBadCharacterLiteral);
    Result := MakeToken(L, tkInvalid, StartAt, StartLine, StartColumn);
    Exit;
  end;
  Advance(L);
  Result := MakeToken(L, tkCharacter, StartAt, StartLine, StartColumn);
  Result.NumberValue := Value;
end;

function LexerNext(var L: TLexer): TToken;
var
  C: Char;
  StartAt, StartLine, StartColumn: LongInt;
begin
  Result.Kind := tkInvalid;
  Result.Offset := L.Offset;
  Result.Length := 0;
  Result.Line := L.Line;
  Result.Column := L.Column;
  Result.NumberValue := 0;

  if L.Error <> leNone then
  begin
    Result.Offset := L.ErrorOffset;
    Result.Line := L.ErrorLine;
    Result.Column := L.ErrorColumn;
    Exit;
  end;

  SkipTrivia(L);
  if L.Error <> leNone then
  begin
    Result.Offset := L.ErrorOffset;
    Result.Line := L.ErrorLine;
    Result.Column := L.ErrorColumn;
    Exit;
  end;

  if L.Offset >= L.SourceLength then
  begin
    Result.Kind := tkEof;
    Result.Offset := L.Offset;
    Result.Line := L.Line;
    Result.Column := L.Column;
    Exit;
  end;

  StartAt := L.Offset;
  StartLine := L.Line;
  StartColumn := L.Column;
  C := At(L, 0);

  if IsIdentifierStart(C) then
  begin
    Result := ReadIdentifier(L);
    Exit;
  end;
  if IsDigit(C) or (C = '$') then
  begin
    Result := ReadInteger(L);
    Exit;
  end;
  if C = '''' then
  begin
    Result := ReadCharacter(L);
    Exit;
  end;

  Advance(L);
  case C of
    '+': Result := MakeToken(L, tkPlus, StartAt, StartLine, StartColumn);
    '-': Result := MakeToken(L, tkMinus, StartAt, StartLine, StartColumn);
    '*': Result := MakeToken(L, tkStar, StartAt, StartLine, StartColumn);
    '/': Result := MakeToken(L, tkSlash, StartAt, StartLine, StartColumn);
    '=': Result := MakeToken(L, tkEqual, StartAt, StartLine, StartColumn);
    '(': Result := MakeToken(L, tkLParen, StartAt, StartLine, StartColumn);
    ')': Result := MakeToken(L, tkRParen, StartAt, StartLine, StartColumn);
    '[': Result := MakeToken(L, tkLBracket, StartAt, StartLine, StartColumn);
    ']': Result := MakeToken(L, tkRBracket, StartAt, StartLine, StartColumn);
    '^': Result := MakeToken(L, tkCaret, StartAt, StartLine, StartColumn);
    '@': Result := MakeToken(L, tkAt, StartAt, StartLine, StartColumn);
    ',': Result := MakeToken(L, tkComma, StartAt, StartLine, StartColumn);
    ';': Result := MakeToken(L, tkSemicolon, StartAt, StartLine, StartColumn);
    ':':
      begin
        if At(L, 0) = '=' then
        begin
          Advance(L);
          Result := MakeToken(L, tkAssign, StartAt, StartLine, StartColumn);
        end
        else
          Result := MakeToken(L, tkColon, StartAt, StartLine, StartColumn);
      end;
    '.':
      begin
        if At(L, 0) = '.' then
        begin
          Advance(L);
          Result := MakeToken(L, tkRange, StartAt, StartLine, StartColumn);
        end
        else
          Result := MakeToken(L, tkDot, StartAt, StartLine, StartColumn);
      end;
    '<':
      begin
        if At(L, 0) = '=' then
        begin
          Advance(L);
          Result := MakeToken(L, tkLessEqual, StartAt, StartLine, StartColumn);
        end
        else if At(L, 0) = '>' then
        begin
          Advance(L);
          Result := MakeToken(L, tkNotEqual, StartAt, StartLine, StartColumn);
        end
        else
          Result := MakeToken(L, tkLess, StartAt, StartLine, StartColumn);
      end;
    '>':
      begin
        if At(L, 0) = '=' then
        begin
          Advance(L);
          Result := MakeToken(L, tkGreaterEqual, StartAt, StartLine, StartColumn);
        end
        else
          Result := MakeToken(L, tkGreater, StartAt, StartLine, StartColumn);
      end;
  else
    begin
      { A byte-oriented, ASCII-only grammar is intentional in the first lexer. }
      SetLexError(L, leUnexpectedCharacter);
      L.ErrorOffset := StartAt;
      L.ErrorLine := StartLine;
      L.ErrorColumn := StartColumn;
      Result := MakeToken(L, tkInvalid, StartAt, StartLine, StartColumn);
    end;
  end;
end;

end.
) and IsIntelAsmModeDirective(L) then
          L.AsmModeIntel := True;
        Advance(L);
        while (L.Offset < L.SourceLength) and (At(L, 0) <> '}') do
          Advance(L);
        if At(L, 0) <> '}' then
          SetLexError(L, leUnterminatedComment)
        else
          Advance(L);
      end;
    end
    else if (At(L, 0) = '(') and (At(L, 1) = '*') then
    begin
      { Pascal compiler directives also use the (*$...*) comment form. }
      if At(L, 2) = '$' then
        SetLexError(L, leCompilerDirective)
      else
      begin
        Advance(L);
        Advance(L);
        Depth := 1;
        while (L.Offset < L.SourceLength) and (Depth > 0) do
        begin
          if (At(L, 0) = '(') and (At(L, 1) = '*') then
          begin
            Depth := Depth + 1;
            Advance(L);
            Advance(L);
          end
          else if (At(L, 0) = '*') and (At(L, 1) = ')') then
          begin
            Depth := Depth - 1;
            Advance(L);
            Advance(L);
          end
          else
            Advance(L);
        end;
        if Depth <> 0 then
          SetLexError(L, leUnterminatedComment);
      end;
    end
    else
      KeepSkipping := False;
  end;
end;

function WordIsAt(const L: TLexer; StartAt, WordLength: LongInt;
  Word: PChar): Boolean;
var
  I, ExpectedLength: LongInt;
  A, B: Char;
begin
  Result := False;
  ExpectedLength := 0;
  while Word[ExpectedLength] <> #0 do
    ExpectedLength := ExpectedLength + 1;
  if WordLength <> ExpectedLength then
    Exit;
  for I := 0 to WordLength - 1 do
  begin
    A := L.Source[StartAt + I];
    B := Word[I];
    if (A >= 'A') and (A <= 'Z') then
      A := Chr(Ord(A) + 32);
    if (B >= 'A') and (B <= 'Z') then
      B := Chr(Ord(B) + 32);
    if A <> B then
      Exit;
  end;
  Result := True;
end;

function KeywordKind(const L: TLexer; StartAt, WordLength: LongInt): TTokenKind;
begin
  Result := tkIdentifier;
  if WordIsAt(L, StartAt, WordLength, 'program') then Result := tkProgram
  else if WordIsAt(L, StartAt, WordLength, 'unit') then Result := tkUnit
  else if WordIsAt(L, StartAt, WordLength, 'interface') then Result := tkInterface
  else if WordIsAt(L, StartAt, WordLength, 'implementation') then Result := tkImplementation
  else if WordIsAt(L, StartAt, WordLength, 'uses') then Result := tkUses
  else if WordIsAt(L, StartAt, WordLength, 'const') then Result := tkConst
  else if WordIsAt(L, StartAt, WordLength, 'type') then Result := tkType
  else if WordIsAt(L, StartAt, WordLength, 'var') then Result := tkVar
  else if WordIsAt(L, StartAt, WordLength, 'out') then Result := tkOut
  else if WordIsAt(L, StartAt, WordLength, 'procedure') then Result := tkProcedure
  else if WordIsAt(L, StartAt, WordLength, 'function') then Result := tkFunction
  else if WordIsAt(L, StartAt, WordLength, 'begin') then Result := tkBegin
  else if WordIsAt(L, StartAt, WordLength, 'end') then Result := tkEnd
  else if WordIsAt(L, StartAt, WordLength, 'if') then Result := tkIf
  else if WordIsAt(L, StartAt, WordLength, 'then') then Result := tkThen
  else if WordIsAt(L, StartAt, WordLength, 'else') then Result := tkElse
  else if WordIsAt(L, StartAt, WordLength, 'case') then Result := tkCase
  else if WordIsAt(L, StartAt, WordLength, 'of') then Result := tkOf
  else if WordIsAt(L, StartAt, WordLength, 'while') then Result := tkWhile
  else if WordIsAt(L, StartAt, WordLength, 'do') then Result := tkDo
  else if WordIsAt(L, StartAt, WordLength, 'for') then Result := tkFor
  else if WordIsAt(L, StartAt, WordLength, 'to') then Result := tkTo
  else if WordIsAt(L, StartAt, WordLength, 'downto') then Result := tkDownto
  else if WordIsAt(L, StartAt, WordLength, 'repeat') then Result := tkRepeat
  else if WordIsAt(L, StartAt, WordLength, 'until') then Result := tkUntil
  else if WordIsAt(L, StartAt, WordLength, 'array') then Result := tkArray
  else if WordIsAt(L, StartAt, WordLength, 'record') then Result := tkRecord
  else if WordIsAt(L, StartAt, WordLength, 'packed') then Result := tkPacked
  else if WordIsAt(L, StartAt, WordLength, 'asm') then Result := tkAsm
  else if WordIsAt(L, StartAt, WordLength, 'not') then Result := tkNot
  else if WordIsAt(L, StartAt, WordLength, 'and') then Result := tkAnd
  else if WordIsAt(L, StartAt, WordLength, 'or') then Result := tkOr
  else if WordIsAt(L, StartAt, WordLength, 'xor') then Result := tkXor
  else if WordIsAt(L, StartAt, WordLength, 'shl') then Result := tkShl
  else if WordIsAt(L, StartAt, WordLength, 'shr') then Result := tkShr
  else if WordIsAt(L, StartAt, WordLength, 'div') then Result := tkDiv
  else if WordIsAt(L, StartAt, WordLength, 'mod') then Result := tkMod
  else if WordIsAt(L, StartAt, WordLength, 'byte') then Result := tkByte
  else if WordIsAt(L, StartAt, WordLength, 'word') then Result := tkWord
  else if WordIsAt(L, StartAt, WordLength, 'longword') then Result := tkLongWord
  else if WordIsAt(L, StartAt, WordLength, 'qword') then Result := tkQWord
  else if WordIsAt(L, StartAt, WordLength, 'longint') then Result := tkLongInt
  else if WordIsAt(L, StartAt, WordLength, 'int64') then Result := tkInt64
  else if WordIsAt(L, StartAt, WordLength, 'boolean') then Result := tkBoolean
  else if WordIsAt(L, StartAt, WordLength, 'char') then Result := tkChar
  else if WordIsAt(L, StartAt, WordLength, 'pointer') then Result := tkPointer
  else if WordIsAt(L, StartAt, WordLength, 'ptruint') then Result := tkPtrUInt
  else if WordIsAt(L, StartAt, WordLength, 'true') then Result := tkTrue
  else if WordIsAt(L, StartAt, WordLength, 'false') then Result := tkFalse
  else if WordIsAt(L, StartAt, WordLength, 'nil') then Result := tkNil
  else if WordIsAt(L, StartAt, WordLength, 'class') or
    WordIsAt(L, StartAt, WordLength, 'object') or
    WordIsAt(L, StartAt, WordLength, 'try') or
    WordIsAt(L, StartAt, WordLength, 'except') or
    WordIsAt(L, StartAt, WordLength, 'finally') or
    WordIsAt(L, StartAt, WordLength, 'raise') or
    WordIsAt(L, StartAt, WordLength, 'overload') or
    WordIsAt(L, StartAt, WordLength, 'override') or
    WordIsAt(L, StartAt, WordLength, 'virtual') or
    WordIsAt(L, StartAt, WordLength, 'dynamic') or
    WordIsAt(L, StartAt, WordLength, 'generic') or
    WordIsAt(L, StartAt, WordLength, 'specialize') or
    WordIsAt(L, StartAt, WordLength, 'property') or
    WordIsAt(L, StartAt, WordLength, 'constructor') or
    WordIsAt(L, StartAt, WordLength, 'destructor') or
    WordIsAt(L, StartAt, WordLength, 'operator') or
    WordIsAt(L, StartAt, WordLength, 'helper') or
    WordIsAt(L, StartAt, WordLength, 'helpers') or
    WordIsAt(L, StartAt, WordLength, 'string') or
    WordIsAt(L, StartAt, WordLength, 'ansistring') or
    WordIsAt(L, StartAt, WordLength, 'unicodestring') or
    WordIsAt(L, StartAt, WordLength, 'widestring') or
    WordIsAt(L, StartAt, WordLength, 'variant') or
    WordIsAt(L, StartAt, WordLength, 'set') or
    WordIsAt(L, StartAt, WordLength, 'new') or
    WordIsAt(L, StartAt, WordLength, 'dispose') then
    Result := tkForbidden;
end;

function MakeToken(const L: TLexer; Kind: TTokenKind;
  StartAt, StartLine, StartColumn: LongInt): TToken;
begin
  Result.Kind := Kind;
  Result.Offset := StartAt;
  Result.Length := L.Offset - StartAt;
  Result.Line := StartLine;
  Result.Column := StartColumn;
  Result.NumberValue := 0;
end;

function ReadIdentifier(var L: TLexer): TToken;
var
  StartAt, StartLine, StartColumn: LongInt;
begin
  StartAt := L.Offset;
  StartLine := L.Line;
  StartColumn := L.Column;
  while IsIdentifierPart(At(L, 0)) do
    Advance(L);
  Result := MakeToken(L, KeywordKind(L, StartAt, L.Offset - StartAt),
    StartAt, StartLine, StartColumn);
end;

function ReadInteger(var L: TLexer): TToken;
var
  StartAt, StartLine, StartColumn, Base, Digit, Probe: LongInt;
  Value: QWord;
  C: Char;
  HasDigit, KeepReading: Boolean;
begin
  StartAt := L.Offset;
  StartLine := L.Line;
  StartColumn := L.Column;
  Base := 10;
  if At(L, 0) = '$' then
  begin
    Base := 16;
    Advance(L);
  end
  else
  begin
    { Free Pascal also accepts hexadecimal literals with an H suffix, e.g. 70h. }
    Probe := 0;
    while IsHexDigit(At(L, Probe)) do
      Inc(Probe);
    if (At(L, Probe) = 'h') or (At(L, Probe) = 'H') then
      Base := 16;
  end;

  Value := 0;
  HasDigit := False;
  KeepReading := True;
  while (L.Offset < L.SourceLength) and KeepReading and
    (L.Error = leNone) do
  begin
    C := At(L, 0);
    if Base = 10 then
    begin
      if IsDigit(C) then
        Digit := Ord(C) - Ord('0')
      else
        KeepReading := False;
    end
    else
    begin
      if IsHexDigit(C) then
        Digit := HexValue(C)
      else
        KeepReading := False;
    end;

    if KeepReading then
    begin
      HasDigit := True;
      if Value > (QWord($FFFFFFFFFFFFFFFF) - QWord(Digit)) div QWord(Base) then
        SetLexError(L, leIntegerOverflow)
      else
      begin
        Value := Value * QWord(Base) + QWord(Digit);
        Advance(L);
      end;
      if L.Error <> leNone then
        KeepReading := False;
    end;
  end;

  if HasDigit and (Base = 16) and
     ((At(L, 0) = 'h') or (At(L, 0) = 'H')) then
    Advance(L);

  if not HasDigit then
  begin
    SetLexError(L, leUnexpectedCharacter);
    L.ErrorOffset := StartAt;
    L.ErrorLine := StartLine;
    L.ErrorColumn := StartColumn;
  end;

  Result := MakeToken(L, tkInteger, StartAt, StartLine, StartColumn);
  Result.NumberValue := Value;
  if L.Error <> leNone then
    Result.Kind := tkInvalid;
end;

function ReadCharacter(var L: TLexer): TToken;
var
  StartAt, StartLine, StartColumn: LongInt;
  Value: QWord;
begin
  StartAt := L.Offset;
  StartLine := L.Line;
  StartColumn := L.Column;
  Advance(L);

  if L.Offset >= L.SourceLength then
  begin
    SetLexError(L, leUnterminatedCharacter);
    Result := MakeToken(L, tkInvalid, StartAt, StartLine, StartColumn);
    Exit;
  end;

  if At(L, 0) = '''' then
  begin
    Advance(L);
    if At(L, 0) = '''' then
    begin
      Value := Ord('''');
      Advance(L);
    end
    else
    begin
      SetLexError(L, leBadCharacterLiteral);
      Result := MakeToken(L, tkInvalid, StartAt, StartLine, StartColumn);
      Exit;
    end;
  end
  else
  begin
    if (At(L, 0) = #10) or (At(L, 0) = #13) then
    begin
      SetLexError(L, leBadCharacterLiteral);
      Result := MakeToken(L, tkInvalid, StartAt, StartLine, StartColumn);
      Exit;
    end;
    Value := Ord(At(L, 0));
    Advance(L);
  end;

  if At(L, 0) <> '''' then
  begin
    SetLexError(L, leBadCharacterLiteral);
    Result := MakeToken(L, tkInvalid, StartAt, StartLine, StartColumn);
    Exit;
  end;
  Advance(L);
  Result := MakeToken(L, tkCharacter, StartAt, StartLine, StartColumn);
  Result.NumberValue := Value;
end;

function LexerNext(var L: TLexer): TToken;
var
  C: Char;
  StartAt, StartLine, StartColumn: LongInt;
begin
  Result.Kind := tkInvalid;
  Result.Offset := L.Offset;
  Result.Length := 0;
  Result.Line := L.Line;
  Result.Column := L.Column;
  Result.NumberValue := 0;

  if L.Error <> leNone then
  begin
    Result.Offset := L.ErrorOffset;
    Result.Line := L.ErrorLine;
    Result.Column := L.ErrorColumn;
    Exit;
  end;

  SkipTrivia(L);
  if L.Error <> leNone then
  begin
    Result.Offset := L.ErrorOffset;
    Result.Line := L.ErrorLine;
    Result.Column := L.ErrorColumn;
    Exit;
  end;

  if L.Offset >= L.SourceLength then
  begin
    Result.Kind := tkEof;
    Result.Offset := L.Offset;
    Result.Line := L.Line;
    Result.Column := L.Column;
    Exit;
  end;

  StartAt := L.Offset;
  StartLine := L.Line;
  StartColumn := L.Column;
  C := At(L, 0);

  if IsIdentifierStart(C) then
  begin
    Result := ReadIdentifier(L);
    Exit;
  end;
  if IsDigit(C) or (C = '$') then
  begin
    Result := ReadInteger(L);
    Exit;
  end;
  if C = '''' then
  begin
    Result := ReadCharacter(L);
    Exit;
  end;

  Advance(L);
  case C of
    '+': Result := MakeToken(L, tkPlus, StartAt, StartLine, StartColumn);
    '-': Result := MakeToken(L, tkMinus, StartAt, StartLine, StartColumn);
    '*': Result := MakeToken(L, tkStar, StartAt, StartLine, StartColumn);
    '/': Result := MakeToken(L, tkSlash, StartAt, StartLine, StartColumn);
    '=': Result := MakeToken(L, tkEqual, StartAt, StartLine, StartColumn);
    '(': Result := MakeToken(L, tkLParen, StartAt, StartLine, StartColumn);
    ')': Result := MakeToken(L, tkRParen, StartAt, StartLine, StartColumn);
    '[': Result := MakeToken(L, tkLBracket, StartAt, StartLine, StartColumn);
    ']': Result := MakeToken(L, tkRBracket, StartAt, StartLine, StartColumn);
    '^': Result := MakeToken(L, tkCaret, StartAt, StartLine, StartColumn);
    '@': Result := MakeToken(L, tkAt, StartAt, StartLine, StartColumn);
    ',': Result := MakeToken(L, tkComma, StartAt, StartLine, StartColumn);
    ';': Result := MakeToken(L, tkSemicolon, StartAt, StartLine, StartColumn);
    ':':
      begin
        if At(L, 0) = '=' then
        begin
          Advance(L);
          Result := MakeToken(L, tkAssign, StartAt, StartLine, StartColumn);
        end
        else
          Result := MakeToken(L, tkColon, StartAt, StartLine, StartColumn);
      end;
    '.':
      begin
        if At(L, 0) = '.' then
        begin
          Advance(L);
          Result := MakeToken(L, tkRange, StartAt, StartLine, StartColumn);
        end
        else
          Result := MakeToken(L, tkDot, StartAt, StartLine, StartColumn);
      end;
    '<':
      begin
        if At(L, 0) = '=' then
        begin
          Advance(L);
          Result := MakeToken(L, tkLessEqual, StartAt, StartLine, StartColumn);
        end
        else if At(L, 0) = '>' then
        begin
          Advance(L);
          Result := MakeToken(L, tkNotEqual, StartAt, StartLine, StartColumn);
        end
        else
          Result := MakeToken(L, tkLess, StartAt, StartLine, StartColumn);
      end;
    '>':
      begin
        if At(L, 0) = '=' then
        begin
          Advance(L);
          Result := MakeToken(L, tkGreaterEqual, StartAt, StartLine, StartColumn);
        end
        else
          Result := MakeToken(L, tkGreater, StartAt, StartLine, StartColumn);
      end;
  else
    begin
      { A byte-oriented, ASCII-only grammar is intentional in the first lexer. }
      SetLexError(L, leUnexpectedCharacter);
      L.ErrorOffset := StartAt;
      L.ErrorLine := StartLine;
      L.ErrorColumn := StartColumn;
      Result := MakeToken(L, tkInvalid, StartAt, StartLine, StartColumn);
    end;
  end;
end;

end.
