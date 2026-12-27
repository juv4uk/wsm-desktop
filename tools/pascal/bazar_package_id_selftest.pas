{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Самотест граматики ID пакета (ui/src/vy_package_id.pas), pure FPC без LCL.

  Закон: канонічний ID "ім'я-версія-7hex" приймається.
  Мутанти: кожен відступ від граматики відхиляється - неповний або великий хеш,
  відсутня версія, шлях, великі літери в імені, задовге ім'я чи версія.
  Тест не залежить від картки пакета: юніт без uses, тому й перевіряємо лише його.
}
program bazar_package_id_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, vy_package_id, cwstring, wsm_utf8_locale;

var
  Passed: LongInt;

procedure Check(Condition: Boolean; const Name: string);
begin
  { У FPC mode немає raise (#3417): відмова це той самий FAIL і код 1. }
  if not Condition then
  begin
    WriteLn('FAIL: ', Name);
    Halt(1);
  end;
  Inc(Passed);
  WriteLn('PASS: ', Name);
end;

begin
  Passed := 0;
  { Закон: правильний ID проходить. }
  Check(PackageIdValid('hello-1.0-0123456'),
    'канонічний ID приймається');
  Check(PackageIdValid('hello-world-1.0-beta-0123456'),
    'дефіси в імені й версії приймаються');
  Check(PackageIdValid('hello-1.A-0123456'),
    'великі літери у версії приймаються');
  { Мутанти: неправильний ID не проходить. }
  Check(not PackageIdValid('hello-1.0-123456'),
    'неповний хеш (6 hex) відхиляється');
  Check(not PackageIdValid('hello-1.0-ABCDEF0'),
    'великі hex у хеші відхиляються');
  Check(not PackageIdValid('hello-0123456'),
    'ID без версії відхиляється');
  Check(not PackageIdValid('hello-.1-0123456'),
    'версія з точки відхиляється');
  Check(not PackageIdValid('../hello-1.0-0123456'),
    'шлях замість ID відхиляється');
  Check(not PackageIdValid('Hello-1.0-0123456'),
    'великі літери в імені відхиляються');
  Check(not PackageIdValid(''),
    'порожній рядок відхиляється');
  Check(not PackageIdValid('notes'),
    'довільна назва теки відхиляється');
  Check(not PackageIdValid(StringOfChar('a', 64) + '-1-0123456'),
    'назва довша за 63 символи відхиляється');
  Check(not PackageIdValid('hello-' + StringOfChar('b', 32) + '-0123456'),
    'версія довша за 31 символ відхиляється');
  { Межа довжини: рівно PackageIdMax проходить, на один символ більше - ні. }
  Check(PackageIdValid(StringOfChar('a', 63) + '-1-0123456'),
    'ID рівно з 63-символьним іменем приймається');
  Check(not PackageIdValid(StringOfChar('a', 64) + '-1-0123456'),
    'ID з 64-символьним іменем виходить за межу');
  Check(PackageIdMax = 63 + 1 + 31 + 1 + 7,
    'межа довжини ID не змінилася');
  WriteLn('OK: ', Passed, ' перевірок граматики ID пакета');
end.
