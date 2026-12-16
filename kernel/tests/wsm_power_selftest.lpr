{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест wsm.power: рішення про спосіб вимкнення й значення S5.

  Перевіряємо РІШЕННЯ, а не саме вимкнення: вимкнення машини з
  селфтесту означало б, що тест не може пройти. Тому винесено в чисті
  функції — WsmPowerChoose і WsmPowerS5Value. }
program wsm_power_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, wsm.power;

var
  Failures: LongInt;

procedure Check(const Name: string; Got, Want: LongInt);
begin
  if Got <> Want then
  begin
    WriteLn('FAIL: ', Name, ': отримано ', Got, ', треба ', Want);
    Inc(Failures);
  end
  else
    WriteLn('PASS: ', Name);
end;

begin
  Failures := 0;

  { ACPI, якщо адреса відома й парна. }
  Check('відома адреса PM1a → ACPI',
    Ord(WsmPowerChoose($0400, False)), Ord(ppAcpiS5));
  Check('ACPI важливіше за QEMU',
    Ord(WsmPowerChoose($0400, True)), Ord(ppAcpiS5));

  { Адреса невідома → QEMU, якщо це QEMU. }
  Check('адреса 0 + QEMU → порт QEMU',
    Ord(WsmPowerChoose(0, True)), Ord(ppQemuPort));

  { Невідома адреса й не QEMU → нема чим вимикати. }
  Check('нічого немає → ppNone',
    Ord(WsmPowerChoose(0, False)), Ord(ppNone));

  { Непарна адреса — недійсна: PM1a_CNT завжди парний порт. }
  Check('непарна адреса відкидається',
    Ord(WsmPowerChoose($0401, False)), Ord(ppNone));
  Check('непарна адреса + QEMU → порт QEMU',
    Ord(WsmPowerChoose($0401, True)), Ord(ppQemuPort));

  { S5: SLP_TYP у бітах 10..12, SLP_EN у 13. }
  Check('S5 при SLP_TYP=5', WsmPowerS5Value(5), $2000 or (5 shl 10));
  Check('S5 при SLP_TYP=0', WsmPowerS5Value(0), $2000);
  Check('SLP_EN встановлено', WsmPowerS5Value(7) and $2000, $2000);

  if Failures > 0 then
  begin
    WriteLn('wsm.power: ', Failures, ' помилок');
    Halt(1);
  end;
  WriteLn('wsm.power: усі перевірки пройдено');
end.
