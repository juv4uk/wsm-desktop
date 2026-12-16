{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
program wsm_pascal_ua_selftest;

{$mode objfpc}{$H+}
{$codepage utf8}

uses
  SysUtils, wsm_pascal_ua;

var
  Failures: LongInt;

procedure Check(const Condition: Boolean; const Name: UTF8String);
begin
  if not Condition then
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

function BytePos(const Needle, Haystack: UTF8String): SizeInt;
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

function ByteEqual(const A, B: UTF8String): Boolean;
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

function Project(const Source: UTF8String; out Generated: UTF8String;
  out SourceMap: TPascalUaSourceMap): Boolean;
var
  ErrorText: UTF8String;
begin
  Result := ProjectSource(Source, Generated, SourceMap, ErrorText);
  if not Result then
    WriteLn('FAIL projection: ', ErrorText);
end;

procedure TestKeywordDictionary;
var
  Source, Expected, Generated: UTF8String;
  Map: TPascalUaSourceMap;
begin
  Source :=
    'та масив початок випадок константи виконати інакше кінець для ' +
    'функція якщо не із або процедура програма запис повторювати то ' +
    'до типи покине змінні поки мітки рядки div mod';
  Expected :=
    'and array begin case const do else end for function if not of or ' +
    'procedure program record repeat then to type until var while label ' +
    'string div mod';

  Check(Project(Source, Generated, Map), 'словник проєктується');
  Check(Generated = Expected, 'усі зарезервовані слова ALGO v2.0');
end;

procedure TestPhrasesAndLineNumbers;
var
  Source, Expected, Generated: UTF8String;
  Map: TPascalUaSourceMap;
  SourceDo, GeneratedDo: SizeInt;
begin
  Source := 'для i := 3 вниз' + #10 + 'до 1 виконати' + #10 +
    'йти до finish';
  Expected := 'for i := 3 downto' + #10 + ' 1 do' + #10 + 'goto finish';

  Check(Project(Source, Generated, Map), 'фрази проєктуються');
  Check(Generated = Expected, 'вниз до / йти до зберігають міжслівні пробіли');
  Check(Length(Generated) > 0, 'результат фраз непорожній');

  Source := 'вниз' + #10 + 'до x';
  Check(Project(Source, Generated, Map), 'фраза з переносом рядка проєктується');
  Check(Generated = 'downto' + #10 + ' x',
    'перенос рядка всередині фрази збережено');

  SourceDo := BytePos(UTF8String('до'), Source);
  GeneratedDo := SourceByteToGeneratedByte(Map, SourceDo);
  Check((SourceDo > 0) and (GeneratedDo = Length('downto' + #10) + 1),
    'видалене друге слово фрази має точку у згенерованому тексті');
  Check(GeneratedByteToSourceByte(Map, BytePos(UTF8String('x'), Generated)) =
    BytePos(UTF8String('x'), Source),
    'позиція після фрази точно повертається до джерела');
end;

procedure TestCaseAndTokenBoundaries;
var
  Generated: UTF8String;
  Map: TPascalUaSourceMap;
begin
  Check(Project('ПОЧАТОК ФУНКЦІЯ ЯКЩО КІНЕЦЬ', Generated, Map),
    'великі українські ключові слова проєктуються');
  Check(Generated = 'begin function if end',
    'українські ключові слова нечутливі до регістру');

  Check(Project('таСама початок2 абопочаток', Generated, Map),
    'ідентифікатори з ключовими підрядками проєктуються');
  Check((Pos('and', Generated) = 0) and (Pos('begin2', Generated) = 0),
    'ключові слова не замінюються всередині ідентифікаторів');
  Check((Pos('wsm_u_', Generated) > 0),
    'цілі українські ідентифікатори кодуються');
end;

procedure TestStringsCommentsAndDirectives;
var
  Source, Generated: UTF8String;
  Map: TPascalUaSourceMap;
begin
  Source := #39 + 'початок' + #39 + ' + ' +
    #39 + 'кінець' + #39 + #39 + 'функція' + #39 + ' // змінні' + #10 +
    '{ процедура } (* програма *) {$IFDEF ПОЧАТОК}' + #10 +
    '(*$IF ПОКИ*)';
  Check(Project(Source, Generated, Map), 'рядки та коментарі приймаються');
  Check(Generated = Source,
    'рядки, //, brace, paren та compiler directives не змінюються');
end;

procedure TestIdentifierCodec;
var
  UpperName, LowerName, EncodedUpper, EncodedLower: UTF8String;
  Decoded, ErrorText: UTF8String;
begin
  UpperName := 'Сума2Чисел';
  LowerName := 'сума2чисел';
  Check(EncodeIdentifier(UpperName, EncodedUpper, ErrorText),
    'кодування українського ідентифікатора');
  Check(EncodeIdentifier(LowerName, EncodedLower, ErrorText),
    'кодування lowercase українського ідентифікатора');
  Check(EncodedUpper = EncodedLower,
    'регістр ідентифікатора зберігає Pascal case-insensitive семантику');
  Check(DecodeIdentifier(EncodedUpper, Decoded),
    'декодування українського ідентифікатора');
  Check(Length(Decoded) = Length(LowerName),
    'декодування повертає канонічну UTF-8 довжину');
  Check(DecodeIdentifier(EncodedUpper, Decoded) and
    ByteEqual(Decoded, LowerName),
    'декодування повертає канонічну lowercase форму');

  Check(EncodeIdentifier('wsm_demo', EncodedUpper, ErrorText),
    'кодування зарезервованого ASCII-префікса');
  Check(EncodedUpper = 'wsm_a_demo', 'ASCII-префікс отримує escape-маркер');
  Check(DecodeIdentifier(EncodedUpper, Decoded) and (Decoded = 'wsm_demo'),
    'ASCII escape декодується без втрат');

  Check(EncodeIdentifier('wsm_a_demo', EncodedLower, ErrorText),
    'повторний ASCII escape');
  Check(EncodedLower = 'wsm_a_a_demo',
    'вже схожий на escape ідентифікатор не створює колізії');
  Check(DecodeIdentifier(EncodedLower, Decoded) and
    (Decoded = 'wsm_a_demo'), 'повторний escape декодується точно');

  Check(EncodeIdentifier('ordinary_name', EncodedUpper, ErrorText) and
    (EncodedUpper = 'ordinary_name'),
    'звичайні ASCII-ідентифікатори лишаються незмінними');

  Check(EncodeIdentifier('begin', EncodedUpper, ErrorText) and
    (EncodedUpper = 'wsm_r_begin'),
    'FPC reserved word у проєкції стає звичайним ідентифікатором');
  Check(DecodeIdentifier(EncodedUpper, Decoded) and (Decoded = 'begin'),
    'FPC reserved word escape зворотно декодується');
end;

procedure TestIdentifierLimitsAndUtf8;
var
  LongName, MaxName, BadUtf8, Encoded, ErrorText, Generated: UTF8String;
  Map: TPascalUaSourceMap;
  I: Integer;
begin
  MaxName := '';
  for I := 1 to 16 do
    MaxName := MaxName + #$D1#$8F;
  Check(EncodeIdentifier(MaxName, Encoded, ErrorText),
    'ALGO ідентифікатор рівно 16 символів приймається');

  LongName := MaxName + #$D1#$8F;
  Check(not EncodeIdentifier(LongName, Encoded, ErrorText),
    'ALGO ідентифікатор понад 16 символів відхиляється');
  Check(Pos('16', ErrorText) > 0,
    'помилка називає межу ALGO у 16 символів');

  Check(not EncodeIdentifier('_початок', Encoded, ErrorText),
    'ідентифікатор не може починатися з підкреслення');
  Check(not ProjectSource('_початок', Generated, Map, ErrorText),
    'проєкція відхиляє ідентифікатор із початковим підкресленням');
  Check(not ProjectSource('seventeen_char_id', Generated, Map, ErrorText),
    'проєкція відхиляє довгий ASCII-ідентифікатор ALGO');
  Check(ProjectSource('sixteen_char_id', Generated, Map, ErrorText),
    'проєкція приймає ASCII-ідентифікатор у межах 16 символів');

  BadUtf8 := 'x' + #$C3;
  Check(not ProjectSource(BadUtf8, Generated, Map, ErrorText),
    'неповна UTF-8 послідовність відхиляється');
  Check(Pos('UTF-8', ErrorText) > 0,
    'помилка UTF-8 має явну позицію');
end;

procedure TestPositionMap;
var
  Source, Generated: UTF8String;
  Map: TPascalUaSourceMap;
  SourceName, GeneratedName, SourceColon, GeneratedColon: SizeInt;
begin
  Source := 'початок' + #10 + '  Сума := 1;';
  Check(Project(Source, Generated, Map), 'позиційна карта будується');
  SourceColon := BytePos(UTF8String(':='), Source);
  SourceName := BytePos(UTF8String('  '), Source) + 2;
  GeneratedName := BytePos(UTF8String('wsm_u_'), Generated);
  GeneratedColon := BytePos(UTF8String(':='), Generated);

  Check(GeneratedByteToSourceByte(Map, GeneratedName) = SourceName,
    'початок заміненого ідентифікатора повертається точно');
  Check(SourceByteToGeneratedByte(Map, SourceName + 2) = GeneratedName,
    'внутрішня позиція зміненого ідентифікатора повертається до токена');
  Check((SourceColon > 0) and (GeneratedColon > 0) and
    (SourceByteToGeneratedByte(Map, SourceColon) = GeneratedColon),
    'незмінна ділянка після кодування має точну байтову позицію');
end;

begin
  Failures := 0;
  TestKeywordDictionary;
  TestPhrasesAndLineNumbers;
  TestCaseAndTokenBoundaries;
  TestStringsCommentsAndDirectives;
  TestIdentifierCodec;
  TestIdentifierLimitsAndUtf8;
  TestPositionMap;

  WriteLn('wsm_pascal_ua selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
