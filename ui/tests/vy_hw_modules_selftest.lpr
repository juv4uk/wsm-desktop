{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_hw_modules: збіг за зразком як fnmatch ядра, рішення про initrd.
  Перевіряються лише чисті функції — файлової системи не торкаємось.

  Запуск: vy_hw_modules_selftest --selftest }

program vy_hw_modules_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_hw_modules;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

procedure TestExact;
begin
  Check('точний збіг', HwFnMatch('abc', 'abc'));
  Check('точний не збігається', not HwFnMatch('abc', 'abd'));
  Check('різниця в регістрі', not HwFnMatch('abc', 'ABC'));
  Check('порожній зразок і рядок', HwFnMatch('', ''));
  Check('порожній зразок не матчить текст', not HwFnMatch('', 'a'));
end;

procedure TestStar;
begin
  Check('зірка матчить усе', HwFnMatch('*', 'будь-що'));
  Check('зірка матчить порожнє', HwFnMatch('*', ''));
  Check('префікс із зіркою', HwFnMatch('pci:*', 'pci:1234'));
  Check('зірка в середині', HwFnMatch('a*c', 'abbbc'));
  Check('зірка не матчить інший хвіст', not HwFnMatch('a*c', 'abbbd'));
end;

procedure TestQuestion;
begin
  Check('питання матчить один символ', HwFnMatch('a?c', 'abc'));
  Check('питання не матчить два', not HwFnMatch('a?c', 'abbc'));
  Check('питання не матчить порожнє', not HwFnMatch('a?c', 'ac'));
end;

procedure TestSet;
begin
  Check('набір матчить член', HwFnMatch('[abc]', 'b'));
  Check('набір не матчить нечлена', not HwFnMatch('[abc]', 'd'));
  Check('діапазон матчить', HwFnMatch('[a-z]', 'q'));
  Check('діапазон не матчить поза ним', not HwFnMatch('[a-z]', 'Q'));
  Check('заперечення матчить нечлена', HwFnMatch('[!abc]', 'd'));
  Check('заперечення не матчить члена', not HwFnMatch('[!abc]', 'a'));
end;

procedure TestBrokenPatterns;
begin
  { Обірваний зразок не має падати й не має матчити все підряд. }
  Check('незакритий набір не матчить', not HwFnMatch('[abc', 'a'));
  Check('незакритий заперечний набір не матчить',
    not HwFnMatch('[!abc', 'a'));
  Check('порожній набір не матчить', not HwFnMatch('[]', 'a'));
  Check('зразок довший за рядок', not HwFnMatch('abcdef', 'abc'));
end;

procedure TestInitrdWanted;
begin
  { Рішення ухвалюється за модалиасом; порожній вхід не має вимагати initrd. }
  Check('порожній модалиас не потребує initrd', not HwInitrdWanted(''));
  { Повторний виклик на тому самому вході дає той самий результат. }
  Check('рішення детерміноване',
    HwInitrdWanted('pci:v00008086d000015B8') = HwInitrdWanted('pci:v00008086d000015B8'));
end;

var
  WantSelftest: Boolean;
  I: Integer;

begin
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_hw_modules_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_hw_modules: самотест');
  TestExact;
  TestStar;
  TestQuestion;
  TestSet;
  TestBrokenPatterns;
  TestInitrdWanted;
  WriteLn;
  WriteLn(Format('Перевірок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('Є невдачі');
    Halt(1);
  end;
  WriteLn('усі перевірки пройдено');
  Halt(0);
end.
