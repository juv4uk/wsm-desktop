{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперев╕рка ЯДРОВО╥ реал╕зац╕╖ шару vy_os (K3, #1326).

  Нав╕що окремий тест. vy_os_selftest перев╕ря╓ vy_os ╕з хостовою
  реал╕зац╕╓ю. Але в ядр╕ (-dWSM_KERNEL) працю╓ vy_os_kernel - ╕нший
  код, ╕ дос╕ його не перев╕ряв н╕хто. Його рядков╕ й числов╕ функц╕╖
  не залежать в╕д платформи, тому ╖х можна прогнати ЗВИЧАЙНИМ FPC на
  хост╕, без QEMU.

  Що тут закр╕плено:

    - IntToStr на межах: 0, -1, High(LongInt);
    - IntToStr64 на Low(Int64) - там, де на╖вне заперечення лама╓ться;
    - Trim не ч╕па╓ середину;
    - рег╕стр зм╕ню╓ лише ASCII: кирилиця мусить лишитись як ╓;
    - Format: %d, %s, %%, ╕ нев╕домий специф╕катор не валить;
    - StrToIntDef розум╕╓ $ ╕ 0x, а см╕ття да╓ Def;
    - ClockNow без хука - False ╕ нул╕, з хуком - п╕дставлен╕ числа;
    - файлов╕ операц╕╖ в ядр╕ кажуть osNotSupported, а не "все гаразд";
    - GetEnv у ядр╕ - порожн╕й рядок, ╕ це не помилка.
}

program vy_os_kernel_selftest;

{$mode objfpc}{$H+}{$codepage UTF8}

uses
  { cwstring: без нього рядков╕ л╕терали стають UnicodeString, а шар
    поверта╓ AnsiString - ╕ пор╕вняння "Прив╕т" = "Прив╕т" хибне, хоч
    байти т╕ сам╕. Саме так падали три перев╕рки на кирилиц╕. }
  {$ifdef unix}cwstring,{$endif}
  vy_os_types, vy_os_kernel;

var
  Failures: LongInt;

procedure Check(Ok: Boolean; const What: string);
begin
  if not Ok then
  begin
    WriteLn('FAIL: ', What);
    Inc(Failures);
  end;
end;

function HookOk(out Y, Mo, D, H, Mi, S: LongInt): Boolean;
begin
  Y := 2026; Mo := 12; D := 16; H := 9; Mi := 41; S := 7;
  Result := True;
end;

function HookFail(out Y, Mo, D, H, Mi, S: LongInt): Boolean;
begin
  Y := 0; Mo := 0; D := 0; H := 0; Mi := 0; S := 0;
  Result := False;
end;

var
  Y, Mo, D, H, Mi, S: LongInt;
begin
  Failures := 0;

  { 1. Числа. }
  Check(ImplIntToStr(0) = '0', 'IntToStr(0)');
  Check(ImplIntToStr(-1) = '-1', 'IntToStr(-1)');
  Check(ImplIntToStr(12345) = '12345', 'IntToStr(12345)');
  { LongInt у FPC - 32-б╕тний нав╕ть на x86_64, тому межа саме така. }
  Check(ImplIntToStr(High(LongInt)) = '2147483647',
        'IntToStr(High(LongInt))');
  Check(ImplIntToStr(Low(LongInt)) = '-2147483648',
        'IntToStr(Low(LongInt))');

  Check(ImplIntToStr64(0) = '0', 'IntToStr64(0)');
  Check(ImplIntToStr64(Low(Int64)) = '-9223372036854775808',
        'IntToStr64(Low(Int64)) - '#$CE#$C1#$A7#$D7#$CE#$C5' -Value '#$D4#$D5#$D4' '#$D0#$C5#$D2#$C5#$D0#$CF#$D7#$CE#$C0#$A4#$D4#$D8#$D3#$D1'');
  Check(ImplIntToStr64(High(Int64)) = '9223372036854775807',
        'IntToStr64(High(Int64))');

  { 2. Trim. }
  Check(ImplTrim('  abc  ') = 'abc', 'Trim '#$DA#$CE#$A6#$CD#$C1#$A4' '#$DA' '#$CF#$C2#$CF#$C8' '#$C2#$CF#$CB#$A6#$D7'');
  Check(ImplTrim('a b') = 'a b', 'Trim '#$CE#$C5' '#$DE#$A6#$D0#$C1#$A4' '#$D3#$C5#$D2#$C5#$C4#$C9#$CE#$D5'');
  Check(ImplTrim('') = '', 'Trim '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$C7#$CF'');
  Check(ImplTrim('   ') = '', 'Trim '#$D3#$C1#$CD#$C9#$C8' '#$D0#$D2#$CF#$C2#$A6#$CC#$A6#$D7'');
  Check(ImplTrimLeft('  ab  ') = 'ab  ', 'TrimLeft');
  Check(ImplTrimRight('  ab  ') = '  ab', 'TrimRight');

  { 3. Рег╕стр: лише ASCII. }
  Check(ImplLowerCase('AbC') = 'abc', 'LowerCase ASCII');
  Check(ImplUpperCase('AbC') = 'ABC', 'UpperCase ASCII');
  Check(ImplLowerCase(#$F0#$D2#$C9#$D7#$A6#$D4'') = #$F0#$D2#$C9#$D7#$A6#$D4'', 'LowerCase '#$CE#$C5' '#$DE#$A6#$D0#$C1#$A4' '#$CB#$C9#$D2#$C9#$CC#$C9#$C3#$C0'');
  Check(ImplUpperCase(#$F0#$D2#$C9#$D7#$A6#$D4'') = #$F0#$D2#$C9#$D7#$A6#$D4'', 'UpperCase '#$CE#$C5' '#$DE#$A6#$D0#$C1#$A4' '#$CB#$C9#$D2#$C9#$CC#$C9#$C3#$C0'');

  { 4. Format. }
  Check(ImplFormat('%d', [42]) = '42', 'Format %d');
  Check(ImplFormat('%s', ['ok']) = 'ok', 'Format %s');
  Check(ImplFormat('%%', []) = '%', 'Format %%');
  Check(ImplFormat('a%db%sc', [1, 'x']) = 'a1bxc', 'Format '#$DA#$CD#$A6#$DB#$C1#$CE#$C9#$CA'');
  Check(ImplFormat(#$C2#$C5#$DA' '#$D3#$D0#$C5#$C3#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$A6#$D7'', []) = #$C2#$C5#$DA' '#$D3#$D0#$C5#$C3#$C9#$C6#$A6#$CB#$C1#$D4#$CF#$D2#$A6#$D7'',
        'Format '#$C2#$C5#$DA' '#$C1#$D2#$C7#$D5#$CD#$C5#$CE#$D4#$A6#$D7'');

  { 5. StrToIntDef. }
  Check(ImplStrToIntDef('42', -1) = 42, 'StrToIntDef '#$C4#$C5#$D3#$D1#$D4#$CB#$CF#$D7#$C5'');
  Check(ImplStrToIntDef('-7', 0) = -7, 'StrToIntDef '#$D7#$A6#$C4''''#$A4#$CD#$CE#$C5'');
  Check(ImplStrToIntDef('$FF', 0) = 255, 'StrToIntDef $FF');
  Check(ImplStrToIntDef('0x10', 0) = 16, 'StrToIntDef 0x10');
  Check(ImplStrToIntDef(#$D3#$CD#$A6#$D4#$D4#$D1'', 99) = 99, 'StrToIntDef '#$D3#$CD#$A6#$D4#$D4#$D1' '#$C4#$C1#$A4' Def');
  Check(ImplStrToIntDef('', 5) = 5, 'StrToIntDef '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$C7#$CF' '#$C4#$C1#$A4' Def');

  { 6. IntToHex. }
  Check(ImplIntToHex(255, 2) = 'FF', 'IntToHex(255,2)');
  Check(ImplIntToHex(255, 4) = '00FF', 'IntToHex '#$C4#$CF#$D0#$CF#$D7#$CE#$C0#$A4' '#$CE#$D5#$CC#$D1#$CD#$C9'');
  Check(ImplIntToHex(0, 1) = '0', 'IntToHex(0,1)');

  { 7. Годинник: без хука - False ╕ нул╕. }
  ImplSetClockHook(nil);
  Check(not ImplClockNow(Y, Mo, D, H, Mi, S), #$C2#$C5#$DA' '#$C8#$D5#$CB#$C1' ClockNow = False');
  Check((Y = 0) and (Mo = 0) and (D = 0) and (H = 0) and (Mi = 0) and (S = 0),
        #$C2#$C5#$DA' '#$C8#$D5#$CB#$C1' '#$D7#$D3#$A6' '#$D0#$CF#$CC#$D1' '#$CE#$D5#$CC#$A6'');

  { 8. Годинник: з хуком - п╕дставлен╕ числа. }
  ImplSetClockHook(@HookOk);
  Check(ImplClockNow(Y, Mo, D, H, Mi, S), #$DA' '#$C8#$D5#$CB#$CF#$CD' ClockNow = True');
  Check((Y = 2026) and (Mo = 12) and (D = 16) and (H = 9) and (Mi = 41) and (S = 7),
        #$DA' '#$C8#$D5#$CB#$CF#$CD' '#$D0#$CF#$CC#$D1' '#$D0#$A6#$C4#$D3#$D4#$C1#$D7#$CC#$C5#$CE#$A6'');

  { 9. Годинник: хук може в╕дмовити. }
  ImplSetClockHook(@HookFail);
  Check(not ImplClockNow(Y, Mo, D, H, Mi, S), #$C8#$D5#$CB' '#$D7#$A6#$C4#$CD#$CF#$D7#$C9#$D7' - False');

  { 10. Файли в ядр╕ - чесне "не п╕дтриму╓ться". }
  ImplSetClockHook(nil);
  Check(ImplFileExists('/etc/passwd') = osNotSupported,
        'FileExists '#$D5' '#$D1#$C4#$D2#$A6' = osNotSupported, '#$C1' '#$CE#$C5' osOk');
  Check(ImplDirExists('/') = osNotSupported, 'DirExists '#$D5' '#$D1#$C4#$D2#$A6' = osNotSupported');
  Check(ImplDeleteFile('/tmp/x') = osNotSupported, 'DeleteFile '#$D5' '#$D1#$C4#$D2#$A6' = osNotSupported');
  Check(ImplForceDirs('/tmp/x') = osNotSupported, 'ForceDirs '#$D5' '#$D1#$C4#$D2#$A6' = osNotSupported');

  { 11. Оточення в ядр╕ нема╓. }
  Check(ImplGetEnv('PATH') = '', 'GetEnv '#$D5' '#$D1#$C4#$D2#$A6' '#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA'');
  Check(ImplGetEnv('') = '', 'GetEnv '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$C7#$CF' '#$A6#$CD#$C5#$CE#$A6'');

  { 12. Шляхи - чист╕, без файлово╖ системи. }
  Check(ImplExtractFileName('/a/b/c.txt') = 'c.txt', 'ExtractFileName');
  Check(ImplExtractFileName('c.txt') = 'c.txt', 'ExtractFileName '#$C2#$C5#$DA' '#$D4#$C5#$CB#$C9'');
  Check(ImplExtractFileDir('/a/b/c.txt') = '/a/b', 'ExtractFileDir');
  Check(ImplIncludeTrailingPathDelimiter('/a/b') = '/a/b/', 'TrailingDelimiter '#$C4#$CF#$C4#$C1#$A4'');
  Check(ImplIncludeTrailingPathDelimiter('/a/b/') = '/a/b/', 'TrailingDelimiter '#$CE#$C5' '#$D0#$CF#$C4#$D7#$CF#$C0#$A4'');
  Check(ImplIncludeTrailingPathDelimiter('') = '', 'TrailingDelimiter '#$D0#$CF#$D2#$CF#$D6#$CE#$D8#$CF#$C7#$CF'');

  if Failures = 0 then
    WriteLn('PASS: '#$D1#$C4#$D2#$CF#$D7#$C1' '#$D2#$C5#$C1#$CC#$A6#$DA#$C1#$C3#$A6#$D1' '#$DB#$C1#$D2#$D5' vy_os - '#$CB#$CF#$CE#$D4#$D2#$C1#$CB#$D4' '#$D7#$C9#$CB#$CF#$CE#$C1#$CE#$CF'')
  else
  begin
    WriteLn('vy_os_kernel selftest: ', Failures, ' '#$DA#$C2#$CF#$A7#$D7'');
    Halt(1);
  end;
end.
