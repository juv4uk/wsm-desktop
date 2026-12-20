{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_os_host: власна реал╕зац╕я Format.

  Це не обгортка над SysUtils - тут св╕й розб╕р '%s', '%d' ╕ '%%'.
  Помилка в ньому не пада╓, а тихо псу╓ текст, який бачить людина.

  Запуск: vy_os_host_selftest --selftest }

program vy_os_host_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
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
  Check('текст без знак╕в', ImplFormat('abc', []) = 'abc', ImplFormat('abc', []));
  Check('порожн╕й формат', ImplFormat('', []) = '');
  Check('кирилиця без зм╕н', ImplFormat('В╕кно', []) = 'В╕кно',
    ImplFormat('В╕кно', []));
end;

procedure TestPercent;
begin
  { '%%' це один знак в╕дсотка, а не два. }
  Check('подв╕йний в╕дсоток', ImplFormat('%%', []) = '%', ImplFormat('%%', []));
  Check('в╕дсоток у текст╕', ImplFormat('100%% готово', []) = '100% готово',
    ImplFormat('100%% готово', []));
  { Одинокий '%' у к╕нц╕ не ма╓ з'╖датися. }
  Check('в╕дсоток у к╕нц╕', ImplFormat('abc%', []) = 'abc%', ImplFormat('abc%', []));
end;

procedure TestStrings;
begin
  Check('один рядок', ImplFormat('%s', ['x']) = 'x', ImplFormat('%s', ['x']));
  Check('два рядки', ImplFormat('%s-%s', ['a', 'b']) = 'a-b',
    ImplFormat('%s-%s', ['a', 'b']));
  Check('рядок у реченн╕', ImplFormat('В╕кно: %s.', ['Ст╕л']) = 'В╕кно: Ст╕л.',
    ImplFormat('В╕кно: %s.', ['Ст╕л']));
  { Символ теж прийма╓ться. }
  Check('символ', ImplFormat('%s', ['Z']) = 'Z', ImplFormat('%s', ['Z']));
end;

procedure TestInts;
begin
  Check('додатне число', ImplFormat('%d', [42]) = '42', ImplFormat('%d', [42]));
  Check('нуль', ImplFormat('%d', [0]) = '0', ImplFormat('%d', [0]));
  { М╕нус мусить бути, а не загубитись. }
  Check('в╕д''╓мне число', ImplFormat('%d', [-7]) = '-7', ImplFormat('%d', [-7]));
  Check('число й рядок разом', ImplFormat('%d %s', [1, 'x']) = '1 x',
    ImplFormat('%d %s', [1, 'x']));
end;

procedure TestMissingArgs;
begin
  { Без аргументу специф╕катор лиша╓ться як ╓, а не зника╓: краще
    показати '%s', н╕ж порожнечу й думати, що так ╕ задумано. }
  Check('браку╓ рядка', ImplFormat('%s', []) = '%s', ImplFormat('%s', []));
  Check('браку╓ числа', ImplFormat('%d', []) = '%d', ImplFormat('%d', []));
  Check('браку╓ другого', ImplFormat('%s-%s', ['a']) = 'a-%s',
    ImplFormat('%s-%s', ['a']));
end;

procedure TestUnknownSpecifier;
begin
  { Нев╕домий специф╕катор збер╕га╓ться разом ╕з в╕дсотком. }
  Check('нев╕домий специф╕катор', ImplFormat('%q', []) = '%q',
    ImplFormat('%q', []));
  Check('нев╕домий ╕з текстом', ImplFormat('a%qb', []) = 'a%qb',
    ImplFormat('a%qb', []));
end;

procedure TestIntHelpers;
begin
  Check('IntToStr додатне', ImplIntToStr(5) = '5', ImplIntToStr(5));
  Check('IntToStr в╕д''╓мне', ImplIntToStr(-5) = '-5', ImplIntToStr(-5));
  Check('IntToStr64 велике', ImplIntToStr64(Int64(1) shl 40) = '1099511627776',
    ImplIntToStr64(Int64(1) shl 40));
end;

var
  WantSelftest: Boolean;
  I: Integer;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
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
  WriteLn(Format('Перев╕рок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('╢ невдач╕');
    Halt(1);
  end;
  WriteLn('ус╕ перев╕рки пройдено');
  Halt(0);
end.
