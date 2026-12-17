{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест моделі лінз: вибір лінзи й суворий контракт її значення. }
program vy_lens_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_lens;

var
  Failures: LongInt;
  Info: TLensInfo;
  ExactValue, LongValue: string;
  Utf8_62, Utf8_64: string;
  I: LongInt;

procedure Check(const N: string; Got, Want: LongInt);
begin
  if Got <> Want then
  begin
    WriteLn('FAIL: ', N, ': ', Got, ' <> ', Want);
    Inc(Failures);
  end
  else
    WriteLn('PASS: ', N);
end;

procedure CheckB(const N: string; Passed: Boolean);
begin
  if Passed then
    WriteLn('PASS: ', N)
  else
  begin
    WriteLn('FAIL: ', N);
    Inc(Failures);
  end;
end;

procedure CheckS(const N, Got, Want: string);
begin
  if Got <> Want then
  begin
    WriteLn('FAIL: ', N, ': "', Got, '" <> "', Want, '"');
    Inc(Failures);
  end
  else
    WriteLn('PASS: ', N);
end;

begin
  Failures := 0;
  Check('пакет → довіра', Ord(LensFor(lsPackage)), Ord(lkTrust));
  Check('пристрій → залізо', Ord(LensFor(lsDevice)), Ord(lkHardware));
  Check('програма → програма', Ord(LensFor(lsProgram)), Ord(lkProgram));
  Check('документ → без лінзи', Ord(LensFor(lsDocument)), Ord(lkNone));
  Check('порожнє місце → без лінзи', Ord(LensFor(lsNothing)), Ord(lkNone));
  Check('пакет показує', Ord(LensShows(lsPackage)), 1);
  Check('документ не показує', Ord(LensShows(lsDocument)), 0);
  CheckS('підпис довіри', LensInfo(lsPackage).Title, 'довіра');
  CheckS('підпис заліза', LensInfo(lsDevice).Title, 'залізо');
  CheckS('без лінзи — без підпису', LensInfo(lsNothing).Title, '');
  Check('лінза лише читає (пакет)', Ord(LensInfo(lsPackage).ReadOnly), 1);
  Check('лінза лише читає (пристрій)', Ord(LensInfo(lsDevice).ReadOnly), 1);

  { Значення від джерела даних має явний стан. }
  Info := LensInfo(lsPackage);
  CheckS('без значення — порожній рядок', Info.Value, '');
  Check('без значення — стан absent', Ord(Info.ValueState), Ord(lvsAbsent));

  Info := LensWithValue(lsPackage, 'довірено');
  CheckS('пакет: значення передано', Info.Value, 'довірено');
  CheckS('пакет: підпис лишився', Info.Title, 'довіра');
  Check('пакет: значення має стан present',
    Ord(Info.ValueState), Ord(lvsPresent));

  Info := LensWithValue(lsPackage, '');
  CheckS('порожнє значення не стає «гаразд»', Info.Value, '');
  Check('порожнє значення лишається absent',
    Ord(Info.ValueState), Ord(lvsAbsent));

  { Рівно 63 байти приймаються; 64 байти відхиляються без обрізання. }
  ExactValue := StringOfChar('x', LensValueMax);
  Info := LensWithValue(lsPackage, ExactValue);
  Check('межа 63 байти приймається',
    Ord(Info.ValueState), Ord(lvsPresent));
  Check('усі 63 байти збережено', Length(Info.Value), LensValueMax);

  LongValue := StringOfChar('x', LensValueMax + 1);
  Info := LensWithValue(lsPackage, LongValue);
  Check('64 байти відхиляються',
    Ord(Info.ValueState), Ord(lvsTooLong));
  CheckS('довге значення не обрізається до фальшивого підпису',
    Info.Value, '');

  { Перевіряємо саме байти UTF-8: ShortString не має розривати символ. }
  Utf8_62 := '';
  for I := 1 to 31 do
    Utf8_62 := Utf8_62 + #$D0 + #$96;
  Info := LensWithValue(lsPackage, Utf8_62);
  CheckB('31 двобайтовий символ (62 байти) прийнято повністю',
    (Length(Utf8_62) = 62) and
    (Info.ValueState = lvsPresent) and
    (Length(Info.Value) = 62) and (Info.Value = Utf8_62));

  Utf8_64 := '';
  for I := 1 to 32 do
    Utf8_64 := Utf8_64 + #$D0 + #$96;
  Info := LensWithValue(lsPackage, Utf8_64);
  CheckB('32 двобайтові символи (64 байти) відхилено без обрізання',
    (Length(Utf8_64) = 64) and
    (Info.ValueState = lvsTooLong) and (Info.Value = ''));

  Info := LensWithValue(lsDocument, 'x');
  CheckS('документ: значення передано', Info.Value, 'x');
  Check('документ: лінзи все одно немає',
    Ord(Info.Kind), Ord(lkNone));
  Check('лінза зі значенням лише читає', Ord(Info.ReadOnly), 1);

  if Failures > 0 then
  begin
    WriteLn('збоїв: ', Failures);
    Halt(1);
  end;
  WriteLn('vy_lens: усі перевірки пройдено');
end.
