{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_os_host: власна реалізація Format.

  Це не обгортка над SysUtils - тут свій розбір '%s', '%d' і '%%'.
  Помилка в ньому не падає, а тихо псує текст, який бачить людина.

  Запуск: vy_os_host_selftest --selftest }

program vy_os_host_selftest;

{$mode objfpc}{$H+}{$CODEPAGE UTF8}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, vy_os_host;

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

procedure TestPlain;
begin
  Check('текст без знаків', ImplFormat('abc', []) = 'abc', ImplFormat('abc', []));
  Check('порожній формат', ImplFormat('', []) = '');
  Check('кирилиця без змін', ImplFormat('Вікно', []) = 'Вікно',
    ImplFormat('Вікно', []));
end;

procedure TestPercent;
begin
  { '%%' це один знак відсотка, а не два. }
  Check('подвійний відсоток', ImplFormat('%%', []) = '%', ImplFormat('%%', []));
  Check('відсоток у тексті', ImplFormat('100%% готово', []) = '100% готово',
    ImplFormat('100%% готово', []));
  { Одинокий '%' у кінці не має з'їдатися. }
  Check('відсоток у кінці', ImplFormat('abc%', []) = 'abc%', ImplFormat('abc%', []));
end;

procedure TestStrings;
var
  Utf8Arg: UTF8String;
  WideArg: UnicodeString;
begin
  Check('один рядок', ImplFormat('%s', ['x']) = 'x', ImplFormat('%s', ['x']));
  Check('два рядки', ImplFormat('%s-%s', ['a', 'b']) = 'a-b',
    ImplFormat('%s-%s', ['a', 'b']));
  Check('рядок у реченні', ImplFormat('Вікно: %s.', ['Стіл']) = 'Вікно: Стіл.',
    ImplFormat('Вікно: %s.', ['Стіл']));
  Utf8Arg := 'Стіл';
  Check('UTF8String лишається UTF-8', ImplFormat('%s', [Utf8Arg]) = 'Стіл',
    ImplFormat('%s', [Utf8Arg]));
  WideArg := '🌱';
  Check('UnicodeString surrogate pair стає UTF-8',
    ImplFormat('%s', [WideArg]) = '🌱', ImplFormat('%s', [WideArg]));
  { Символ теж приймається. }
  Check('символ', ImplFormat('%s', ['Z']) = 'Z', ImplFormat('%s', ['Z']));
end;

procedure TestInts;
begin
  Check('додатне число', ImplFormat('%d', [42]) = '42', ImplFormat('%d', [42]));
  Check('нуль', ImplFormat('%d', [0]) = '0', ImplFormat('%d', [0]));
  { Мінус мусить бути, а не загубитись. }
  Check('від''ємне число', ImplFormat('%d', [-7]) = '-7', ImplFormat('%d', [-7]));
  Check('число й рядок разом', ImplFormat('%d %s', [1, 'x']) = '1 x',
    ImplFormat('%d %s', [1, 'x']));
end;

procedure TestMissingArgs;
begin
  { Без аргументу специфікатор лишається як є, а не зникає: краще
    показати '%s', ніж порожнечу й думати, що так і задумано. }
  Check('бракує рядка', ImplFormat('%s', []) = '%s', ImplFormat('%s', []));
  Check('бракує числа', ImplFormat('%d', []) = '%d', ImplFormat('%d', []));
  Check('бракує другого', ImplFormat('%s-%s', ['a']) = 'a-%s',
    ImplFormat('%s-%s', ['a']));
end;

procedure TestUnknownSpecifier;
begin
  { Невідомий специфікатор зберігається разом із відсотком. }
  Check('невідомий специфікатор', ImplFormat('%q', []) = '%q',
    ImplFormat('%q', []));
  Check('невідомий із текстом', ImplFormat('a%qb', []) = 'a%qb',
    ImplFormat('a%qb', []));
end;

procedure TestIntHelpers;
begin
  Check('IntToStr додатне', ImplIntToStr(5) = '5', ImplIntToStr(5));
  Check('IntToStr від''ємне', ImplIntToStr(-5) = '-5', ImplIntToStr(-5));
  Check('IntToStr64 велике', ImplIntToStr64(Int64(1) shl 40) = '1099511627776',
    ImplIntToStr64(Int64(1) shl 40));
end;

var
  WantSelftest: Boolean;
  I: Integer;

begin
  DefaultSystemCodePage := 65001;
  SetMultiByteConversionCodePage(65001);
  WantSelftest := False;
  for I := 1 to ParamCount do
    if ParamStr(I) = '--selftest' then
      WantSelftest := True;
  if not WantSelftest then
  begin
    WriteLn('usage: vy_os_host_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_os_host: самотест');
  TestPlain;
  TestPercent;
  TestStrings;
  TestInts;
  TestMissingArgs;
  TestUnknownSpecifier;
  TestIntHelpers;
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
