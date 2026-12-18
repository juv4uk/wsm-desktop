{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест укра╖нсько╖ про╓кц╕╖ ALGO -> Free Pascal. }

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

function U(const Value: UnicodeString): RawByteString;
var
  I, Count: SizeInt;
  CP: LongWord;

  procedure Put(const B: Byte);
  begin
    Inc(Count);
    Result[Count] := AnsiChar(B);
  end;

begin
  { Convert UTF-16 text explicitly to UTF-8 bytes. Do not let the compiler
    round-trip an UTF-8 source literal through the active ANSI code page. }
  SetLength(Result, Length(Value) * 4);
  Count := 0;
  I := 1;
  while I <= Length(Value) do
  begin
    CP := Ord(Value[I]);
    Inc(I);
    if (CP >= $D800) and (CP <= $DBFF) and (I <= Length(Value)) then
    begin
      CP := $10000 + ((CP - $D800) shl 10) + (Ord(Value[I]) - $DC00);
      Inc(I);
    end;

    if CP <= $7F then
      Put(Byte(CP))
    else if CP <= $7FF then
    begin
      Put(Byte($C0 or (CP shr 6)));
      Put(Byte($80 or (CP and $3F)));
    end
    else if CP <= $FFFF then
    begin
      Put(Byte($E0 or (CP shr 12)));
      Put(Byte($80 or ((CP shr 6) and $3F)));
      Put(Byte($80 or (CP and $3F)));
    end
    else
    begin
      Put(Byte($F0 or (CP shr 18)));
      Put(Byte($80 or ((CP shr 12) and $3F)));
      Put(Byte($80 or ((CP shr 6) and $3F)));
      Put(Byte($80 or (CP and $3F)));
    end;
  end;
  SetLength(Result, Count);
end;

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
    U(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C1';') + #10 +
    U(#$DA#$CD#$A6#$CE#$CE#$A6' '#$FA#$CE#$C1#$DE#$C5#$CE#$CE#$D1': LongInt;') + #10 +
    U(#$D0#$CF#$DE#$C1#$D4#$CF#$CB'') + #10 +
    U('  '#$FA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' := 1;') + #10 +
    U('  '#$D1#$CB#$DD#$CF' '#$FA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' = 1 '#$D4#$CF'') + #10 +
    U('    '#$FA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' := '#$FA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' + 1;') + #10 +
    U(#$CB#$A6#$CE#$C5#$C3#$D8'.');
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
  Source := U(
    #$D4#$C1' '#$CD#$C1#$D3#$C9#$D7' '#$D0#$CF#$DE#$C1#$D4#$CF#$CB' '#$D7#$C9#$D0#$C1#$C4#$CF#$CB' '#$CB#$CF#$CE#$D3#$D4#$C1#$CE#$D4#$C9' '#$D7#$C9#$CB#$CF#$CE#$C1#$D4#$C9' '#$A6#$CE#$C1#$CB#$DB#$C5' '#$CB#$A6#$CE#$C5#$C3#$D8' ' +
    #$C4#$CC#$D1' '#$C6#$D5#$CE#$CB#$C3#$A6#$D1' '#$D1#$CB#$DD#$CF' '#$CE#$C5' '#$A6#$DA' '#$C1#$C2#$CF' '#$D0#$D2#$CF#$C3#$C5#$C4#$D5#$D2#$C1' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$DA#$C1#$D0#$C9#$D3' ' +
    #$D0#$CF#$D7#$D4#$CF#$D2#$C0#$D7#$C1#$D4#$C9' '#$D4#$CF' '#$C4#$CF' '#$D4#$C9#$D0#$C9' '#$D0#$CF#$CB#$C9#$CE#$C5' '#$DA#$CD#$A6#$CE#$CE#$A6' '#$D0#$CF#$CB#$C9' '#$CD#$A6#$D4#$CB#$C9' '#$D2#$D1#$C4#$CB#$C9' ' +
    #$D7#$CE#$C9#$DA'   '#$C4#$CF' '#$CA#$D4#$C9' '#$C4#$CF' div mod');
  Expected :=
    'and array begin case const do else end ' +
    'for function if not of or procedure program record ' +
    'repeat then to type until var while label string ' +
    'downto goto div mod';
  CheckProjection(Source, Expected, 'ALGO v2.0 keyword dictionary');

  { Keyword matching is case-insensitive, including Ukrainian uppercase. }
  CheckProjection(U(#$F0#$EF#$FE#$E1#$F4#$EF#$EB' '#$F1#$CB#$DD#$CF' '#$E6#$F5#$EE#$EB#$E3#$B6#$F1''), 'begin if function',
    'Unicode uppercase keyword matching');
  Check(PascalUaIsKeyword(U(#$D0#$CF#$DE#$C1#$D4#$CF#$CB'')), 'editor keyword lookup recognizes ALGO token');
  Check(PascalUaIsKeyword(U(#$F0#$EF#$FE#$E1#$F4#$EF#$EB'')), 'editor keyword lookup folds Ukrainian case');
  Check(not PascalUaIsKeyword(U(#$D0#$CF#$DE#$C1#$D4#$CF#$CB#$DA#$CD#$A6#$CE#$CE#$C1'')),
    'editor keyword lookup respects whole-token boundaries');
  Check(PascalUaIsKeyword(U(#$E6#$F5#$EE#$EB#$E3#$B6#$F1'')),
    'editor keyword lookup recognizes uppercase Ukrainian words');
  Check(PascalUaIsKeyword(U(#$C4#$CF'')),
    'second token of ALGO phrases is a keyword');
  Check(PascalUaIsKeyword(U(#$D7#$CE#$C9#$DA'')) and PascalUaIsKeyword(U(#$F7#$EE#$E9#$FA'')),
    'first token of "'#$D7#$CE#$C9#$DA' '#$C4#$CF'" is highlighted in either case');
  Check(PascalUaIsKeyword(U(#$CA#$D4#$C9'')) and PascalUaIsKeyword(U(#$EA#$F4#$E9'')),
    'first token of "'#$CA#$D4#$C9' '#$C4#$CF'" is highlighted in either case');

  { Phrase tokens accept horizontal whitespace and are emitted as one keyword. }
  CheckProjection(U(#$F7#$EE#$E9#$FA'') + #9 + U('  '#$E4#$EF' '#$EA#$D4#$E9' '#$C4#$EF''), 'downto goto',
    'two-word ALGO keywords');

  { Matching uses whole lexemes, never substrings inside identifiers. }
  Source := U(#$CD#$CF#$D1'_'#$D0#$CF#$DE#$C1#$D4#$CF#$CB'2 '#$CE#$C5#$D0#$CF#$DE#$C1#$D4#$CF#$CB'2 '#$D0#$CF#$DE#$C1#$D4#$CF#$CB'_'#$CD#$CF#$D1' mybegin');
  Check(ProjectPascalUA(Source, Generated, PositionMap, Identifiers,
    ErrorOffset, ErrorMessage), 'identifier-boundary projection succeeds');
  Check(Length(Identifiers) = 3, 'three non-keyword Cyrillic identifiers encoded');
  Check(BytePos(RawByteString('mybegin'), Generated) > 0, 'ASCII identifier containing keyword is preserved');
  Check(BytePos(U(' '#$CE#$C5#$D0#$CF#$DE#$C1#$D4#$CF#$CB'2'), Generated) = 0, 'Cyrillic identifier is encoded, not partly translated');
  Check(BytePos(U(#$D0#$CF#$DE#$C1#$D4#$CF#$CB'_'#$CD#$CF#$D1''), Generated) = 0, 'keyword prefix inside identifier is encoded');

  { Strings, comments, directives, numbers, spacing and operators are opaque. }
  Quote := #39;
  Source :=
    U(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$F4#$C5#$D3#$D4'; { '#$D0#$CF#$DE#$C1#$D4#$CF#$CB' } (* '#$A6#$CE#$C1#$CB#$DB#$C5' *) // '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1'') + #10 +
    U('{$IFDEF '#$F0#$EF#$FE#$E1#$F4#$EF#$EB'}') + #10 +
    U(#$D0#$CF#$DE#$C1#$D4#$CF#$CB' WriteLn') + Quote + U(#$D0#$CF#$DE#$C1#$D4#$CF#$CB' ') + Quote + Quote +
    U(#$CB#$A6#$CE#$C5#$C3#$D8'') + Quote + Quote + Quote +
    U('); '#$DE#$C9#$D3#$CC#$CF' := 123 + 4.5; '#$CB#$A6#$CE#$C5#$C3#$D8'.');
  Check(ProjectPascalUA(Source, Generated, PositionMap, Identifiers,
    ErrorOffset, ErrorMessage), 'opaque regions projection succeeds');
  Check(BytePos(U('{ '#$D0#$CF#$DE#$C1#$D4#$CF#$CB' }'), Generated) > 0, 'brace comment copied exactly');
  Check(BytePos(U('(* '#$A6#$CE#$C1#$CB#$DB#$C5' *)'), Generated) > 0, 'paren comment copied exactly');
  Check(BytePos(U('// '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1''), Generated) > 0, 'line comment copied exactly');
  Check(BytePos(U('{$IFDEF '#$F0#$EF#$FE#$E1#$F4#$EF#$EB'}'), Generated) > 0, 'compiler directive copied exactly');
  Check(BytePos(Quote + U(#$D0#$CF#$DE#$C1#$D4#$CF#$CB' ') + Quote + Quote +
    U(#$CB#$A6#$CE#$C5#$C3#$D8'') + Quote + Quote + Quote, Generated) > 0,
    'quoted string and doubled quotes copied exactly');
  Check(BytePos(RawByteString('123 + 4.5'), Generated) > 0, 'numeric spelling and operators preserved');
  Check(BytePos(RawByteString('begin WriteLn'), Generated) > 0, 'code keyword translated outside opaque regions');
  Check(BytePos(RawByteString('end.'), Generated) > 0, 'end keyword translated');

  { Identifiers share one case-folded FPC symbol and can be decoded. }
  Source := U(#$FA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1' '#$FA#$EE#$E1#$FE#$E5#$EE#$EE#$F1'');
  Check(ProjectPascalUA(Source, Generated, PositionMap, Identifiers,
    ErrorOffset, ErrorMessage), 'identifier mapping projection succeeds');
  Check(Length(Identifiers) = 1, 'case variants share one generated symbol');
  if Length(Identifiers) = 1 then
  begin
    EncodedFirst := Identifiers[0].GeneratedName;
    Check(DecodePascalUAIdentifier(EncodedFirst, Identifiers, Decoded),
      'generated identifier decodes');
    Check(ByteStringEquals(Decoded, U(#$FA#$CE#$C1#$DE#$C5#$CE#$CE#$D1'')), 'decoder returns first source spelling');
    Check(BytePos(EncodedFirst, Generated) > 0, 'generated symbol occurs in output');
  end;

  { Ukrainian-specific uppercase/lowercase pairs must share a symbol. }
  Source := U(#$BD#$C1#$CE#$CF#$CB' '#$AD#$C1#$CE#$CF#$CB' '#$B4#$C4#$CE#$A6#$D3#$D4#$D8' '#$A4#$C4#$CE#$A6#$D3#$D4#$D8' '#$B6#$CD#$D1' '#$A6#$CD#$D1' '#$B7#$D6#$C1#$CB' '#$A7#$D6#$C1#$CB'');
  Check(ProjectPascalUA(Source, Generated, PositionMap, Identifiers,
    ErrorOffset, ErrorMessage), 'extended Ukrainian casefold projection succeeds');
  Check(Length(Identifiers) = 4,
    #$BD'/'#$B4'/'#$B6'/'#$B7' uppercase-lowercase pairs share four symbols');

  { The identifier hash table must resize without changing names or aliases. }
  Source := '';
  for I := 1 to 300 do
    Source := Source + U(#$CE#$C1#$DA#$D7#$C1'') + RawByteString(IntToStr(I)) + ' ';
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
  Source := U('wsmua_deadbeef '#$D0#$D2#$C9#$D7#$A6#$D4'');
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
  Source := U(#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$C1' '#$F4#$C5#$D3#$D4';');
  Check(ProjectPascalUA(Source, Generated, PositionMap, Identifiers,
    ErrorOffset, ErrorMessage), 'position-map projection succeeds');
  Check(SourceOffsetForGenerated(PositionMap, 1, Length(Source),
    Length(Generated)) = 1, 'keyword start maps to source start');
  Check(SourceOffsetForGeneratedLineColumn(Generated, PositionMap, 1, 9,
    Length(Source)) = 18, 'generated identifier maps to original identifier byte');
  Check(SourceOffsetForGenerated(PositionMap, BytePos(';', Generated),
    Length(Source), Length(Generated)) = BytePos(';', Source),
    'unchanged semicolon maps byte-for-byte');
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

  Source := U('ascii_name '#$D5#$CB#$D2#$C1#$A7#$CE#$C1'_2026');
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
  Source := U(#$C1#$C2#$D7#$C7#$AD#$C4#$C5#$A4#$D6#$DA#$C9#$A6#$A7#$CA#$CB#$CC#$CD#$CE#$CF#$D0#$D2#$D3#$D4'');
  Check(not ProjectPascalUA(Source, Generated, PositionMap, Identifiers,
    ErrorOffset, ErrorMessage), 'overlong Ukrainian identifier rejected');
  Check(ErrorOffset = 1, 'overlong identifier reports its first byte');
  Check((Generated = '') and (Length(PositionMap) = 0) and
    (Length(Identifiers) = 0), 'failed projection leaves no partial output');

  { Ordinary FPC programs must not inherit ALGO's 16-character limit.
    Unicode in comments, strings, and directives is prose, not ALGO code. }
  Source := 'program Demo; { '#$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$C9#$CA' '#$CB#$CF#$CD#$C5#$CE#$D4#$C1#$D2' }' +
    'const Title = '''#$D0#$CF#$DE#$C1#$D4#$CF#$CB''';' +
    'var ThisIdentifierIsLongerThanSixteenChars: Integer;' +
    '{$codepage utf8} begin end.';
  Check(not PascalUaSourceNeedsProjection(Source),
    'ordinary Pascal with long ASCII identifiers bypasses ALGO projection');

  Source := 'program Demo; { '#$D0#$CF#$DE#$C1#$D4#$CF#$CB' } (* '#$DA#$CD#$A6#$CE#$CE#$A6' *) // '#$CB#$A6#$CE#$C5#$C3#$D8'' + #10 +
    'const Title = '''#$D5#$CB#$D2#$C1#$A7#$CE#$D3#$D8#$CB#$C9#$CA' '#$D4#$C5#$CB#$D3#$D4'''; begin end.';
  Check(not PascalUaSourceNeedsProjection(Source),
    'Ukrainian comments and strings do not trigger ALGO projection');

  Source := U('program Demo; var '#$DA#$CE#$C1#$DE#$C5#$CE#$CE#$D1': Integer; begin end.');
  Check(PascalUaSourceNeedsProjection(Source),
    'Ukrainian code identifiers trigger ALGO projection');

  Source := U('program Demo; var caf: Integer; begin end.');
  Check(not PascalUaSourceNeedsProjection(Source),
    'non-Ukrainian Unicode remains native FPC input');

  Source := U('program Demo; '#$DA#$CD#$A6#$CE#$CE#$A6' X: Integer; '#$D0#$CF#$DE#$C1#$D4#$CF#$CB' end.');
  Check(PascalUaSourceNeedsProjection(Source),
    'Ukrainian reserved words trigger ALGO projection');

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
