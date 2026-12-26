{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Самотест точного значення (vy_exact, ADR 0046). Перевіряє інваріанти
  MakeNumber, розширення щабля драбини, названі відмови й обидві канонічні
  форми друку. Запуск: vy_exact_selftest --selftest
}
{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}
program vy_exact_selftest;

uses
  SysUtils, vy_exact;

var
  Checks, Failures: LongInt;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('ok   ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL ', Name);
  end;
end;

var
  E: TExactError;
  A, B, C: TExact;
  K: LongInt;

begin
  Checks := 0;
  Failures := 0;

  { драбина й ширина }
  Check('ширина 12 леґітимна', ExactWidthValid(12));
  Check('ширина 24 леґітимна', ExactWidthValid(24));
  Check('ширина 48 леґітимна', ExactWidthValid(48));
  Check('ширина 20 не леґітимна', not ExactWidthValid(20));
  Check('ширина 96 поза цією редакцією', not ExactWidthValid(96));
  Check('наступний щабель після 12 - 24', ExactNextWidth(12) = 24);
  Check('наступний щабель після 24 - 48', ExactNextWidth(24) = 48);
  Check('після 48 щабля немає', ExactNextWidth(48) = 0);

  { нуль і нормалізація }
  A := ExactZero(12, E);
  Check('нуль: 0/1 без знаку', (E = eeNone) and (A.Num = 0) and (A.Den = 1)
    and (not A.Negative));
  A := ExactMake(False, 2, 4, 12, E);
  Check('2/4 скорочується до 1/2', (E = eeNone) and (A.Num = 1) and (A.Den = 2));
  A := ExactMake(True, 6, 8, 12, E);
  Check('6/8 зі знаком: -3/4', (E = eeNone) and (A.Num = 3) and (A.Den = 4)
    and A.Negative);
  A := ExactMake(True, 0, 5, 12, E);
  Check('нуль ніколи не від''ємний', (E = eeNone) and (not A.Negative)
    and (A.Num = 0) and (A.Den = 1));

  { названі відмови }
  A := ExactMake(False, 1, 0, 12, E);
  Check('знаменник 0 - це eeDivZero', E = eeDivZero);
  A := ExactMake(False, 1, 2, 20, E);
  Check('ширина 20 - це eeBadWidth', E = eeBadWidth);
  A := ExactMake(False, 5000, 1, 12, E);
  Check('модуль за шириною - це eeOverflow', E = eeOverflow);

  { додавання й віднімання }
  A := ExactMake(False, 1, 3, 12, E);
  B := ExactMake(False, 1, 6, 12, E);
  C := ExactAdd(A, B, E);
  Check('1/3 + 1/6 = 1/2', (E = eeNone) and (C.Num = 1) and (C.Den = 2)
    and (not C.Negative));
  Check('після додавання gcd = 1', ExactGcd(C.Num, C.Den) = 1);
  A := ExactMake(False, 1, 2, 12, E);
  B := ExactMake(False, 1, 4, 12, E);
  C := ExactAdd(A, B, E);
  Check('1/2 + 1/4 = 3/4', (E = eeNone) and (C.Num = 3) and (C.Den = 4));
  A := ExactMake(False, 1, 3, 12, E);
  C := ExactSub(A, A, E);
  Check('1/3 - 1/3 = 0/1', (E = eeNone) and (C.Num = 0) and (C.Den = 1)
    and (not C.Negative));
  A := ExactMake(True, 1, 2, 12, E);
  B := ExactMake(False, 1, 3, 12, E);
  C := ExactAdd(A, B, E);
  Check('-1/2 + 1/3 = -1/6', (E = eeNone) and (C.Num = 1) and (C.Den = 6)
    and C.Negative);
  C := ExactSub(B, A, E);
  Check('1/3 - (-1/2) = 5/6', (E = eeNone) and (C.Num = 5) and (C.Den = 6)
    and (not C.Negative));

  { множення піднімає щабель }
  A := ExactMake(False, 1, 2, 12, E);
  B := ExactMake(False, 2, 3, 12, E);
  C := ExactMul(A, B, E);
  Check('1/2 * 2/3 = 1/3', (E = eeNone) and (C.Num = 1) and (C.Den = 3));
  Check('множення підняло щабель до 24', C.Width = 24);
  A := ExactMake(False, 4095, 1, 12, E);
  C := ExactMul(A, A, E);
  Check('4095 * 4095 у D24', (E = eeNone) and (C.Num = 16769025)
    and (C.Width = 24));
  A := ExactMake(False, QWord(1) shl 47, 1, 48, E);
  Check('2^47 у D48 приймається', E = eeNone);
  C := ExactMul(A, A, E);
  Check('2^47 * 2^47 не вкладається - eeOverflow', E = eeOverflow);

  { ділення }
  A := ExactMake(False, 1, 3, 12, E);
  B := ExactMake(False, 1, 6, 12, E);
  C := ExactDiv(A, B, E);
  Check('(1/3)/(1/6) = 2', (E = eeNone) and (C.Num = 2) and (C.Den = 1));
  Check('2 - ціле', ExactIsInteger(C));
  A := ExactMake(True, 1, 2, 12, E);
  B := ExactMake(False, 1, 4, 12, E);
  C := ExactDiv(A, B, E);
  Check('(-1/2)/(1/4) = -2', (E = eeNone) and (C.Num = 2) and C.Negative);
  B := ExactZero(12, E);
  C := ExactDiv(A, B, E);
  Check('ділення на нуль - eeDivZero', E = eeDivZero);

  { порівняння без float }
  A := ExactMake(False, 1, 3, 12, E);
  B := ExactMake(False, 1, 2, 12, E);
  K := ExactCompare(A, B, E);
  Check('1/3 < 1/2', (E = eeNone) and (K = -1));
  B := ExactMake(False, 2, 6, 12, E);
  K := ExactCompare(A, B, E);
  Check('1/3 = 2/6', (E = eeNone) and (K = 0));
  A := ExactMake(True, 1, 3, 12, E);
  B := ExactMake(False, 1, 3, 12, E);
  K := ExactCompare(A, B, E);
  Check('-1/3 < 1/3', (E = eeNone) and (K = -1));

  { друк }
  A := ExactMake(False, 1, 3, 12, E);
  Check('людська форма 1/3', ExactToText(A) = '1/3');
  Check('машинна форма 1/3 = #q2:1/11', ExactToWire(A) = '#q2:1/11');
  A := ExactMake(True, 1, 2, 12, E);
  Check('людська форма -1/2', ExactToText(A) = '-1/2');
  Check('машинна форма -1/2 = #q2:-1/10', ExactToWire(A) = '#q2:-1/10');
  A := ExactFromInt(-5, 12, E);
  Check('ціле -5 друкується без знаменника', ExactToText(A) = '-5');
  A := ExactFromInt(2, 12, E);
  Check('ціле 2 у D12 несе ширину: #d12:000000000010',
    ExactToWire(A) = '#d12:000000000010');

  { розбір і round-trip }
  A := ExactParse('1/3', 12, E);
  Check('розбір 1/3', (E = eeNone) and (A.Num = 1) and (A.Den = 3));
  Check('round-trip 1/3', ExactToText(A) = '1/3');
  A := ExactParse('-7/4', 12, E);
  Check('розбір -7/4 і round-trip', (E = eeNone) and (ExactToText(A) = '-7/4'));
  A := ExactParse('abc', 12, E);
  Check('нечисленний текст - eeBadText', E = eeBadText);
  A := ExactParse('1/0', 12, E);
  Check('1/0 - eeDivZero', E = eeDivZero);


  { Канонічна машинна форма за законом SENS: ті самі приклади, що в
    docs/canonical-serialization.md. }
  A := ExactFromInt(42, 12, E);
  Check('42 -> #d12:000000101010', ExactToWire(A) = '#d12:000000101010');
  A := ExactMake(False, 1, 2, 12, E);
  Check('1/2 -> #q2:1/10', ExactToWire(A) = '#q2:1/10');
  A := ExactMake(True, 5, 4, 12, E);
  Check('-5/4 -> #q2:-101/100', ExactToWire(A) = '#q2:-101/100');
  A := ExactZero(12, E);
  Check('нуль -> 0', ExactToWire(A) = '0');
  A := ExactMake(False, 1, 3, 12, E);
  B := ExactFromWire(ExactToWire(A), 12, E);
  Check('wire round-trip 1/3', (E = eeNone) and (B.Num = 1) and (B.Den = 3)
    and (not B.Negative));
  A := ExactFromInt(42, 12, E);
  B := ExactFromWire(ExactToWire(A), 12, E);
  Check('wire round-trip 42 відновлює ширину', (E = eeNone) and (B.Num = 42)
    and (B.Width = 12));
  B := ExactFromWire('#d12:1', 12, E);
  Check('#d12 з не тією кількістю бітів - eeBadText', E = eeBadText);
  B := ExactFromWire('сміття', 12, E);
  Check('не-wire текст - eeBadText', E = eeBadText);
  B := ExactFromWire('0', 12, E);
  Check('wire 0 -> нуль', (E = eeNone) and (B.Num = 0) and (B.Den = 1));

  { Десятковий вивід: округлення рівно одне, на останній цифрі. }
  A := ExactMake(False, 1, 3, 12, E);
  Check('1/3 -> 0.333 (nearest)', ExactToDecimal(A, 3, erNearest) = '0.333');
  A := ExactMake(False, 2, 3, 12, E);
  Check('2/3 -> 0.667 (nearest)', ExactToDecimal(A, 3, erNearest) = '0.667');
  A := ExactMake(False, 1, 2, 12, E);
  Check('1/2 -> 0.5', ExactToDecimal(A, 1, erNearest) = '0.5');
  A := ExactFromInt(42, 12, E);
  Check('42 -> 42.00', ExactToDecimal(A, 2, erNearest) = '42.00');
  A := ExactMake(True, 1, 2, 12, E);
  Check('-1/2 -> -0.50', ExactToDecimal(A, 2, erNearest) = '-0.50');
  A := ExactMake(False, 1, 8, 12, E);
  Check('1/8 -> 0.12 (down)', ExactToDecimal(A, 2, erDown) = '0.12');
  Check('1/8 -> 0.13 (up)', ExactToDecimal(A, 2, erUp) = '0.13');
  Check('1/8 -> 0.13 (nearest, рівно половина вгору)', ExactToDecimal(A, 2, erNearest) = '0.13');
  A := ExactMake(True, 1, 8, 12, E);
  Check('-1/8 -> -0.13 (down, до мінус нескінченності)',
    ExactToDecimal(A, 2, erDown) = '-0.13');
  Check('-1/8 -> -0.12 (up, до плюс нескінченності)',
    ExactToDecimal(A, 2, erUp) = '-0.12');
  Check('-1/8 -> -0.13 (nearest, половина від нуля)',
    ExactToDecimal(A, 2, erNearest) = '-0.13');
  Check('-1/8 -> -1 (down, нуль дробових цифр)',
    ExactToDecimal(A, 0, erDown) = '-1');
  Check('-1/8 -> 0 (up, нуль дробових цифр)',
    ExactToDecimal(A, 0, erUp) = '0');
  A := ExactMake(True, 1, 1000, 12, E);
  Check('-0.001 -> -0.01 (down)',
    ExactToDecimal(A, 2, erDown) = '-0.01');
  Check('-0.001 -> 0.00 (up)',
    ExactToDecimal(A, 2, erUp) = '0.00');
  Check('-0.001 -> 0.00 (nearest, без мінусового нуля)',
    ExactToDecimal(A, 2, erNearest) = '0.00');
  A := ExactMake(True, 999, 1000, 12, E);
  Check('-0.999 -> -1.00 (down із переносом)',
    ExactToDecimal(A, 2, erDown) = '-1.00');
  Check('-0.999 -> -0.99 (up)',
    ExactToDecimal(A, 2, erUp) = '-0.99');
  A := ExactMake(False, 999, 1000, 12, E);
  Check('999/1000 -> 1.00 (перенос через усі цифри)', ExactToDecimal(A, 2, erNearest) = '1.00');
  A := ExactZero(12, E);
  Check('нуль -> 0.00', ExactToDecimal(A, 2, erNearest) = '0.00');
  A := ExactMake(False, 1, 3, 12, E);
  Check('1/3 без дробової частини -> 0', ExactToDecimal(A, 0, erNearest) = '0');
  A := ExactMake(False, 2, 3, 12, E);
  Check('2/3 без дробової частини -> 1', ExactToDecimal(A, 0, erNearest) = '1');
  A := ExactMake(False, 1, 4, 12, E);
  Check('1/4 -> 0.25000 (точний, без округлення)', ExactToDecimal(A, 5, erNearest) = '0.25000');
  A := ExactMake(True, 1, 3, 12, E);
  Check('-1/3 без дробової частини -> 0 без знаку', ExactToDecimal(A, 0, erNearest) = '0');
  A := ExactMake(True, 1, 8, 12, E);
  Check('-1/8 -> -0.13 (знак при нульовій цілій частині)', ExactToDecimal(A, 2, erNearest) = '-0.13');

  { 128-бітні проміжні результати: суми й порівняння з великими
    знаменниками, які без них відмовляли б на добутку двох 40-бітних модулів. }
  A := ExactMake(False, 1, QWord(1) shl 40, 48, E);
  Check('1/2^40 у D48 приймається', E = eeNone);
  B := ExactMake(False, 1, 3 * (QWord(1) shl 40), 48, E);
  Check('1/(3*2^40) у D48 приймається', E = eeNone);
  C := ExactAdd(A, B, E);
  Check('1/2^40 + 1/(3*2^40) = 1/(3*2^38)', (E = eeNone) and (C.Num = 1)
    and (C.Den = 3 * (QWord(1) shl 38)));
  Check('сума з великими знаменниками лишається в D48', C.Width = 48);
  K := ExactCompare(A, B, E);
  Check('1/2^40 > 1/(3*2^40)', (E = eeNone) and (K = 1));
  A := ExactMake(False, QWord(1) shl 40, 3, 48, E);
  B := ExactMake(False, QWord(1) shl 40, 9, 48, E);
  C := ExactDiv(A, B, E);
  Check('(2^40/3)/(2^40/9) = 3', (E = eeNone) and (C.Num = 3) and (C.Den = 1));
  A := ExactMake(False, QWord(1) shl 23, 1, 24, E);
  C := ExactMul(A, A, E);
  Check('2^23 * 2^23 = 2^46 у D48', (E = eeNone) and (C.Num = QWord(1) shl 46)
    and (C.Width = 48));
  Check('після множення gcd = 1', ExactGcd(C.Num, C.Den) = 1);

  WriteLn;
  WriteLn('Перевірок: ', Checks, '; помилок: ', Failures);
  if Failures > 0 then
    Halt(1);
end.
