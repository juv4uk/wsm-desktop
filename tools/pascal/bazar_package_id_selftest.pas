{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{
  Самотест граматики ID пакета (ui/src/vy_package_id.pas), pure FPC без LCL.

  Закон: канон╕чний ID "╕м'я-верс╕я-7hex" прийма╓ться.
  Мутанти: кожен в╕дступ в╕д граматики в╕дхиля╓ться - неповний або великий хеш,
  в╕дсутня верс╕я, шлях, велик╕ л╕тери в ╕мен╕, задовге ╕м'я чи верс╕я.
  Тест не залежить в╕д картки пакета: юн╕т без uses, тому й перев╕ря╓мо лише його.
}
program bazar_package_id_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}

uses
  SysUtils, vy_package_id;

var
  Passed: LongInt;

procedure Check(Condition: Boolean; const Name: string);
begin
  if not Condition then
    raise Exception.Create('FAIL: ' + Name);
  Inc(Passed);
  WriteLn('PASS: ', Name);
end;

begin
  Passed := 0;
  { Закон: правильний ID проходить. }
  Check(PackageIdValid('hello-1.0-0123456'),
    'канон╕чний ID прийма╓ться');
  Check(PackageIdValid('hello-world-1.0-beta-0123456'),
    'деф╕си в ╕мен╕ й верс╕╖ приймаються');
  Check(PackageIdValid('hello-1.A-0123456'),
    'велик╕ л╕тери у верс╕╖ приймаються');
  { Мутанти: неправильний ID не проходить. }
  Check(not PackageIdValid('hello-1.0-123456'),
    'неповний хеш (6 hex) в╕дхиля╓ться');
  Check(not PackageIdValid('hello-1.0-ABCDEF0'),
    'велик╕ hex у хеш╕ в╕дхиляються');
  Check(not PackageIdValid('hello-0123456'),
    'ID без верс╕╖ в╕дхиля╓ться');
  Check(not PackageIdValid('hello-.1-0123456'),
    'верс╕я з точки в╕дхиля╓ться');
  Check(not PackageIdValid('../hello-1.0-0123456'),
    'шлях зам╕сть ID в╕дхиля╓ться');
  Check(not PackageIdValid('Hello-1.0-0123456'),
    'велик╕ л╕тери в ╕мен╕ в╕дхиляються');
  Check(not PackageIdValid(''),
    'порожн╕й рядок в╕дхиля╓ться');
  Check(not PackageIdValid('notes'),
    'дов╕льна назва теки в╕дхиля╓ться');
  Check(not PackageIdValid(StringOfChar('a', 64) + '-1-0123456'),
    'назва довша за 63 символи в╕дхиля╓ться');
  Check(not PackageIdValid('hello-' + StringOfChar('b', 32) + '-0123456'),
    'верс╕я довша за 31 символ в╕дхиля╓ться');
  { Межа довжини: р╕вно PackageIdMax проходить, на один символ б╕льше - н╕. }
  Check(PackageIdValid(StringOfChar('a', 63) + '-1-0123456'),
    'ID р╕вно з 63-символьним ╕менем прийма╓ться');
  Check(not PackageIdValid(StringOfChar('a', 64) + '-1-0123456'),
    'ID з 64-символьним ╕менем виходить за межу');
  Check(PackageIdMax = 63 + 1 + 31 + 1 + 7,
    'межа довжини ID не зм╕нилася');
  WriteLn('OK: ', Passed, ' перев╕рок граматики ID пакета');
end.
