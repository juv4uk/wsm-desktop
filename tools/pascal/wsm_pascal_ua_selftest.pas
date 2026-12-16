{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }

program wsm_pascal_ua_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, wsm_pascal_ua;

var
  Failures: LongInt;

procedure Check(const Condition: Boolean; const Name: string);
begin
  if Condition then
    WriteLn('PASS ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

function Project(const Source: RawByteString;
  out Generated: RawByteString; out Positions: TPositionMap;
  out Identifiers: TIdentifierMap): Boolean;
var
  ErrorText: string;
begin
  Result := ProjectToFPC(Source, Generated, Positions, Identifiers, ErrorText);
  if not Result then
    WriteLn(StdErr, 'projection error: ', ErrorText);
end;

procedure TestKeywordDictionary;
var
  Source, Expected, Generated: RawByteString;
  Positions: TPositionMap;
  Identifiers: TIdentifierMap;
begin
  Source := 'та масив початок випадок константи виконати інакше кінець ' +
    'для функція якщо не із або процедура програма запис повторювати ' +
    'то до типи покине змінні поки мітки рядки div mod';
  Expected := 'and array begin case const do else end for function if not ' +
    'of or procedure program record repeat then to type until var while ' +
    'label string div mod';
  Check(Project(Source, Generated, Positions, Identifiers),
    'словник ALGO v2.0 проєктується');
  Check(Generated = Expected, 'усі 26 відповідностей словника точні');
end;

procedure TestPhraseAndCase;
var
  Generated: RawByteString;
  Positions: TPositionMap;
  Identifiers: TIdentifierMap;
begin
  Check(Project('вниз  до'#9'йти до до', Generated, Positions, Identifiers),
    'ALGO-фрази проєктуються');
  Check(Generated = 'downto'#9'goto to',
    'вниз до / йти до мають пріоритет над окремим до');

  Check(Project('ПРОГРАМА Початок; ЯКЩО X ТО КІНЕЦЬ.',
    Generated, Positions, Identifiers), 'Unicode-регістр розпізнається');
  Check(Generated = 'program begin; if X then end.',
    'великі українські ключові слова мають ті самі відповідності');
end;

procedure TestTokenBoundaries;
var
  Generated: RawByteString;
  Positions: TPositionMap;
  Identifiers: TIdentifierMap;
begin
  Check(Project('якщось := якщо_значення;', Generated,
    Positions, Identifiers), 'межі ідентифікаторів обробляються');
  Check((Pos('if', Generated) = 0) and
        (Length(Identifiers) = 2) and
        (Pos('wsmua_', Generated) > 0),
    'ключове слово не замінюється всередині ідентифікатора');
end;

procedure TestUnchangedRegions;
var
  Source, Expected, Generated: RawByteString;
  Positions: TPositionMap;
  Identifiers: TIdentifierMap;
begin
  Source := 'рядки := ''початок''; { кінець } (* змінні *) // якщо' + #10 +
    '{ + #10 +
    '{ зовнішній (* вкладений begin *) коментар }' + #10;
  Expected := 'string := ''початок''; { кінець } (* змінні *) // якщо' + #10 +
    '{$IFDEF DEBUG}' + #10 +
    '{ зовнішній (* вкладений begin *) коментар }' + #10;
  Check(Project(Source, Generated, Positions, Identifiers),
    'рядки, коментарі та директиви розбираються');
  Check(Generated = Expected,
    'рядки, коментарі, директиви та їхні байти не змінюються');

  Source := '  програма X;' + #10 + '  початок '#9 +
    'X := 12 + 3;' + #10 + 'кінець.';
  Expected := '  program X;' + #10 + '  begin '#9 +
    'X := 12 + 3;' + #10 + 'end.';
  Check(Project(Source, Generated, Positions, Identifiers),
    'числа, оператори та пробіли переживають проєкцію');
  Check(Generated = Expected,
    'пробіли, табуляція, переводи рядків, числа й оператори точні');
end;

procedure TestIdentifierEncoding;
var
  Generated, Decoded: RawByteString;
  Positions: TPositionMap;
  Identifiers: TIdentifierMap;
begin
  Check(Project('Сума := сума;', Generated, Positions, Identifiers),
    'кириличні ідентифікатори кодуються');
  Check((Length(Identifiers) = 1) and
        (Pos(Identifiers[0].GeneratedIdentifier + ' := ' +
          Identifiers[0].GeneratedIdentifier, Generated) > 0),
    'регістронезалежні варіанти імені мають один ASCII-ідентифікатор');
  Check(DecodeIdentifier(Identifiers[0].GeneratedIdentifier,
    Identifiers, Decoded) and (Decoded = 'Сума'),
    'таблиця кодування відновлює написання першої появи');

  Check(Project('wsmua_d0b0 := 1; а := 2;', Generated,
    Positions, Identifiers), 'колізія ASCII-імені обробляється');
  Check((Length(Identifiers) = 1) and
        (Identifiers[0].GeneratedIdentifier = 'wsmua_d0b0_1'),
    'колізія з наявним ASCII-ідентифікатором усувається суфіксом');
end;

procedure TestPositionMap;
var
  Generated: RawByteString;
  Positions: TPositionMap;
  Identifiers: TIdentifierMap;
begin
  Check(Project('початок', Generated, Positions, Identifiers),
    'позиційна мапа створюється');
  Check((Generated = 'begin') and (Length(Positions) = 1),
    'заміна слова утворює один позиційний діапазон');
  Check((GeneratedToSourceOffset(Positions, 2) = 0) and
        (SourceToGeneratedOffset(Positions, 4) = 0),
    'позиції всередині заміненого слова ведуть на його початок');

  Check(Project('вниз'#9'до', Generated, Positions, Identifiers),
    'позиційна мапа фрази створюється');
  Check((Generated = 'downto') and
        (GeneratedToSourceOffset(Positions, 4) = 0) and
        (SourceToGeneratedOffset(Positions, 8) = 0),
    'байти всієї фрази відображаються на початок downto');
end;

procedure TestErrors;
var
  Generated: RawByteString;
  Positions: TPositionMap;
  Identifiers: TIdentifierMap;
  LongName: RawByteString;
  I: LongInt;
begin
  Check(not Project('''незакритий', Generated, Positions, Identifiers),
    'незакритий рядок відхиляється');
  Check(not Project('{ незакритий коментар', Generated, Positions, Identifiers),
    'незакритий коментар відхиляється');

  LongName := '';
  for I := 1 to 70 do
    LongName := LongName + 'а';
  Check(not Project(LongName + ' := 1;', Generated, Positions, Identifiers),
    'надто довгий закодований ідентифікатор відхиляється без обрізання');
end;

begin
  Failures := 0;
  TestKeywordDictionary;
  TestPhraseAndCase;
  TestTokenBoundaries;
  TestUnchangedRegions;
  TestIdentifierEncoding;
  TestPositionMap;
  TestErrors;
  WriteLn('wsm_pascal_ua_selftest: ', Failures, ' failure(s)');
  if Failures <> 0 then
    Halt(1);
end.
 + 'IFDEF DEBUG}' + #10 +
    '{ зовнішній (* вкладений begin *) коментар }' + #10;
  Expected := 'string := ''початок''; { кінець } (* змінні *) // якщо' + #10 +
    '{$IFDEF DEBUG}' + #10 +
    '{ зовнішній (* вкладений begin *) коментар }' + #10;
  Check(Project(Source, Generated, Positions, Identifiers),
    'рядки, коментарі та директиви розбираються');
  Check(Generated = Expected,
    'рядки, коментарі, директиви та їхні байти не змінюються');

  Source := '  програма X;' + #10 + '  початок '#9 +
    'X := 12 + 3;' + #10 + 'кінець.';
  Expected := '  program X;' + #10 + '  begin '#9 +
    'X := 12 + 3;' + #10 + 'end.';
  Check(Project(Source, Generated, Positions, Identifiers),
    'числа, оператори та пробіли переживають проєкцію');
  Check(Generated = Expected,
    'пробіли, табуляція, переводи рядків, числа й оператори точні');
end;

procedure TestIdentifierEncoding;
var
  Generated, Decoded: RawByteString;
  Positions: TPositionMap;
  Identifiers: TIdentifierMap;
begin
  Check(Project('Сума := сума;', Generated, Positions, Identifiers),
    'кириличні ідентифікатори кодуються');
  Check((Length(Identifiers) = 1) and
        (Pos(Identifiers[0].GeneratedIdentifier + ' := ' +
          Identifiers[0].GeneratedIdentifier, Generated) > 0),
    'регістронезалежні варіанти імені мають один ASCII-ідентифікатор');
  Check(DecodeIdentifier(Identifiers[0].GeneratedIdentifier,
    Identifiers, Decoded) and (Decoded = 'Сума'),
    'таблиця кодування відновлює написання першої появи');

  Check(Project('wsmua_d0b0 := 1; а := 2;', Generated,
    Positions, Identifiers), 'колізія ASCII-імені обробляється');
  Check((Length(Identifiers) = 1) and
        (Identifiers[0].GeneratedIdentifier = 'wsmua_d0b0_1'),
    'колізія з наявним ASCII-ідентифікатором усувається суфіксом');
end;

procedure TestPositionMap;
var
  Generated: RawByteString;
  Positions: TPositionMap;
  Identifiers: TIdentifierMap;
begin
  Check(Project('початок', Generated, Positions, Identifiers),
    'позиційна мапа створюється');
  Check((Generated = 'begin') and (Length(Positions) = 1),
    'заміна слова утворює один позиційний діапазон');
  Check((GeneratedToSourceOffset(Positions, 2) = 0) and
        (SourceToGeneratedOffset(Positions, 4) = 0),
    'позиції всередині заміненого слова ведуть на його початок');

  Check(Project('вниз'#9'до', Generated, Positions, Identifiers),
    'позиційна мапа фрази створюється');
  Check((Generated = 'downto') and
        (GeneratedToSourceOffset(Positions, 4) = 0) and
        (SourceToGeneratedOffset(Positions, 8) = 0),
    'байти всієї фрази відображаються на початок downto');
end;

procedure TestErrors;
var
  Generated: RawByteString;
  Positions: TPositionMap;
  Identifiers: TIdentifierMap;
  LongName: RawByteString;
  I: LongInt;
begin
  Check(not Project('''незакритий', Generated, Positions, Identifiers),
    'незакритий рядок відхиляється');
  Check(not Project('{ незакритий коментар', Generated, Positions, Identifiers),
    'незакритий коментар відхиляється');

  LongName := '';
  for I := 1 to 70 do
    LongName := LongName + 'а';
  Check(not Project(LongName + ' := 1;', Generated, Positions, Identifiers),
    'надто довгий закодований ідентифікатор відхиляється без обрізання');
end;

begin
  Failures := 0;
  TestKeywordDictionary;
  TestPhraseAndCase;
  TestTokenBoundaries;
  TestUnchangedRegions;
  TestIdentifierEncoding;
  TestPositionMap;
  TestErrors;
  WriteLn('wsm_pascal_ua_selftest: ', Failures, ' failure(s)');
  if Failures <> 0 then
    Halt(1);
end.
