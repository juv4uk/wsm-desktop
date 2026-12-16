{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест української проєкції ALGO -> Free Pascal. }

program wsm_pascal_ua_selftest;

{$mode objfpc}{$H+}
{$codepage utf8}

uses
  Classes, SysUtils, wsm_pascal_ua;

var
  Failures: LongInt;
  Source, Generated, ErrorMessage, Decoded: RawByteString;
  Expected, EncodedFirst, EncodedSecond: RawByteString;
  PositionMap: TProjectionMap;
  Identifiers: TIdentifierMap;
  ErrorOffset, GeneratedOffset, SourceOffset, I: SizeInt;
  Quote: RawByteString;

function ByteStringEquals(const A, B: RawByteString): Boolean;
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

function BytePos(const Needle, Haystack: RawByteString): SizeInt;
var
  I, J: SizeInt;
  Matches: Boolean;
begin
  Result := 0;
  if (Needle = '') or (Length(Needle) > Length(Haystack)) then
    Exit;
  for I := 1 to Length(Haystack) - Length(Needle) + 1 do
  begin
    Matches := True;
    for J := 1 to Length(Needle) do
      if Haystack[I + J - 1] <> Needle[J] then
      begin
        Matches := False;
        Break;
      end;
    if Matches then
      Exit(I);
  end;
end;

procedure Check(const Condition: Boolean; const What: RawByteString);
begin
  if not Condition then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

procedure CheckProjection(const Source, Expected, What: RawByteString);
var
  Generated: RawByteString;
  PositionMap: TProjectionMap;
  Identifiers: TIdentifierMap;
  ErrorOffset: SizeInt;
  ErrorMessage: RawByteString;
begin
  if not ProjectPascalUA(Source, Generated, PositionMap, Identifiers,
       ErrorOffset, ErrorMessage) then
  begin
    Check(False, What + ': projection failed at byte ' +
      RawByteString(IntToStr(ErrorOffset)) + ': ' + ErrorMessage);
    Exit;
  end;
  Check(ByteStringEquals(Generated, Expected), What + ': generated text differs');
end;

function WriteSmokeFixture: Boolean;
var
  SmokeSource, Generated, ErrorMessage: RawByteString;
  PositionMap: TProjectionMap;
  Identifiers: TIdentifierMap;
  ErrorOffset: SizeInt;
  Stream: TFileStream;
begin
  Result := False;
  SmokeSource :=
    'програма Перевірка;' + #10 +
    'змінні Значення: LongInt;' + #10 +
    'початок' + #10 +
    '  Значення := 1;' + #10 +
    '  якщо Значення = 1 то' + #10 +
    '    Значення := Значення + 1;' + #10 +
    'кінець.';
  if not ProjectPascalUA(SmokeSource, Generated, PositionMap, Identifiers,
       ErrorOffset, ErrorMessage) then
  begin
    WriteLn('FAIL smoke fixture projection at byte ', ErrorOffset, ': ',
      ErrorMessage);
    Exit;
  end;

  Stream := TFileStream.Create('wsm_pascal_ua_smoke.generated.pas', fmCreate);
  try
    if Length(Generated) > 0 then
      Stream.WriteBuffer(Generated[1], Length(Generated));
  finally
    Stream.Free;
  end;
  Result := True;
end;

begin
  Failures := 0;

  { The documented ALGO v2.0 reserved-word profile. }
  Source :=
    'та масив початок випадок константи виконати інакше кінець ' +
    'для функція якщо не із або процедура програма запис ' +
    'повторювати то до типи покине змінні поки мітки рядки ' +
    'вниз   до йти до div mod';
  Expected :=
    'and array begin case const do else end ' +
    'for function if not of or procedure program record ' +
    'repeat then to type until var while label string ' +
    'downto goto div mod';
  CheckProjection(Source, Expected, 'ALGO v2.0 keyword dictionary');

  { Keyword matching is case-insensitive, including Ukrainian uppercase. }
  CheckProjection('ПОЧАТОК Якщо ФУНКЦІЯ', 'begin if function',
    'Unicode uppercase keyword matching');

  { Phrase tokens accept horizontal whitespace and are emitted as one keyword. }
  CheckProjection('ВНИЗ'#9'  ДО ЙтИ дО', 'downto goto',
    'two-word ALGO keywords');

  { Matching uses whole lexemes, never substrings inside identifiers. }
  Source := 'моя_початок2 непочаток2 початок_моя mybegin';
  Check(ProjectPascalUA(Source, Generated, PositionMap, Identifiers,
    ErrorOffset, ErrorMessage), 'identifier-boundary projection succeeds');
  Check(Length(Identifiers) = 3, 'three non-keyword Cyrillic identifiers encoded');
  Check(BytePos(RawByteString('mybegin'), Generated) > 0, 'ASCII identifier containing keyword is preserved');
  Check(BytePos(RawByteString(' непочаток2'), Generated) = 0, 'Cyrillic identifier is encoded, not partly translated');
  Check(BytePos(RawByteString('початок_моя'), Generated) = 0, 'keyword prefix inside identifier is encoded');

  { Strings, comments, directives, numbers, spacing and operators are opaque. }
  Quote := #39;
  Source :=
    'програма Тест; { початок } (* інакше *) // програма' + #10 +
    '{$IFDEF ПОЧАТОК}' + #10 +
    'початок WriteLn(' + Quote + 'початок ' + Quote + Quote +
    'кінець' + Quote + Quote + Quote +
    '); число := 123 + 4.5; кінець.';
  Check(ProjectPascalUA(Source, Generated, PositionMap, Identifiers,
    ErrorOffset, ErrorMessage), 'opaque regions projection succeeds');
  Check(BytePos(RawByteString('{ початок }'), Generated) > 0, 'brace comment copied exactly');
  Check(BytePos(RawByteString('(* інакше *)'), Generated) > 0, 'paren comment copied exactly');
  Check(BytePos(RawByteString('// програма'), Generated) > 0, 'line comment copied exactly');
  Check(BytePos(RawByteString('{$IFDEF ПОЧАТОК}'), Generated) > 0, 'compiler directive copied exactly');
  Check(BytePos(Quote + RawByteString('початок ') + Quote + Quote +
    RawByteString('кінець') + Quote + Quote + Quote, Generated) > 0,
    'quoted string and doubled quotes copied exactly');
  Check(BytePos(RawByteString('123 + 4.5'), Generated) > 0, 'numeric spelling and operators preserved');
  Check(BytePos(RawByteString('begin WriteLn'), Generated) > 0, 'code keyword translated outside opaque regions');
  Check(BytePos(RawByteString('end.'), Generated) > 0, 'end keyword translated');

  { Identifiers share one case-folded FPC symbol and can be decoded. }
  Source := 'Значення значення ЗНАЧЕННЯ';
  Check(ProjectPascalUA(Source, Generated, PositionMap, Identifiers,
    ErrorOffset, ErrorMessage), 'identifier mapping projection succeeds');
  Check(Length(Identifiers) = 1, 'case variants share one generated symbol');
  if Length(Identifiers) = 1 then
  begin
    EncodedFirst := Identifiers[0].GeneratedName;
    Check(DecodePascalUAIdentifier(EncodedFirst, Identifiers, Decoded),
      'generated identifier decodes');
    Check(ByteStringEquals(Decoded, RawByteString('Значення')), 'decoder returns first source spelling');
    Check(BytePos(EncodedFirst, Generated) > 0, 'generated symbol occurs in output');
  end;

  { Ukrainian-specific uppercase/lowercase pairs must share a symbol. }
  Source := 'Ґанок ґанок Єдність єдність Імя імя Їжак їжак';
  Check(ProjectPascalUA(Source, Generated, PositionMap, Identifiers,
    ErrorOffset, ErrorMessage), 'extended Ukrainian casefold projection succeeds');
  Check(Length(Identifiers) = 4,
    'Ґ/Є/І/Ї uppercase-lowercase pairs share four symbols');

  { The identifier hash table must resize without changing names or aliases. }
  Source := '';
  for I := 1 to 300 do
    Source := Source + 'назва' + RawByteString(IntToStr(I)) + ' ';
  Check(ProjectPascalUA(Source, Generated, PositionMap, Identifiers,
    ErrorOffset, ErrorMessage), '300-identifier projection succeeds');
  Check(Length(Identifiers) = 300,
    'identifier index retains all 300 distinct names');
  if Length(Identifiers) = 300 then
  begin
    Check(not ByteStringEquals(Identifiers[0].GeneratedName,
      Identifiers[299].GeneratedName),
      'identifier index does not alias first and last names');
    Check(BytePos(Identifiers[299].GeneratedName, Generated) > 0,
      'identifier inserted after hash-table growth appears in output');
  end;

  { The reserved prefix keeps generated Ukrainian names disjoint from
    source identifiers that deliberately use the same ASCII prefix. }
  Source := 'wsmua_deadbeef привіт';
  Check(ProjectPascalUA(Source, Generated, PositionMap, Identifiers,
    ErrorOffset, ErrorMessage), 'reserved namespace projection succeeds');
  Check(Length(Identifiers) = 2, 'both reserved and Ukrainian identifiers mapped');
  if Length(Identifiers) = 2 then
  begin
    EncodedFirst := Identifiers[0].GeneratedName;
    EncodedSecond := Identifiers[1].GeneratedName;
    Check(not ByteStringEquals(EncodedFirst, EncodedSecond), 'reserved namespace avoids collisions');
    Check(BytePos(RawByteString('wsmua_ascii_'), EncodedFirst) = 1,
      'original ASCII reserved-prefix name uses separate namespace');
    Check(BytePos(RawByteString('wsmua_'), EncodedSecond) = 1,
      'Ukrainian identifier uses UTF-8 hex namespace');
  end;

  { FPC diagnostics use generated byte coordinates; replacements map back to
    the first byte of the source token, while unchanged bytes map exactly. }
  Source := 'програма Тест;';
  Check(ProjectPascalUA(Source, Generated, PositionMap, Identifiers,
    ErrorOffset, ErrorMessage), 'position-map projection succeeds');
  Check(SourceOffsetForGenerated(PositionMap, 1, Length(Source),
    Length(Generated)) = 1, 'keyword start maps to source start');
  Check(SourceOffsetForGeneratedLineColumn(Generated, PositionMap, 1, 9,
    Length(Source)) = 18, 'generated identifier maps to original identifier byte');
  Check(SourceOffsetForGenerated(PositionMap, 17, Length(Source),
    Length(Generated)) = 26, 'unchanged semicolon maps byte-for-byte');
  GeneratedOffset := GeneratedOffsetForLineColumn(Generated, 1, 9);
  Check(GeneratedOffset = 9, 'line and byte column convert to generated offset');
  SourceOffset := SourceOffsetForGenerated(PositionMap,
    Length(Generated) + 1, Length(Source), Length(Generated));
  Check(SourceOffset = Length(Source) + 1, 'generated EOF maps to source EOF');
  Check(GeneratedOffsetForLineColumn('a'#13#10'b', 2, 1) = 4,
    'CRLF is counted as one line break');

  { ALGO identifier starts with a letter; underscore is allowed only after it. }
  Source := '_leading';
  Check(not ProjectPascalUA(Source, Generated, PositionMap, Identifiers,
    ErrorOffset, ErrorMessage), 'leading underscore rejected');
  Check(ErrorOffset = 1, 'leading underscore reports its byte');

  Source := 'ascii_name україна_2026';
  Check(ProjectPascalUA(Source, Generated, PositionMap, Identifiers,
    ErrorOffset, ErrorMessage), 'embedded underscore identifiers accepted');
  Check(Length(Identifiers) = 1,
    'only the Ukrainian identifier needs generated-name mapping');
  Check(BytePos(RawByteString('ascii_name'), Generated) > 0,
    'ASCII identifier with embedded underscore is preserved');

  { ALGO identifiers of every alphabet are limited to 16 characters. }
  Source := 'abcdefghijklmnop';
  Check(ProjectPascalUA(Source, Generated, PositionMap, Identifiers,
    ErrorOffset, ErrorMessage), '16-character ASCII identifier is accepted');

  Source := 'abcdefghijklmnopq';
  Check(not ProjectPascalUA(Source, Generated, PositionMap, Identifiers,
    ErrorOffset, ErrorMessage), '17-character ASCII identifier is rejected');
  Check(ErrorOffset = 1, 'overlong ASCII identifier reports its first byte');

  { ALGO Ukrainian identifiers longer than 16 characters are rejected,
    never silently truncated. }
  Source := 'абвгґдеєжзиіїйклмнопрст';
  Check(not ProjectPascalUA(Source, Generated, PositionMap, Identifiers,
    ErrorOffset, ErrorMessage), 'overlong Ukrainian identifier rejected');
  Check(ErrorOffset = 1, 'overlong identifier reports its first byte');
  Check((Generated = '') and (Length(PositionMap) = 0) and
    (Length(Identifiers) = 0), 'failed projection leaves no partial output');

  { Malformed UTF-8 in code is a hard error; strings and comments remain opaque. }
  Source := 'abc' + #$D0 + '!';
  Check(not ProjectPascalUA(Source, Generated, PositionMap, Identifiers,
    ErrorOffset, ErrorMessage), 'malformed UTF-8 rejected');
  Check(ErrorOffset = 4, 'malformed UTF-8 reports exact byte');

  if Failures = 0 then
  begin
    Check(WriteSmokeFixture, 'write projected FPC compile fixture');
  end;

  WriteLn('wsm_pascal_ua selftest: ', Failures, ' failures');
  if Failures = 0 then
    WriteLn('all checks passed; projected compile fixture written');
  Halt(Failures);
end.
