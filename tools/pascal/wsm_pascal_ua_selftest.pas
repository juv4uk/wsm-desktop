{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Поведінкові самотести української проєкції Pascal. }
program wsm_pascal_ua_selftest;

{$mode objfpc}{$H+}
{$codepage utf8}

uses
  SysUtils, Classes, wsm_pascal_ua;

var
  Failures: LongInt;

procedure Check(const Condition: Boolean; const What: RawByteString);
begin
  if not Condition then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

procedure CheckTranslation(const Source, Expected: RawByteString;
  const What: RawByteString);
var
  OutputText, ErrorMessage: RawByteString;
  SourceMap: TPascalUASourceMap;
begin
  Check(TranslatePascalUA(Source, OutputText, SourceMap, ErrorMessage),
    What + ': переклад успішний (' + ErrorMessage + ')');
  Check(OutputText = Expected, What + ': точний результат');
end;

function CheckMapCoverage(const Source, OutputText: RawByteString;
  const SourceMap: TPascalUASourceMap): Boolean;
var
  I, NextSource, NextOutput: SizeInt;
begin
  NextSource := 0;
  NextOutput := 0;
  for I := Low(SourceMap) to High(SourceMap) do
  begin
    if (SourceMap[I].SourceOffset <> NextSource) or
       (SourceMap[I].OutputOffset <> NextOutput) then
      Exit(False);
    Inc(NextSource, SourceMap[I].SourceLength);
    Inc(NextOutput, SourceMap[I].OutputLength);
  end;
  Result := (NextSource = Length(Source)) and
    (NextOutput = Length(OutputText));
end;

procedure RunTests;
var
  Source, Expected, OutputText, ErrorMessage, BadUtf8: RawByteString;
  SourceMap: TPascalUASourceMap;
  SourceOffset, OutputOffset, MappedOffset, I: SizeInt;
begin
  Failures := 0;

  { 1. ALGO v2.0: слова переписуються тільки як цілі лексеми. }
  Source := 'програма Demo;'#10 +
    'змінні'#10 +
    '  ціна: integer;'#10 +
    'початок'#10 +
    '  ціна := 40 + 2;'#10 +
    'кінець.';
  Expected := 'program Demo;'#10 +
    'var'#10 +
    '  wsmua_u_d186d196d0bdd0b0: integer;'#10 +
    'begin'#10 +
    '  wsmua_u_d186d196d0bdd0b0 := 40 + 2;'#10 +
    'end.';
  CheckTranslation(Source, Expected, 'базова програма з українським ім''ям');

  { 2. Регістр ключових слів не впливає на результат. }
  CheckTranslation('ПРОГРАМА Demo; ПОЧАТОК КІНЕЦЬ.',
    'program Demo; begin end.', 'український верхній регістр');

  { 3. Двослівні ключові слова ALGO згортаються в одну лексему FPC. }
  CheckTranslation('для i := 3 вниз   до 1 виконати WriteLn(i);',
    'for i := 3 downto 1 do WriteLn(i);', 'фраза «вниз до»');
  CheckTranslation('мітки 10; йти'#10'до 10;',
    'label 10; goto 10;', 'фраза «йти до»');

  { 4. Підрядок не є ключовим словом. }
  CheckTranslation('початок_даних := 1; myprogram := 2;',
    'wsmua_u_d0bfd0bed187d0b0d182d0bed0ba5fd0b4d0b0d0bdd0b8d185 := 1; myprogram := 2;',
    'межі лексем');

  { 5. Рядки, коментарі, директиви та оператори лишаються незмінними. }
  Source := 'WriteLn(''початок кінець''); { програма початок } ' +
    '(*$IFDEF ПРОГРАМА*) // змінні'#10'  a := 5;';
  Expected := Source;
  CheckTranslation(Source, Expected, 'незмінні рядки й коментарі');

  { 6. ASCII-імена з зарезервованим префіксом теж кодуються окремо. }
  CheckTranslation('wsmua_u_d186d196d0bdd0b0 := 1;',
    'wsmua_a_77736d75615f755f64313836643139366430626464306230 := 1;',
    'уникнення колізій простору імен');

  { 6a. Екранований ідентифікатор не стає ключовим словом. }
  CheckTranslation('&початок := 1;',
    '&wsmua_u_d0bfd0bed187d0b0d182d0bed0ba := 1;',
    'екрановане кириличне ім’я');

  { 6b. UTF-8 BOM є маркером файлу, а не частиною першого токена. }
  Source := #$EF#$BB#$BF + 'програма Demo; початок кінець.';
  Expected := #$EF#$BB#$BF + 'program Demo; begin end.';
  CheckTranslation(Source, Expected, 'UTF-8 BOM');

  { 7. Карта суцільно покриває джерело й результат. }
  Source := 'програма Demo;'#10'початок'#10'кінець.';
  Check(TranslatePascalUA(Source, OutputText, SourceMap, ErrorMessage),
    'карта позицій: переклад');
  Check(CheckMapCoverage(Source, OutputText, SourceMap),
    'карта позицій: суцільне покриття');
  SourceOffset := Pos('початок', Source) - 1;
  OutputOffset := Pos('begin', OutputText) - 1;
  Check(MapPascalUASourceOffsetToOutput(SourceMap, SourceOffset, MappedOffset) and
    (MappedOffset = OutputOffset), 'карта позицій: джерело → FPC');
  Check(MapPascalUAOutputOffsetToSource(SourceMap, OutputOffset, MappedOffset) and
    (MappedOffset = SourceOffset), 'карта позицій: FPC → джерело');

  { 8. Некоректні дані та незакриті лексеми відхиляються. }
  BadUtf8 := #$C3;
  Check(not TranslatePascalUA(BadUtf8, OutputText, SourceMap, ErrorMessage),
    'відхиляється неповний UTF-8');
  Check(Pos('байтовий стовпець', ErrorMessage) > 0,
    'помилка містить позицію в початковому файлі');
  Check(not TranslatePascalUA('program Demo; { незакрито',
    OutputText, SourceMap, ErrorMessage), 'відхиляється незакритий коментар');
  Check(not TranslatePascalUA('WriteLn(''незакрито);',
    OutputText, SourceMap, ErrorMessage), 'відхиляється незакритий рядок');

  { 9. Довгі кириличні назви не обрізаються до колізії. }
  Source := 'а';
  for I := 1 to 80 do
    Source := Source + 'б';
  Source := Source + ' := 1;';
  Check(not TranslatePascalUA(Source, OutputText, SourceMap, ErrorMessage),
    'завеликий ідентифікатор відхиляється');
end;

function WriteSmoke(const Path: RawByteString): Boolean;
var
  Source, OutputText, ErrorMessage: RawByteString;
  SourceMap: TPascalUASourceMap;
  Stream: TFileStream;
begin
  Source := 'програма PascalUASmoke;'#10 +
    'змінні'#10 +
    '  результат: integer;'#10 +
    'початок'#10 +
    '  результат := 40 + 2;'#10 +
    '  якщо результат = 42 то'#10 +
    '    WriteLn(''PASCAL-UA-COMPILE-OK'');'#10 +
    'кінець.';
  Result := TranslatePascalUA(Source, OutputText, SourceMap, ErrorMessage);
  if not Result then
  begin
    WriteLn(ErrorMessage);
    Exit;
  end;

  Stream := TFileStream.Create(Path, fmCreate);
  try
    if Length(OutputText) > 0 then
      Stream.WriteBuffer(OutputText[1], Length(OutputText));
  finally
    Stream.Free;
  end;
end;

begin
  if (ParamCount = 2) and (ParamStr(1) = '--write-smoke') then
  begin
    if not WriteSmoke(ParamStr(2)) then
      Halt(1);
    Halt(0);
  end;

  RunTests;
  WriteLn('wsm_pascal_ua selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
