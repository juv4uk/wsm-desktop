{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_os_host: власна реал╕зац╕я Format.

  Це не обгортка над SysUtils - тут св╕й розб╕р '%s', '%d' ╕ '%%'.
  Помилка в ньому не пада╓, а тихо псу╓ текст, який бачить людина.

  Запуск: vy_os_host_selftest --selftest }

program vy_os_host_selftest;

{$mode objfpc}{$H+}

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
  Check(#$D4#$C5#$CB#$D3#$D4' '#$C2#$C5#$DA' '#$DA#$CE#$C1#$CB#$A6#$D7'', ImplFormat('abc', []) = 'abc', ImplFormat('abc', []));
  Check(#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$C6#$CF#$D2#$CD#$C1#$D4'', ImplFormat('', []) = '');
  Check(#$CB#$C9#$D2#$C9#$CC#$C9#$C3#$D1' '#$C2#$C5#$DA' '#$DA#$CD#$A6#$CE'', ImplFormat(#$F7#$A6#$CB#$CE#$CF'', []) = #$F7#$A6#$CB#$CE#$CF'',
    ImplFormat(#$F7#$A6#$CB#$CE#$CF'', []));
end;

procedure TestPercent;
begin
  { '%%' це один знак в╕дсотка, а не два. }
  Check(#$D0#$CF#$C4#$D7#$A6#$CA#$CE#$C9#$CA' '#$D7#$A6#$C4#$D3#$CF#$D4#$CF#$CB'', ImplFormat('%%', []) = '%', ImplFormat('%%', []));
  Check(#$D7#$A6#$C4#$D3#$CF#$D4#$CF#$CB' '#$D5' '#$D4#$C5#$CB#$D3#$D4#$A6'', ImplFormat('100%% '#$C7#$CF#$D4#$CF#$D7#$CF'', []) = '100% '#$C7#$CF#$D4#$CF#$D7#$CF'',
    ImplFormat('100%% '#$C7#$CF#$D4#$CF#$D7#$CF'', []));
  { Одинокий '%' у к╕нц╕ не ма╓ з'╖датися. }
  Check(#$D7#$A6#$C4#$D3#$CF#$D4#$CF#$CB' '#$D5' '#$CB#$A6#$CE#$C3#$A6'', ImplFormat('abc%', []) = 'abc%', ImplFormat('abc%', []));
end;

procedure TestStrings;
begin
  Check(#$CF#$C4#$C9#$CE' '#$D2#$D1#$C4#$CF#$CB'', ImplFormat('%s', ['x']) = 'x', ImplFormat('%s', ['x']));
  Check(#$C4#$D7#$C1' '#$D2#$D1#$C4#$CB#$C9'', ImplFormat('%s-%s', ['a', 'b']) = 'a-b',
    ImplFormat('%s-%s', ['a', 'b']));
  Check(#$D2#$D1#$C4#$CF#$CB' '#$D5' '#$D2#$C5#$DE#$C5#$CE#$CE#$A6'', ImplFormat(#$F7#$A6#$CB#$CE#$CF': %s.', [#$F3#$D4#$A6#$CC'']) = #$F7#$A6#$CB#$CE#$CF': '#$F3#$D4#$A6#$CC'.',
    ImplFormat(#$F7#$A6#$CB#$CE#$CF': %s.', [#$F3#$D4#$A6#$CC'']));
  { Символ теж прийма╓ться. }
  Check(#$D3#$C9#$CD#$D7#$CF#$CC'', ImplFormat('%s', ['Z']) = 'Z', ImplFormat('%s', ['Z']));
end;

procedure TestInts;
begin
  Check(#$C4#$CF#$C4#$C1#$D4#$CE#$C5' '#$DE#$C9#$D3#$CC#$CF'', ImplFormat('%d', [42]) = '42', ImplFormat('%d', [42]));
  Check(#$CE#$D5#$CC#$D8'', ImplFormat('%d', [0]) = '0', ImplFormat('%d', [0]));
  { М╕нус мусить бути, а не загубитись. }
  Check(#$D7#$A6#$C4''''#$A4#$CD#$CE#$C5' '#$DE#$C9#$D3#$CC#$CF'', ImplFormat('%d', [-7]) = '-7', ImplFormat('%d', [-7]));
  Check(#$DE#$C9#$D3#$CC#$CF' '#$CA' '#$D2#$D1#$C4#$CF#$CB' '#$D2#$C1#$DA#$CF#$CD'', ImplFormat('%d %s', [1, 'x']) = '1 x',
    ImplFormat('%d %s', [1, 'x']));
end;

procedure TestMissingArgs;
begin
  { Без аргументу специф╕катор лиша╓ться як ╓, а не зника╓: краще
    показати '%s', н╕ж порожнечу й думати, що так ╕ задумано. }
  Check(#$C2#$D2#$C1#$CB#$D5#$A4' '#$D2#$D1#$C4#$CB#$C1'', ImplFormat('%s', []) = '%s', ImplFormat('%s', []));
  Check(#$C2#$D2#$C1#$CB#$D5#$A4' '#$DE#$C9#$D3#$CC#$C1'', ImplFormat('%d', []) = '%d', ImplFormat('%d', []));
  Check(#$C2#$D2#$C1#$CB#$D5#$A4' '#$C4#$D2#$D5#$C7#$CF#$C7#$CF'', ImplFormat('%s-%s', ['a']) = 'a-%s',
    ImplFormat('%s-%s', ['a']));
end;

procedure TestUnknownSpecifier;
begin
  { Нев╕домий специф╕катор збер╕га╓ться разом ╕з в╕дсотком. }
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$D3#$D0#$C5#$C3#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2'', ImplFormat('%q', []) = '%q',
    ImplFormat('%q', []));
  Check(#$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$A6#$DA' '#$D4#$C5#$CB#$D3#$D4#$CF#$CD'', ImplFormat('a%qb', []) = 'a%qb',
    ImplFormat('a%qb', []));
end;

procedure TestIntHelpers;
begin
  Check('IntToStr '#$C4#$CF#$C4#$C1#$D4#$CE#$C5'', ImplIntToStr(5) = '5', ImplIntToStr(5));
  Check('IntToStr '#$D7#$A6#$C4''''#$A4#$CD#$CE#$C5'', ImplIntToStr(-5) = '-5', ImplIntToStr(-5));
  Check('IntToStr64 '#$D7#$C5#$CC#$C9#$CB#$C5'', ImplIntToStr64(Int64(1) shl 40) = '1099511627776',
    ImplIntToStr64(Int64(1) shl 40));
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
    WriteLn('usage: vy_os_host_selftest --selftest');
    Halt(2);
  end;

  WriteLn('vy_os_host: '#$D3#$C1#$CD#$CF#$D4#$C5#$D3#$D4'');
  TestPlain;
  TestPercent;
  TestStrings;
  TestInts;
  TestMissingArgs;
  TestUnknownSpecifier;
  TestIntHelpers;
  WriteLn;
  WriteLn(Format(#$F0#$C5#$D2#$C5#$D7#$A6#$D2#$CF#$CB': %d, '#$CE#$C5#$D7#$C4#$C1#$DE': %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn(#$B4' '#$CE#$C5#$D7#$C4#$C1#$DE#$A6'');
    Halt(1);
  end;
  WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
  Halt(0);
end.
