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
  Check('порожній заперечний набір не матчить', not HwFnMatch('[!]', 'a'));
  Check('незакритий набір після префікса не матчить',
    not HwFnMatch('x[abc', 'xa'));
  Check('зразок довший за рядок', not HwFnMatch('abcdef', 'abc'));
end;

procedure TestInitrdWanted;
begin
  { PCI: клас 01 — сховище; 0c/03 — USB-контролер; мережа не потрібна для root. }
  Check('порожній модалиас не потребує initrd', not HwInitrdWanted(''));
  Check('PCI storage потребує initrd',
    HwInitrdWanted('pci:v00008086d000015B8sv00000000sd00000000bc01sc06i01'));
  Check('PCI USB controller потребує initrd',
    HwInitrdWanted('pci:v00008086d00001E31sv00000000sd00000000bc0Csc03i30'));
  Check('PCI network не потребує initrd',
    not HwInitrdWanted('pci:v00008086d000010D3sv00000000sd00000000bc02sc00i00'));
  { "bc" усередині hex vendor ID не має затіняти справжній маркер класу. }
  Check('PCI vendor ID із bc не ламає визначення класу',
    HwInitrdWanted('pci:v0000abcdd00001234sv00000000sd00000000bc01sc06i01'));

  { USB: storage та HID; мультимедійні пристрої не є умовою монтування root. }
  Check('USB storage потребує initrd',
    HwInitrdWanted('usb:v0781p5567d0100dc00dsc00dp00ic08isc06ip50in00'));
  Check('USB HID потребує initrd',
    HwInitrdWanted('usb:v046DpC31Cd0100dc00dsc00dp00ic03isc01ip01'));
  Check('USB audio не потребує initrd',
    not HwInitrdWanted('usb:v1234p5678d0100dc01dsc01dp00ic01isc01ip00'));

  { virtio: block і 9p можуть бути кореневим сховищем; network — ні. }
  Check('virtio block потребує initrd',
    HwInitrdWanted('virtio:d00000002v00000001'));
  Check('virtio 9p потребує initrd',
    HwInitrdWanted('virtio:d00000009v00000001'));
  Check('virtio network не потребує initrd',
    not HwInitrdWanted('virtio:d00000001v00000001'));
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
