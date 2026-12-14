{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Самоперевірка клавіатурних розкладок ENG/УКР.
  Перевіряє фізичні клавіші, модифікатори, перемикання та байти Free Vision.
  Лише FPC і пам'ять; LCL, пристрої й мережа не використовуються.

  Запуск: vy_layout_selftest --selftest
}

program vy_layout_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_layout, vy_events;

type
  TExpectedChars = array[0..25] of string;
  TExpectedPunct = array[0..10] of string;

const
  UkLowerExpected: TExpectedChars = (
    'ф', 'и', 'с', 'в', 'у', 'а', 'п', 'р', 'ш', 'о', 'л', 'д', 'ь',
    'т', 'щ', 'з', 'й', 'к', 'і', 'е', 'г', 'м', 'ц', 'ч', 'н', 'я');
  UkUpperExpected: TExpectedChars = (
    'Ф', 'И', 'С', 'В', 'У', 'А', 'П', 'Р', 'Ш', 'О', 'Л', 'Д', 'Ь',
    'Т', 'Щ', 'З', 'Й', 'К', 'І', 'Е', 'Г', 'М', 'Ц', 'Ч', 'Н', 'Я');
  UsPunctPlainExpected: TExpectedPunct = (
    '-', '=', '[', ']', ';', '''', '`', '\', ',', '.', '/');
  UsPunctShiftExpected: TExpectedPunct = (
    '_', '+', '{', '}', ':', '"', '~', '|', '<', '>', '?');
  UkPunctPlainExpected: TExpectedPunct = (
    '-', '=', 'х', 'ї', 'ж', 'є', '''', 'ґ', 'б', 'ю', '.');
  UkPunctShiftExpected: TExpectedPunct = (
    '_', '+', 'Х', 'Ї', 'Ж', 'Є', '~', 'Ґ', 'Б', 'Ю', ',');

var
  Checks: LongInt = 0;
  Failures: LongInt = 0;

procedure Check(const Name: string; Condition: Boolean;
  const Expected, Actual: string);
begin
  Inc(Checks);
  if Condition then
    WriteLn('  PASS  ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('  FAIL  ', Name, ' (очікувалося "', Expected,
      '", отримано "', Actual, '")');
  end;
end;

procedure CheckText(const Name: string; Layout, Key, Mods: LongInt;
  const Expected: string);
var
  Actual: string;
begin
  Actual := KeyText(Layout, Key, Mods);
  Check(Name, Actual = Expected, Expected, Actual);
end;

procedure TestNamesAndToggle;
begin
  WriteLn('== Назви й перемикання розкладок ==');
  Check('назва ENG', LayoutName(LayoutUs) = 'ENG',
    'ENG', LayoutName(LayoutUs));
  Check('назва УКР', LayoutName(LayoutUk) = 'УКР',
    'УКР', LayoutName(LayoutUk));
  Check('ENG має ідентифікатор 0', LayoutUs = 0, '0', IntToStr(LayoutUs));
  Check('УКР має ідентифікатор 1', LayoutUk = 1, '1', IntToStr(LayoutUk));

  LayoutCur := LayoutUs;
  LayoutToggle;
  Check('перемикання ENG → УКР', LayoutCur = LayoutUk,
    '1', IntToStr(LayoutCur));
  LayoutToggle;
  Check('перемикання УКР → ENG', LayoutCur = LayoutUs,
    '0', IntToStr(LayoutCur));
  LayoutCur := LayoutCount + 1;
  LayoutToggle;
  Check('перемикання нормалізує значення за модулем',
    LayoutCur = 0, '0', IntToStr(LayoutCur));
end;

procedure TestLetters;
var
  I, Key: LongInt;
begin
  WriteLn('== Усі літери в обох розкладках ==');
  for I := 0 to 25 do
  begin
    Key := Ord('a') + I;
    CheckText('ENG мала літера ' + Chr(Key), LayoutUs, Key, 0,
      Chr(Key));
    CheckText('ENG велика літера ' + Chr(Key - 32), LayoutUs, Key,
      modShift, Chr(Key - 32));
    CheckText('УКР мала літера ' + IntToStr(I), LayoutUk, Key, 0,
      UkLowerExpected[I]);
    CheckText('УКР велика літера ' + IntToStr(I), LayoutUk, Key,
      modShift, UkUpperExpected[I]);
  end;
end;

procedure TestDigits;
var
  I, Key: LongInt;
  ShiftUs, ShiftUk: string;
begin
  WriteLn('== Цифри та Shift ==');
  ShiftUs := ')!@#$%^&*(';
  ShiftUk := ')!"#;%:?*(';
  for I := 0 to 9 do
  begin
    Key := Ord('0') + I;
    CheckText('ENG цифра ' + Chr(Key), LayoutUs, Key, 0, Chr(Key));
    CheckText('УКР цифра ' + Chr(Key), LayoutUk, Key, 0, Chr(Key));
    CheckText('ENG Shift+цифра ' + Chr(Key), LayoutUs, Key,
      modShift, ShiftUs[I + 1]);
    CheckText('УКР Shift+цифра ' + Chr(Key), LayoutUk, Key,
      modShift, ShiftUk[I + 1]);
  end;
end;

procedure TestPunctuation;
var
  I, Key: LongInt;
begin
  WriteLn('== Розділові клавіші ==');
  for I := 0 to 10 do
  begin
    Key := kMinus + I;
    CheckText('ENG пунктуація без Shift ' + IntToStr(I), LayoutUs,
      Key, 0, UsPunctPlainExpected[I]);
    CheckText('ENG пунктуація із Shift ' + IntToStr(I), LayoutUs,
      Key, modShift, UsPunctShiftExpected[I]);
    CheckText('УКР пунктуація без Shift ' + IntToStr(I), LayoutUk,
      Key, 0, UkPunctPlainExpected[I]);
    CheckText('УКР пунктуація із Shift ' + IntToStr(I), LayoutUk,
      Key, modShift, UkPunctShiftExpected[I]);
  end;
  CheckText('клавіша перед пунктуацією невідома', LayoutUs,
    kMinus - 1, 0, '');
  CheckText('клавіша після пунктуації невідома', LayoutUk,
    kSlash + 1, 0, '');
end;

procedure TestModifiersAndSpecialKeys;
begin
  WriteLn('== Модифікатори й спеціальні клавіші ==');
  CheckText('пропуск ENG', LayoutUs, kSpace, 0, ' ');
  CheckText('пропуск УКР', LayoutUk, kSpace, 0, ' ');
  CheckText('пропуск із Shift', LayoutUk, kSpace, modShift, ' ');
  CheckText('Ctrl не друкує символ', LayoutUs, Ord('a'), modCtrl, '');
  CheckText('Alt не друкує символ', LayoutUk, Ord('a'), modAlt, '');
  CheckText('Super не друкує символ', LayoutUk, Ord('a'), modSuper, '');
  CheckText('Ctrl+Shift не друкує символ', LayoutUk, Ord('a'),
    modCtrl or modShift, '');
  CheckText('Alt+Shift не друкує символ', LayoutUs, Ord('a'),
    modAlt or modShift, '');
  CheckText('Ctrl+Alt не друкує символ', LayoutUs, Ord('a'),
    modCtrl or modAlt, '');
  CheckText('функціональна клавіша не друкує символ', LayoutUs,
    kF1, 0, '');
  CheckText('стрілка не друкує символ', LayoutUk, kLeft, 0, '');
  CheckText('клавіша поза діапазонами не друкує символ', LayoutUs,
    -1, 0, '');
end;

procedure TestFpBytes;
begin
  WriteLn('== Відображення UTF-8 у байти Free Vision ==');
  Check('ASCII A зберігає код байта', FpByteOfText('A') = Ord('A'),
    '65', IntToStr(FpByteOfText('A')));
  Check('пропуск зберігає код байта', FpByteOfText(' ') = Ord(' '),
    '32', IntToStr(FpByteOfText(' ')));
  Check('велика А має перший слот абетки',
    FpByteOfText('А') = $80, '$80',
    IntToHex(FpByteOfText('А'), 2));
  Check('велика Я має останній слот великих літер',
    FpByteOfText('Я') = $A0, '$A0',
    IntToHex(FpByteOfText('Я'), 2));
  Check('мала а починає малі літери',
    FpByteOfText('а') = $A1, '$A1',
    IntToHex(FpByteOfText('а'), 2));
  Check('мала я має останній слот абетки',
    FpByteOfText('я') = $F5, '$F5',
    IntToHex(FpByteOfText('я'), 2));

  Check('порожній рядок не має байта', FpByteOfText('') = 0,
    '0', IntToStr(FpByteOfText('')));
  Check('два ASCII символи не є одним символом',
    FpByteOfText('AB') = 0, '0', IntToStr(FpByteOfText('AB')));
  Check('дві українські літери не є одним символом',
    FpByteOfText('аб') = 0, '0', IntToStr(FpByteOfText('аб')));
  Check('літера поза абеткою не має слота',
    FpByteOfText('é') = 0, '0', IntToStr(FpByteOfText('é')));
  Check('чотирибайтовий символ не має слота',
    FpByteOfText('😀') = 0, '0', IntToStr(FpByteOfText('😀')));
  Check('обірваний двобайтовий UTF-8 відхилено',
    FpByteOfText(#$D0) = 0, '0',
    IntToStr(FpByteOfText(#$D0)));
  Check('некоректна двобайтова послідовність відхилена',
    FpByteOfText(#$C0#$AF) = 0, '0',
    IntToStr(FpByteOfText(#$C0#$AF)));
  Check('послідовність continuation-байтів відхилена',
    FpByteOfText(#$80#$80#$80#$80) = 0, '0',
    IntToStr(FpByteOfText(#$80#$80#$80#$80)));
end;

var
  I: LongInt;
  WantSelftest: Boolean;
begin
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('Використання: vy_layout_selftest --selftest');
    Halt(2);
  end;

  TestNamesAndToggle;
  TestLetters;
  TestDigits;
  TestPunctuation;
  TestModifiersAndSpecialKeys;
  TestFpBytes;

  WriteLn;
  WriteLn('Перевірок: ', Checks, ', невдач: ', Failures);
  if Failures > 0 then
    Halt(1);
  WriteLn('усі перевірки пройдено');
  Halt(0);
end.
