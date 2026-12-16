{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Українська проєкція ALGO v2.0 -> Free Pascal.

  This is a deterministic lexical projection, not a second Pascal compiler:
  FPC remains the parser, type checker and source of language semantics.

  Byte offsets in TPascalUaSourceMap are 1-based. Unchanged spans map byte for
  byte; rewritten tokens map to the beginning of their original source span.
  The two ALGO phrases keep their intervening whitespace (including newlines),
  so line numbers remain stable while the second word is mapped to the point
  immediately after that whitespace.
}
unit wsm_pascal_ua;

{$mode objfpc}{$H+}
{$codepage utf8}

interface

uses
  SysUtils;

const
  PascalUaAlgoMaxIdentifierLength = 16;
  PascalUaFpcMaxIdentifierLength = 127;

type
  TPascalUaMapEntry = record
    SourceStart: SizeInt;
    SourceLength: SizeInt;
    GeneratedStart: SizeInt;
    GeneratedLength: SizeInt;
  end;

  TPascalUaSourceMap = array of TPascalUaMapEntry;

{ Project ALGO Ukrainian Pascal source to FPC-compatible UTF-8 source. }
function ProjectSource(const Source: UTF8String; out Generated: UTF8String;
  out SourceMap: TPascalUaSourceMap; out ErrorText: UTF8String): Boolean;

{ Reversible, case-insensitive identifier encoding. Unicode identifiers are
  canonicalised to lowercase because Pascal identifiers are case-insensitive.
  Their original spelling remains available through SourceMap. }
function EncodeIdentifier(const Identifier: UTF8String;
  out Encoded: UTF8String; out ErrorText: UTF8String): Boolean;
function DecodeIdentifier(const Encoded: UTF8String;
  out Identifier: UTF8String): Boolean;

{ Convert a 1-based byte offset between the original and generated text.
  Returns 0 when the offset is outside the mapped text. }
function GeneratedByteToSourceByte(const SourceMap: TPascalUaSourceMap;
  GeneratedByte: SizeInt): SizeInt;
function SourceByteToGeneratedByte(const SourceMap: TPascalUaSourceMap;
  SourceByte: SizeInt): SizeInt;

implementation

function IsContinuationByte(const S: UTF8String; Index: SizeInt): Boolean;
begin
  Result := (Index >= 1) and (Index <= Length(S)) and
    ((Ord(S[Index]) and $C0) = $80);
end;

function ReadCodePoint(const S: UTF8String; Index: SizeInt;
  out CodePoint: Cardinal; out ByteLength: SizeInt): Boolean;
var
  B1, B2, B3, B4: Cardinal;
begin
  Result := False;
  CodePoint := 0;
  ByteLength := 0;
  if (Index < 1) or (Index > Length(S)) then
    Exit;

  B1 := Ord(S[Index]);
  if B1 <= $7F then
  begin
    CodePoint := B1;
    ByteLength := 1;
    Exit(True);
  end;

  if (B1 >= $C2) and (B1 <= $DF) then
  begin
    if not IsContinuationByte(S, Index + 1) then
      Exit;
    B2 := Ord(S[Index + 1]);
    CodePoint := ((B1 and $1F) shl 6) or (B2 and $3F);
    ByteLength := 2;
    Exit(True);
  end;

  if (B1 >= $E0) and (B1 <= $EF) then
  begin
    if (Index + 2 > Length(S)) or
       not IsContinuationByte(S, Index + 1) or
       not IsContinuationByte(S, Index + 2) then
      Exit;
    B2 := Ord(S[Index + 1]);
    B3 := Ord(S[Index + 2]);
    CodePoint := ((B1 and $0F) shl 12) or
      ((B2 and $3F) shl 6) or (B3 and $3F);
    if (CodePoint < $800) or
       ((CodePoint >= $D800) and (CodePoint <= $DFFF)) then
      Exit;
    ByteLength := 3;
    Exit(True);
  end;

  if (B1 >= $F0) and (B1 <= $F4) then
  begin
    if (Index + 3 > Length(S)) or
       not IsContinuationByte(S, Index + 1) or
       not IsContinuationByte(S, Index + 2) or
       not IsContinuationByte(S, Index + 3) then
      Exit;
    B2 := Ord(S[Index + 1]);
    B3 := Ord(S[Index + 2]);
    B4 := Ord(S[Index + 3]);
    CodePoint := ((B1 and $07) shl 18) or
      ((B2 and $3F) shl 12) or
      ((B3 and $3F) shl 6) or (B4 and $3F);
    if (CodePoint < $10000) or (CodePoint > $10FFFF) then
      Exit;
    ByteLength := 4;
    Exit(True);
  end;
end;

function ValidateUtf8(const S: UTF8String; out BadByte: SizeInt): Boolean;
var
  I, N: SizeInt;
  CP: Cardinal;
begin
  I := 1;
  while I <= Length(S) do
  begin
    if not ReadCodePoint(S, I, CP, N) then
    begin
      BadByte := I;
      Exit(False);
    end;
    Inc(I, N);
  end;
  BadByte := 0;
  Result := True;
end;

function Utf8FromCodePoint(CodePoint: Cardinal): UTF8String;
var
  Count: SizeInt;
begin
  { Write encoded octets directly. Chr() can produce a UnicodeString in FPC;
    concatenating its $D0/$D1 values would transcode each octet as a character
    and corrupt the UTF-8 byte sequence. }
  if CodePoint <= $7F then
    Count := 1
  else if CodePoint <= $7FF then
    Count := 2
  else if CodePoint <= $FFFF then
    Count := 3
  else
    Count := 4;

  SetLength(Result, Count);
  case Count of
    1:
      Result[1] := AnsiChar(CodePoint);
    2:
      begin
        Result[1] := AnsiChar($C0 or (CodePoint shr 6));
        Result[2] := AnsiChar($80 or (CodePoint and $3F));
      end;
    3:
      begin
        Result[1] := AnsiChar($E0 or (CodePoint shr 12));
        Result[2] := AnsiChar($80 or ((CodePoint shr 6) and $3F));
        Result[3] := AnsiChar($80 or (CodePoint and $3F));
      end;
    4:
      begin
        Result[1] := AnsiChar($F0 or (CodePoint shr 18));
        Result[2] := AnsiChar($80 or ((CodePoint shr 12) and $3F));
        Result[3] := AnsiChar($80 or ((CodePoint shr 6) and $3F));
        Result[4] := AnsiChar($80 or (CodePoint and $3F));
      end;
  end;
end;

function LowerCodePoint(CodePoint: Cardinal): Cardinal;
begin
  Result := CodePoint;
  if (CodePoint >= Ord('A')) and (CodePoint <= Ord('Z')) then
    Exit(CodePoint + 32);
  if (CodePoint >= $0410) and (CodePoint <= $042F) then
    Exit(CodePoint + $20);

  case CodePoint of
    $0404: Result := $0454; { Є }
    $0406: Result := $0456; { І }
    $0407: Result := $0457; { Ї }
    $0490: Result := $0491; { Ґ }
  end;
end;

function FoldIdentifier(const Value: UTF8String): UTF8String;
var
  I, N: SizeInt;
  CP: Cardinal;
begin
  Result := '';
  I := 1;
  while I <= Length(Value) do
  begin
    if not ReadCodePoint(Value, I, CP, N) then
      Exit('');
    Result := Result + Utf8FromCodePoint(LowerCodePoint(CP));
    Inc(I, N);
  end;
end;

function IsUkrainianLetter(CodePoint: Cardinal): Boolean;
begin
  { Ukrainian alphabet: exclude Cyrillic letters used only by Russian,
    while retaining the Ukrainian soft sign, Ю and Я. }
  Result :=
    ((CodePoint >= $0410) and (CodePoint <= $0429)) or
    (CodePoint = $042C) or (CodePoint = $042E) or (CodePoint = $042F) or
    ((CodePoint >= $0430) and (CodePoint <= $0449)) or
    (CodePoint = $044C) or (CodePoint = $044E) or (CodePoint = $044F) or
    (CodePoint = $0404) or (CodePoint = $0454) or
    (CodePoint = $0406) or (CodePoint = $0456) or
    (CodePoint = $0407) or (CodePoint = $0457) or
    (CodePoint = $0490) or (CodePoint = $0491);
end;

function IsIdentifierStart(CodePoint: Cardinal): Boolean;
begin
  { ALGO identifiers start with a letter; underscore is allowed after it. }
  Result := ((CodePoint >= Ord('A')) and (CodePoint <= Ord('Z'))) or
    ((CodePoint >= Ord('a')) and (CodePoint <= Ord('z'))) or
    IsUkrainianLetter(CodePoint);
end;

function IsIdentifierPart(CodePoint: Cardinal): Boolean;
begin
  Result := IsIdentifierStart(CodePoint) or (CodePoint = Ord('_')) or
    ((CodePoint >= Ord('0')) and (CodePoint <= Ord('9')));
end;

function IsIdentifierText(const Value: UTF8String): Boolean;
var
  I, N, CharacterCount: SizeInt;
  CP: Cardinal;
begin
  Result := False;
  if Value = '' then
    Exit;
  I := 1;
  CharacterCount := 0;
  if not ReadCodePoint(Value, I, CP, N) or not IsIdentifierStart(CP) then
    Exit;
  Inc(CharacterCount);
  Inc(I, N);
  while I <= Length(Value) do
  begin
    if not ReadCodePoint(Value, I, CP, N) or not IsIdentifierPart(CP) then
      Exit;
    Inc(CharacterCount);
    if CharacterCount > PascalUaAlgoMaxIdentifierLength then
      Exit;
    Inc(I, N);
  end;
  Result := CharacterCount <= PascalUaAlgoMaxIdentifierLength;
end;

function StartsWithAsciiIgnoreCase(const Value, Prefix: UTF8String): Boolean;
var
  I: SizeInt;
  A, B: Byte;
begin
  Result := False;
  if Length(Value) < Length(Prefix) then
    Exit;
  for I := 1 to Length(Prefix) do
  begin
    A := Ord(Value[I]);
    B := Ord(Prefix[I]);
    if (A >= Ord('A')) and (A <= Ord('Z')) then
      Inc(A, 32);
    if (B >= Ord('A')) and (B <= Ord('Z')) then
      Inc(B, 32);
    if A <> B then
      Exit;
  end;
  Result := True;
end;

function IsHexDigit(C: AnsiChar): Boolean;
begin
  Result := ((C >= '0') and (C <= '9')) or
    ((C >= 'A') and (C <= 'F')) or
    ((C >= 'a') and (C <= 'f'));
end;

function HexValue(C: AnsiChar): Cardinal;
begin
  if (C >= '0') and (C <= '9') then
    Exit(Ord(C) - Ord('0'));
  if (C >= 'A') and (C <= 'F') then
    Exit(Ord(C) - Ord('A') + 10);
  Result := Ord(C) - Ord('a') + 10;
end;

function ParseHex(const Value: UTF8String; out Number: Cardinal): Boolean;
var
  I: SizeInt;
begin
  Result := False;
  Number := 0;
  if (Length(Value) < 4) or (Length(Value) > 6) then
    Exit;
  for I := 1 to Length(Value) do
  begin
    if not IsHexDigit(Value[I]) then
      Exit;
    Number := (Number shl 4) or HexValue(Value[I]);
  end;
  Result := True;
end;

function IsFpcReservedIdentifier(const Folded: UTF8String): Boolean;
const
  { Conservative union of classic Pascal and ObjFPC reserved words. }
  ReservedWords =
    '|absolute|abstract|and|array|as|asm|assembler|begin|break|case|class|' +
    'const|constructor|continue|destructor|dispose|div|do|downto|else|end|' +
    'except|exit|export|exports|external|far|file|finalization|finally|for|' +
    'forward|function|generic|goto|if|implementation|in|index|inherited|' +
    'initialization|inline|interface|is|label|library|mod|name|near|nil|' +
    'not|object|of|on|operator|or|out|overload|override|packed|private|' +
    'procedure|program|property|protected|public|published|raise|read|' +
    'readln|record|register|reintroduce|repeat|resourcestring|safecall|' +
    'self|set|shl|shr|stdcall|stored|string|then|threadvar|to|try|type|' +
    'unit|until|uses|var|virtual|while|with|write|writeln|xor|';
begin
  Result := Pos('|' + Folded + '|', ReservedWords) > 0;
end;

function EncodeIdentifier(const Identifier: UTF8String;
  out Encoded: UTF8String; out ErrorText: UTF8String): Boolean;
var
  I, N: SizeInt;
  CP: Cardinal;
  HasUnicode: Boolean;
begin
  Result := False;
  Encoded := '';
  ErrorText := '';

  if not IsIdentifierText(Identifier) then
  begin
    ErrorText := 'неприпустимий ідентифікатор ALGO: початок із літери, максимум 16 символів';
    Exit;
  end;

  HasUnicode := False;
  for I := 1 to Length(Identifier) do
    if Ord(Identifier[I]) > $7F then
    begin
      HasUnicode := True;
      Break;
    end;

  if HasUnicode then
  begin
    Encoded := 'wsm_u_';
    I := 1;
    while I <= Length(Identifier) do
    begin
      if not ReadCodePoint(Identifier, I, CP, N) then
      begin
        ErrorText := 'некоректний UTF-8 в ідентифікаторі';
        Encoded := '';
        Exit;
      end;
      if I > 1 then
        Encoded := Encoded + '_';
      Encoded := Encoded + IntToHex(LowerCodePoint(CP), 4);
      Inc(I, N);
    end;
  end
  else if StartsWithAsciiIgnoreCase(Identifier, 'wsm_') or
          IsFpcReservedIdentifier(FoldIdentifier(Identifier)) then
  begin
    { Escape both the internal namespace and FPC reserved words. The marker
      after wsm_ makes recursive-looking user names injective; reserved words
      enter the same namespace, so their originals are recovered by Decode. }
    if StartsWithAsciiIgnoreCase(Identifier, 'wsm_') then
      Encoded := Copy(Identifier, 1, 4) + 'a_' +
        Copy(Identifier, 5, Length(Identifier))
    else
      Encoded := 'wsm_r_' + Identifier;
  end
  else
    Encoded := Identifier;

  if Length(Encoded) > PascalUaFpcMaxIdentifierLength then
  begin
    ErrorText := 'ідентифікатор після кодування перевищує ліміт FPC у 127 символів';
    Encoded := '';
    Exit;
  end;

  Result := True;
end;

function DecodeIdentifier(const Encoded: UTF8String;
  out Identifier: UTF8String): Boolean;
var
  I, StartAt, Digits: SizeInt;
  CP: Cardinal;
  Part: UTF8String;
begin
  Result := False;
  Identifier := '';

  if StartsWithAsciiIgnoreCase(Encoded, 'wsm_a_') then
  begin
    Identifier := Copy(Encoded, 1, 4) +
      Copy(Encoded, 7, Length(Encoded));
    if not StartsWithAsciiIgnoreCase(Identifier, 'wsm_') or
       not IsIdentifierText(Identifier) then
    begin
      Identifier := '';
      Exit;
    end;
    Exit(True);
  end;

  if StartsWithAsciiIgnoreCase(Encoded, 'wsm_r_') then
  begin
    Identifier := Copy(Encoded, 7, Length(Encoded));
    if not IsIdentifierText(Identifier) then
    begin
      Identifier := '';
      Exit;
    end;
    Exit(True);
  end;

  if not StartsWithAsciiIgnoreCase(Encoded, 'wsm_u_') then
    Exit;

  I := 7;
  while I <= Length(Encoded) do
  begin
    StartAt := I;
    while (I <= Length(Encoded)) and IsHexDigit(Encoded[I]) do
      Inc(I);
    Digits := I - StartAt;
    if (Digits < 4) or (Digits > 6) then
    begin
      Identifier := '';
      Exit;
    end;
    Part := Copy(Encoded, StartAt, Digits);
    if not ParseHex(Part, CP) or not IsIdentifierPart(CP) then
    begin
      Identifier := '';
      Exit;
    end;
    if Identifier = '' then
    begin
      if not IsIdentifierStart(CP) then
      begin
        Identifier := '';
        Exit;
      end;
    end;
    Identifier := Identifier + Utf8FromCodePoint(CP);
    if I <= Length(Encoded) then
    begin
      if Encoded[I] <> '_' then
      begin
        Identifier := '';
        Exit;
      end;
      Inc(I);
      if I > Length(Encoded) then
      begin
        Identifier := '';
        Exit;
      end;
    end;
  end;

  if (Identifier = '') or not IsIdentifierText(Identifier) then
  begin
    Identifier := '';
    Exit;
  end;
  Result := True;
end;

procedure AddMapEntry(var SourceMap: TPascalUaSourceMap;
  SourceStart, SourceLength, GeneratedStart, GeneratedLength: SizeInt);
var
  N: SizeInt;
begin
  if SourceLength <= 0 then
    Exit;
  N := Length(SourceMap);
  SetLength(SourceMap, N + 1);
  SourceMap[N].SourceStart := SourceStart;
  SourceMap[N].SourceLength := SourceLength;
  SourceMap[N].GeneratedStart := GeneratedStart;
  SourceMap[N].GeneratedLength := GeneratedLength;
end;

procedure AppendMapped(var Generated: UTF8String;
  var SourceMap: TPascalUaSourceMap; const Piece: UTF8String;
  SourceStart, SourceLength: SizeInt);
var
  GeneratedStart: SizeInt;
begin
  GeneratedStart := Length(Generated) + 1;
  Generated := Generated + Piece;
  AddMapEntry(SourceMap, SourceStart, SourceLength,
    GeneratedStart, Length(Piece));
end;

function GeneratedByteToSourceByte(const SourceMap: TPascalUaSourceMap;
  GeneratedByte: SizeInt): SizeInt;
var
  I, Delta: SizeInt;
begin
  Result := 0;
  for I := 0 to High(SourceMap) do
  begin
    if (GeneratedByte >= SourceMap[I].GeneratedStart) and
       (GeneratedByte < SourceMap[I].GeneratedStart +
        SourceMap[I].GeneratedLength) then
    begin
      if SourceMap[I].GeneratedLength = SourceMap[I].SourceLength then
      begin
        Delta := GeneratedByte - SourceMap[I].GeneratedStart;
        Result := SourceMap[I].SourceStart + Delta;
      end
      else
        Result := SourceMap[I].SourceStart;
      Exit;
    end;
  end;
end;

function SourceByteToGeneratedByte(const SourceMap: TPascalUaSourceMap;
  SourceByte: SizeInt): SizeInt;
var
  I, Delta: SizeInt;
begin
  Result := 0;
  for I := 0 to High(SourceMap) do
  begin
    if (SourceByte >= SourceMap[I].SourceStart) and
       (SourceByte < SourceMap[I].SourceStart + SourceMap[I].SourceLength) then
    begin
      if SourceMap[I].GeneratedLength = 0 then
        Result := SourceMap[I].GeneratedStart
      else if SourceMap[I].GeneratedLength = SourceMap[I].SourceLength then
      begin
        Delta := SourceByte - SourceMap[I].SourceStart;
        Result := SourceMap[I].GeneratedStart + Delta;
      end
      else
        Result := SourceMap[I].GeneratedStart;
      Exit;
    end;
  end;
end;

function HasNonAscii(const Value: UTF8String): Boolean;
var
  I: SizeInt;
begin
  for I := 1 to Length(Value) do
    if Ord(Value[I]) > $7F then
      Exit(True);
  Result := False;
end;

function IsPascalWhitespace(C: AnsiChar): Boolean;
begin
  Result := C in [' ', #9, #10, #11, #12, #13];
end;

function ScanIdentifier(const S: UTF8String; StartAt: SizeInt;
  out AfterIdentifier: SizeInt): Boolean;
var
  I, N: SizeInt;
  CP: Cardinal;
begin
  Result := False;
  AfterIdentifier := StartAt;
  if not ReadCodePoint(S, StartAt, CP, N) or not IsIdentifierStart(CP) then
    Exit;
  I := StartAt + N;
  while I <= Length(S) do
  begin
    if not ReadCodePoint(S, I, CP, N) or not IsIdentifierPart(CP) then
      Break;
    Inc(I, N);
  end;
  AfterIdentifier := I;
  Result := True;
end;

function Utf8BytesEqual(const A, B: UTF8String): Boolean;
var
  I: SizeInt;
begin
  if Length(A) <> Length(B) then
    Exit(False);
  for I := 1 to Length(A) do
    if A[I] <> B[I] then
      Exit(False);
  Result := True;
end;

function TranslateKeyword(const Token: UTF8String;
  out Target: UTF8String): Boolean;
var
  Folded: UTF8String;
begin
  Folded := FoldIdentifier(Token);
  Target := '';

  if Utf8BytesEqual(Folded, UTF8String('та')) then Target := 'and'
  else if Utf8BytesEqual(Folded, UTF8String('масив')) then Target := 'array'
  else if Utf8BytesEqual(Folded, UTF8String('початок')) then Target := 'begin'
  else if Utf8BytesEqual(Folded, UTF8String('випадок')) then Target := 'case'
  else if Utf8BytesEqual(Folded, UTF8String('константи')) then Target := 'const'
  else if Utf8BytesEqual(Folded, UTF8String('виконати')) then Target := 'do'
  else if Utf8BytesEqual(Folded, UTF8String('інакше')) then Target := 'else'
  else if Utf8BytesEqual(Folded, UTF8String('кінець')) then Target := 'end'
  else if Utf8BytesEqual(Folded, UTF8String('для')) then Target := 'for'
  else if Utf8BytesEqual(Folded, UTF8String('функція')) then Target := 'function'
  else if Utf8BytesEqual(Folded, UTF8String('якщо')) then Target := 'if'
  else if Utf8BytesEqual(Folded, UTF8String('не')) then Target := 'not'
  else if Utf8BytesEqual(Folded, UTF8String('із')) then Target := 'of'
  else if Utf8BytesEqual(Folded, UTF8String('або')) then Target := 'or'
  else if Utf8BytesEqual(Folded, UTF8String('процедура')) then Target := 'procedure'
  else if Utf8BytesEqual(Folded, UTF8String('програма')) then Target := 'program'
  else if Utf8BytesEqual(Folded, UTF8String('запис')) then Target := 'record'
  else if Utf8BytesEqual(Folded, UTF8String('повторювати')) then Target := 'repeat'
  else if Utf8BytesEqual(Folded, UTF8String('то')) then Target := 'then'
  else if Utf8BytesEqual(Folded, UTF8String('до')) then Target := 'to'
  else if Utf8BytesEqual(Folded, UTF8String('типи')) then Target := 'type'
  else if Utf8BytesEqual(Folded, UTF8String('покине')) then Target := 'until'
  else if Utf8BytesEqual(Folded, UTF8String('змінні')) then Target := 'var'
  else if Utf8BytesEqual(Folded, UTF8String('поки')) then Target := 'while'
  else if Utf8BytesEqual(Folded, UTF8String('мітки')) then Target := 'label'
  else if Utf8BytesEqual(Folded, UTF8String('рядки')) then Target := 'string';

  Result := Target <> '';
end;

function TryPhrase(const S: UTF8String; FirstAfter: SizeInt;
  const FirstTokenFolded: UTF8String; out SecondStart, SecondAfter: SizeInt;
  out Target: UTF8String): Boolean;
var
  P, AfterSecond: SizeInt;
  SecondToken: UTF8String;
begin
  Result := False;
  SecondStart := FirstAfter;
  SecondAfter := FirstAfter;
  Target := '';

  if not (Utf8BytesEqual(FirstTokenFolded, UTF8String('вниз')) or
          Utf8BytesEqual(FirstTokenFolded, UTF8String('йти'))) then
    Exit;

  P := FirstAfter;
  while (P <= Length(S)) and IsPascalWhitespace(S[P]) do
    Inc(P);
  if P = FirstAfter then
    Exit;

  if not ScanIdentifier(S, P, AfterSecond) then
    Exit;
  SecondToken := FoldIdentifier(Copy(S, P, AfterSecond - P));
  if not Utf8BytesEqual(SecondToken, UTF8String('до')) then
    Exit;

  SecondStart := P;
  SecondAfter := AfterSecond;
  if Utf8BytesEqual(FirstTokenFolded, UTF8String('вниз')) then
    Target := 'downto'
  else
    Target := 'goto';
  Result := True;
end;

function ScanStringLiteral(const S: UTF8String; StartAt: SizeInt): SizeInt;
var
  P: SizeInt;
begin
  P := StartAt + 1;
  while P <= Length(S) do
  begin
    if S[P] = '''' then
    begin
      if (P < Length(S)) and (S[P + 1] = '''') then
        Inc(P, 2)
      else
        Exit(P + 1);
    end
    else
      Inc(P);
  end;
  Result := Length(S) + 1;
end;

function ScanBraceComment(const S: UTF8String; StartAt: SizeInt): SizeInt;
var
  P, Depth: SizeInt;
begin
  P := StartAt + 1;
  Depth := 1;
  while P <= Length(S) do
  begin
    if S[P] = '{' then
      Inc(Depth)
    else if S[P] = '}' then
    begin
      Dec(Depth);
      if Depth = 0 then
        Exit(P + 1);
    end;
    Inc(P);
  end;
  Result := Length(S) + 1;
end;

function ScanParenComment(const S: UTF8String; StartAt: SizeInt): SizeInt;
var
  P, Depth: SizeInt;
begin
  P := StartAt + 2;
  Depth := 1;
  while P <= Length(S) do
  begin
    if (S[P] = '(') and (P < Length(S)) and (S[P + 1] = '*') then
    begin
      Inc(Depth);
      Inc(P, 2);
    end
    else if (S[P] = '*') and (P < Length(S)) and (S[P + 1] = ')') then
    begin
      Dec(Depth);
      Inc(P, 2);
      if Depth = 0 then
        Exit(P);
    end
    else
      Inc(P);
  end;
  Result := Length(S) + 1;
end;

function ScanLineComment(const S: UTF8String; StartAt: SizeInt): SizeInt;
var
  P: SizeInt;
begin
  P := StartAt + 2;
  while (P <= Length(S)) and not (S[P] in [#10, #13]) do
    Inc(P);
  Result := P;
end;

function ProjectSource(const Source: UTF8String; out Generated: UTF8String;
  out SourceMap: TPascalUaSourceMap; out ErrorText: UTF8String): Boolean;
var
  I, AfterToken, AfterPhrase, SecondStart, GapLength: SizeInt;
  BadByte, CodePointLength: SizeInt;
  CodePoint: Cardinal;
  Token, Folded, Target, Encoded: UTF8String;
begin
  Result := False;
  Generated := '';
  SetLength(SourceMap, 0);
  ErrorText := '';

  if not ValidateUtf8(Source, BadByte) then
  begin
    ErrorText := 'некоректний UTF-8 на байті ' + IntToStr(BadByte);
    Exit;
  end;

  I := 1;
  while I <= Length(Source) do
  begin
    { String literals have priority over comment and identifier markers. }
    if Source[I] = '''' then
    begin
      AfterToken := ScanStringLiteral(Source, I);
      AppendMapped(Generated, SourceMap, Copy(Source, I, AfterToken - I),
        I, AfterToken - I);
      I := AfterToken;
      Continue;
    end;

    if Source[I] = '{' then
    begin
      AfterToken := ScanBraceComment(Source, I);
      AppendMapped(Generated, SourceMap, Copy(Source, I, AfterToken - I),
        I, AfterToken - I);
      I := AfterToken;
      Continue;
    end;

    if Source[I] = '(' then
    begin
      if (I < Length(Source)) and (Source[I + 1] = '*') then
      begin
        AfterToken := ScanParenComment(Source, I);
        AppendMapped(Generated, SourceMap, Copy(Source, I, AfterToken - I),
          I, AfterToken - I);
        I := AfterToken;
        Continue;
      end;
    end;

    if Source[I] = '/' then
    begin
      if (I < Length(Source)) and (Source[I + 1] = '/') then
      begin
        AfterToken := ScanLineComment(Source, I);
        AppendMapped(Generated, SourceMap, Copy(Source, I, AfterToken - I),
          I, AfterToken - I);
        I := AfterToken;
        Continue;
      end;
    end;

    if Source[I] = '_' then
    begin
      ErrorText := 'ідентифікатор ALGO має починатися з літери (байт ' +
        IntToStr(I) + ')';
      Generated := '';
      SetLength(SourceMap, 0);
      Exit;
    end;

    if IsPascalWhitespace(Source[I]) then
    begin
      AfterToken := I + 1;
      while (AfterToken <= Length(Source)) and
        IsPascalWhitespace(Source[AfterToken]) do
        Inc(AfterToken);
      AppendMapped(Generated, SourceMap,
        Copy(Source, I, AfterToken - I), I, AfterToken - I);
      I := AfterToken;
      Continue;
    end;

    if ReadCodePoint(Source, I, CodePoint, CodePointLength) and
       IsIdentifierStart(CodePoint) then
    begin
      ScanIdentifier(Source, I, AfterToken);
      Token := Copy(Source, I, AfterToken - I);
      Folded := FoldIdentifier(Token);

      if TryPhrase(Source, AfterToken, Folded,
        SecondStart, AfterPhrase, Target) then
      begin
        AppendMapped(Generated, SourceMap, Target, I, AfterToken - I);
        GapLength := SecondStart - AfterToken;
        if GapLength > 0 then
          AppendMapped(Generated, SourceMap,
            Copy(Source, AfterToken, GapLength), AfterToken, GapLength);
        { The second phrase word is removed, but retained in the source map. }
        AddMapEntry(SourceMap, SecondStart, AfterPhrase - SecondStart,
          Length(Generated) + 1, 0);
        I := AfterPhrase;
        Continue;
      end;

      if TranslateKeyword(Token, Target) then
      begin
        AppendMapped(Generated, SourceMap, Target, I, AfterToken - I);
        I := AfterToken;
        Continue;
      end;

      { Validate every identifier, including plain ASCII names: ALGO's
        16-character grammar applies before any FPC encoding decision. }
      if not EncodeIdentifier(Token, Encoded, ErrorText) then
      begin
        ErrorText := ErrorText + ' (байт ' + IntToStr(I) + ')';
        Generated := '';
        SetLength(SourceMap, 0);
        Exit;
      end;
      AppendMapped(Generated, SourceMap, Encoded, I, AfterToken - I);

      I := AfterToken;
      Continue;
    end;

    AppendMapped(Generated, SourceMap, Source[I], I, 1);
    Inc(I);
  end;

  Result := True;
end;

end.
