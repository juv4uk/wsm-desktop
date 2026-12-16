{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_hw_profile: видобування PCI-ідентифікатора й відмови на хибному вході.
  Перевіряються лише чисті функції — файлової системи не торкаємось.

  Запуск: vy_hw_profile_selftest --selftest }

program vy_hw_profile_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_install_hw, vy_hw_profile;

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

procedure TestPciIdValid;
begin
  Check('звичайний модалиас',
    HwPciIdOf('pci:v00008086d000015B8sv00001028sd00000780bc02sc00i00') = '8086:15b8',
    HwPciIdOf('pci:v00008086d000015B8sv00001028sd00000780bc02sc00i00'));
  Check('верхній регістр стає нижнім',
    HwPciIdOf('pci:v000010DEd00001C03sv00000000sd00000000bc03sc00i00') = '10de:1c03',
    HwPciIdOf('pci:v000010DEd00001C03sv00000000sd00000000bc03sc00i00'));
  Check('мінімальна довжина приймається',
    HwPciIdOf('pci:v00001000d00002000') = '1000:2000',
    HwPciIdOf('pci:v00001000d00002000'));
end;

procedure TestPciIdRejected;
begin
  Check('порожній рядок', HwPciIdOf('') = '');
  Check('не PCI', HwPciIdOf('usb:v1D6Bp0002') = '');
  Check('інша шина', HwPciIdOf('acpi:PNP0C0A') = '');
  Check('короткий рядок', HwPciIdOf('pci:v00001000') = '');
  Check('без v на 5-й позиції', HwPciIdOf('pci:x00001000d00002000') = '');
  Check('без d на 14-й позиції', HwPciIdOf('pci:v00001000x00002000') = '');
  Check('не hex у вендорі', HwPciIdOf('pci:vZZZZZZZZd00002000') = '');
  Check('не hex у пристрої', HwPciIdOf('pci:v00001000dZZZZZZZZ') = '');
  { Ядро пише 8 цифр, але старші чотири мусять бути нулями. }
  Check('ненульові старші цифри вендора', HwPciIdOf('pci:v12341000d00002000') = '');
  Check('ненульові старші цифри пристрою', HwPciIdOf('pci:v00001000d12342000') = '');
end;

procedure TestProfileRejected;
var
  Info: THwProfileInfo;
  Err: string;
begin
  Err := HwProfileCheck('', Info);
  Check('порожній профіль відхиляється', Err <> '', 'прийнято');

  Err := HwProfileCheck('не json', Info);
  Check('сміття відхиляється', Err <> '', 'прийнято');

  Err := HwProfileCheck('[]', Info);
  Check('масив не є профілем', Err <> '', 'прийнято');

  Err := HwProfileCheck('{}', Info);
  Check('порожній об''єкт відхиляється', Err <> '', 'прийнято');
end;


procedure TestProfileMatches;
var
  Info: THwProfileInfo;
  Mods: THwTextArray;
  Ids: THwTextArray;
begin
  { Без жодного PCI-ідентифікатора профіль не може збігтися ні з чим. }
  FillChar(Info, SizeOf(Info), 0);
  SetLength(Mods, 1);
  Mods[0] := 'pci:v00008086d000015B8sv00000000sd00000000bc02sc00i00';
  Check('профіль без PCI-ідентифікаторів не збігається',
    not HwProfileMatches(Info, Mods));

  { MatchAny: досить одного збігу. }
  SetLength(Ids, 2);
  Ids[0] := '8086:15b8';
  Ids[1] := '10de:1c03';
  Info.PciIds := Ids;
  Info.MatchAny := True;
  Check('any: перший із двох збігається', HwProfileMatches(Info, Mods));

  SetLength(Ids, 1);
  Ids[0] := '10de:1c03';
  Info.PciIds := Ids;
  Info.MatchAny := True;
  Check('any: жоден не збігається', not HwProfileMatches(Info, Mods));

  { MatchAll: мусять збігтися всі. }
  SetLength(Ids, 2);
  Ids[0] := '8086:15b8';
  Ids[1] := '10de:1c03';
  Info.PciIds := Ids;
  Info.MatchAny := False;
  Check('all: не всі збіглися', not HwProfileMatches(Info, Mods));

  SetLength(Ids, 1);
  Ids[0] := '8086:15b8';
  Info.PciIds := Ids;
  Info.MatchAny := False;
  Check('all: єдиний збігається', HwProfileMatches(Info, Mods));

  { Порожній список пристроїв не має давати збіг навіть для all. }
  Mods := nil;
  Check('без пристроїв збігу немає', not HwProfileMatches(Info, Mods));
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
    WriteLn('usage: vy_hw_profile_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_hw_profile: самотест');
  TestPciIdValid;
  TestPciIdRejected;
  TestProfileRejected;
  TestProfileMatches;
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
