{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Вимір відхилення від «простої підмножини» Паскаля.

  Ідея: системний код має обходитися без класів, винятків,
  керованих рядків і динамічних масивів — щоб компілятор не
  підставляв за тебе прихований рантайм.

  Поточний код цьому не відповідає. Тому тут не заборона, а
  ратчет: числа зафіксовані в pascal-subset-baseline.txt, і
  перевірка падає, якщо якесь із них ВИРОСЛО. Зменшувати можна
  завжди.

  Bounded string[n] (1..255) є ShortString і не рахується
  керованим string. Некоректна форма лишається у бюджеті.

  Використання: wsm-pascal-subset КАТАЛОГ БАЗОВИЙ_ПЕРЕЛІК
                wsm-pascal-subset --selftest }

program wsm_pascal_subset;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes;

const
  { Порядок і назви мусять збігатися з базовим переліком. }
  MAXK = 5;
  Keys: array[0..MAXK - 1] of string =
    ('string', 'array of', 'try', 'TStringList', 'class');

type
  TCounts = array[0..MAXK - 1] of LongInt;

function IsIdentifierChar(C: Char): Boolean;
begin
  Result := C in ['a'..'z', 'A'..'Z', '0'..'9', '_'];
end;

function IsPascalWhitespace(C: Char): Boolean;
begin
  Result := C in [' ', #9, #10, #13];
end;

function SkipPascalWhitespace(const Text: string;
  Position: LongInt): LongInt;
begin
  Result := Position;
  while (Result <= Length(Text)) and
    IsPascalWhitespace(Text[Result]) do
    Inc(Result);
end;

{ Визнає лише повну bounded-форму string[n], де 1 <= n <= 255.
  Пробіли між частинами дозволені. Будь-яка неоднозначність,
  переповнення або некоректна форма повертає False, тобто слово
  string лишається у вимірюваному боргу. }
function HasValidShortStringSuffix(const Text: string;
  SuffixPosition: LongInt): Boolean;
var
  P, BoundLength, Digit: LongInt;
  HasDigit: Boolean;
begin
  Result := False;
  P := SkipPascalWhitespace(Text, SuffixPosition);
  if (P > Length(Text)) or (Text[P] <> '[') then
    Exit;
  Inc(P);
  P := SkipPascalWhitespace(Text, P);

  BoundLength := 0;
  HasDigit := False;
  while (P <= Length(Text)) and (Text[P] in ['0'..'9']) do
  begin
    HasDigit := True;
    Digit := Ord(Text[P]) - Ord('0');
    { Насичуємо значення на 256, щоб довільно довгий ввід
      не міг переповнити LongInt. }
    if BoundLength <= 255 then
    begin
      BoundLength := BoundLength * 10 + Digit;
      if BoundLength > 255 then
        BoundLength := 256;
    end;
    Inc(P);
  end;

  if not HasDigit then
    Exit;
  P := SkipPascalWhitespace(Text, P);
  if (P > Length(Text)) or (Text[P] <> ']') then
    Exit;
  Inc(P);

  { string[31]suffix не є повною bounded-формою типу. }
  if (P <= Length(Text)) and IsIdentifierChar(Text[P]) then
    Exit;

  Result := (BoundLength >= 1) and (BoundLength <= 255);
end;

function CountManagedStringWord(const Text: string): LongInt;
const
  Token = 'string';
var
  P, AfterToken: LongInt;
  IsWord: Boolean;
begin
  Result := 0;
  P := Pos(Token, Text);
  while P > 0 do
  begin
    IsWord := True;
    if (P > 1) and IsIdentifierChar(Text[P - 1]) then
      IsWord := False;

    AfterToken := P + Length(Token);
    if (AfterToken <= Length(Text)) and
      IsIdentifierChar(Text[AfterToken]) then
      IsWord := False;

    if IsWord and
      (not HasValidShortStringSuffix(Text, AfterToken)) then
      Inc(Result);

    P := Pos(Token, Text, P + Length(Token));
  end;
end;

function CountWord(const Text, Word: string): LongInt;
var
  P, I: LongInt;
  Before, After: Char;
  Ok: Boolean;
begin
  Result := 0;
  if Word = '' then
    Exit;
  P := Pos(Word, Text);
  while P > 0 do
  begin
    Ok := True;
    if P > 1 then
    begin
      Before := Text[P - 1];
      if IsIdentifierChar(Before) then
        Ok := False;
    end;
    I := P + Length(Word);
    if Ok and (I <= Length(Text)) then
    begin
      After := Text[I];
      if IsIdentifierChar(After) then
        Ok := False;
    end;
    if Ok then
      Inc(Result);
    P := Pos(Word, Text, P + 1);
  end;
end;

function CountInFile(const Path: string; var C: TCounts): Boolean;
var
  F: TStringList;
  I, K: LongInt;
  Line, Low_, WholeText: string;
begin
  Result := True;
  F := TStringList.Create;
  try
    try
      F.LoadFromFile(Path);
    except
      Exit(False);
    end;

    { string[n] може бути розділений пробілами або переведенням
      рядка, тому керований string рахуємо на повному тексті файла. }
    WholeText := LowerCase(F.Text);
    Inc(C[0], CountManagedStringWord(WholeText));

    for I := 0 to F.Count - 1 do
    begin
      Line := F[I];
      Low_ := LowerCase(Line);
      for K := 1 to MAXK - 1 do
      begin
        { Для решти категорій лишаємо той самий лічильник
          входжень із межами слова. }
        Inc(C[K], CountWord(Low_, LowerCase(Keys[K])));
      end;
    end;
  finally
    F.Free;
  end;
end;

procedure CheckStringCount(const Name, Source: string;
  Expected: LongInt; var Checks, Failures: LongInt);
var
  Actual: LongInt;
begin
  Inc(Checks);
  Actual := CountManagedStringWord(LowerCase(Source));
  if Actual = Expected then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name, ': очікувалося ', Expected,
      ', отримано ', Actual);
    Inc(Failures);
  end;
end;

procedure RunSelfTest;
var
  Checks, Failures: LongInt;
begin
  Checks := 0;
  Failures := 0;
  WriteLn('== Pascal managed-string ratchet self-test ==');

  CheckStringCount('plain string є керованим',
    'Value: string;', 1, Checks, Failures);
  CheckStringCount('string[1] є bounded ShortString',
    'Value: string[1];', 0, Checks, Failures);
  CheckStringCount('string[31] є bounded ShortString',
    'Title: string[31];', 0, Checks, Failures);
  CheckStringCount('string[63] є bounded ShortString',
    'Value: string[63];', 0, Checks, Failures);
  CheckStringCount('string[255] є bounded ShortString',
    'Value: string[255];', 0, Checks, Failures);
  CheckStringCount('пробіли між частинами bounded-форми',
    'Value: string [ 63 ];', 0, Checks, Failures);
  CheckStringCount('переведення рядка між string і [n]',
    'Value: string' + #10 + '[63];', 0, Checks, Failures);
  CheckStringCount('регістр не має значення',
    'Value: STRING[63];', 0, Checks, Failures);
  CheckStringCount('змішаний bounded та plain string',
    'Title: string[31]; Value: string;', 1, Checks, Failures);

  CheckStringCount('нульова межа — malformed',
    'Value: string[0];', 1, Checks, Failures);
  CheckStringCount('межа 256 — поза ShortString',
    'Value: string[256];', 1, Checks, Failures);
  CheckStringCount('порожня межа — malformed',
    'Value: string[];', 1, Checks, Failures);
  CheckStringCount('нечислова межа — malformed',
    'Value: string[abc];', 1, Checks, Failures);
  CheckStringCount('відсутня закривальна дужка — malformed',
    'Value: string[31;', 1, Checks, Failures);
  CheckStringCount('закривальна дужка злитa з ідентифікатором',
    'Value: string[31]suffix;', 1, Checks, Failures);
  CheckStringCount('довга межа без переповнення лічильника',
    'Value: string[999999999999999999999999999999];',
    1, Checks, Failures);

  CheckStringCount('префікс ідентифікатора не є словом string',
    'mystring[31];', 0, Checks, Failures);
  CheckStringCount('суфікс ідентифікатора не є словом string',
    'stringValue;', 0, Checks, Failures);
  CheckStringCount('цифра продовжує ідентифікатор',
    'string2;', 0, Checks, Failures);

  WriteLn;
  WriteLn('Перевірок: ', Checks, ', провалів: ', Failures);
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end;

var
  SR: TSearchRec;
  Current, Base: TCounts;
  F: TStringList;
  K, I, Grew: LongInt;
  Parts: TStringList;
begin
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
  begin
    RunSelfTest;
    Halt(0);
  end;

  if ParamCount < 2 then
  begin
    WriteLn('Використання: wsm-pascal-subset КАТАЛОГ БАЗОВИЙ_ПЕРЕЛІК');
    WriteLn('              wsm-pascal-subset --selftest');
    Halt(2);
  end;

  for K := 0 to MAXK - 1 do
    Current[K] := 0;

  if FindFirst(IncludeTrailingPathDelimiter(ParamStr(1)) + '*.pas',
    faAnyFile, SR) = 0 then
  try
    repeat
      if (SR.Attr and faDirectory) = 0 then
        CountInFile(IncludeTrailingPathDelimiter(ParamStr(1)) + SR.Name,
          Current);
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;

  { Базовий перелік: рядки виду "string=1407". }
  for K := 0 to MAXK - 1 do
    Base[K] := 0;
  F := TStringList.Create;
  Parts := TStringList.Create;
  try
    F.LoadFromFile(ParamStr(2));
    for I := 0 to F.Count - 1 do
    begin
      Parts.Clear;
      Parts.Delimiter := '=';
      Parts.StrictDelimiter := True;
      Parts.DelimitedText := Trim(F[I]);
      if Parts.Count = 2 then
        for K := 0 to MAXK - 1 do
          if Parts[0] = Keys[K] then
            Base[K] := StrToIntDef(Parts[1], 0);
    end;
  finally
    F.Free;
    Parts.Free;
  end;

  Grew := 0;
  for K := 0 to MAXK - 1 do
  begin
    WriteLn(Format('%-12s %5d  (база %5d)',
      [Keys[K], Current[K], Base[K]]));
    if Current[K] > Base[K] then
    begin
      WriteLn('::error::', Keys[K], ' стало більше за базу (',
        Current[K], ' > ', Base[K],
        ') — підмножина має лише звужуватися');
      Inc(Grew);
    end;
  end;

  if Grew > 0 then
    Halt(1);
  WriteLn('підмножина: відхилення не зросло');
end.
