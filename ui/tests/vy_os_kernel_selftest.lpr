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

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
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
        'IntToStr64(Low(Int64)) - на╖вне -Value тут переповню╓ться');
  Check(ImplIntToStr64(High(Int64)) = '9223372036854775807',
        'IntToStr64(High(Int64))');

  { 2. Trim. }
  Check(ImplTrim('  abc  ') = 'abc', 'Trim зн╕ма╓ з обох бок╕в');
  Check(ImplTrim('a b') = 'a b', 'Trim не ч╕па╓ середину');
  Check(ImplTrim('') = '', 'Trim порожнього');
  Check(ImplTrim('   ') = '', 'Trim самих проб╕л╕в');
  Check(ImplTrimLeft('  ab  ') = 'ab  ', 'TrimLeft');
  Check(ImplTrimRight('  ab  ') = '  ab', 'TrimRight');

  { 3. Рег╕стр: лише ASCII. }
  Check(ImplLowerCase('AbC') = 'abc', 'LowerCase ASCII');
  Check(ImplUpperCase('AbC') = 'ABC', 'UpperCase ASCII');
  Check(ImplLowerCase('Прив╕т') = 'Прив╕т', 'LowerCase не ч╕па╓ кирилицю');
  Check(ImplUpperCase('Прив╕т') = 'Прив╕т', 'UpperCase не ч╕па╓ кирилицю');

  { 4. Format. }
  Check(ImplFormat('%d', [42]) = '42', 'Format %d');
  Check(ImplFormat('%s', ['ok']) = 'ok', 'Format %s');
  Check(ImplFormat('%%', []) = '%', 'Format %%');
  Check(ImplFormat('a%db%sc', [1, 'x']) = 'a1bxc', 'Format зм╕шаний');
  Check(ImplFormat('без специф╕катор╕в', []) = 'без специф╕катор╕в',
        'Format без аргумент╕в');

  { 5. StrToIntDef. }
  Check(ImplStrToIntDef('42', -1) = 42, 'StrToIntDef десяткове');
  Check(ImplStrToIntDef('-7', 0) = -7, 'StrToIntDef в╕д''╓мне');
  Check(ImplStrToIntDef('$FF', 0) = 255, 'StrToIntDef $FF');
  Check(ImplStrToIntDef('0x10', 0) = 16, 'StrToIntDef 0x10');
  Check(ImplStrToIntDef('см╕ття', 99) = 99, 'StrToIntDef см╕ття да╓ Def');
  Check(ImplStrToIntDef('', 5) = 5, 'StrToIntDef порожнього да╓ Def');

  { 6. IntToHex. }
  Check(ImplIntToHex(255, 2) = 'FF', 'IntToHex(255,2)');
  Check(ImplIntToHex(255, 4) = '00FF', 'IntToHex доповню╓ нулями');
  Check(ImplIntToHex(0, 1) = '0', 'IntToHex(0,1)');

  { 7. Годинник: без хука - False ╕ нул╕. }
  ImplSetClockHook(nil);
  Check(not ImplClockNow(Y, Mo, D, H, Mi, S), 'без хука ClockNow = False');
  Check((Y = 0) and (Mo = 0) and (D = 0) and (H = 0) and (Mi = 0) and (S = 0),
        'без хука вс╕ поля нул╕');

  { 8. Годинник: з хуком - п╕дставлен╕ числа. }
  ImplSetClockHook(@HookOk);
  Check(ImplClockNow(Y, Mo, D, H, Mi, S), 'з хуком ClockNow = True');
  Check((Y = 2026) and (Mo = 12) and (D = 16) and (H = 9) and (Mi = 41) and (S = 7),
        'з хуком поля п╕дставлен╕');

  { 9. Годинник: хук може в╕дмовити. }
  ImplSetClockHook(@HookFail);
  Check(not ImplClockNow(Y, Mo, D, H, Mi, S), 'хук в╕дмовив - False');

  { 10. Файли в ядр╕ - чесне "не п╕дтриму╓ться". }
  ImplSetClockHook(nil);
  Check(ImplFileExists('/etc/passwd') = osNotSupported,
        'FileExists у ядр╕ = osNotSupported, а не osOk');
  Check(ImplDirExists('/') = osNotSupported, 'DirExists у ядр╕ = osNotSupported');
  Check(ImplDeleteFile('/tmp/x') = osNotSupported, 'DeleteFile у ядр╕ = osNotSupported');
  Check(ImplForceDirs('/tmp/x') = osNotSupported, 'ForceDirs у ядр╕ = osNotSupported');

  { 11. Оточення в ядр╕ нема╓. }
  Check(ImplGetEnv('PATH') = '', 'GetEnv у ядр╕ порожн╕й');
  Check(ImplGetEnv('') = '', 'GetEnv порожнього ╕мен╕');

  { 12. Шляхи - чист╕, без файлово╖ системи. }
  Check(ImplExtractFileName('/a/b/c.txt') = 'c.txt', 'ExtractFileName');
  Check(ImplExtractFileName('c.txt') = 'c.txt', 'ExtractFileName без теки');
  Check(ImplExtractFileDir('/a/b/c.txt') = '/a/b', 'ExtractFileDir');
  Check(ImplIncludeTrailingPathDelimiter('/a/b') = '/a/b/', 'TrailingDelimiter дода╓');
  Check(ImplIncludeTrailingPathDelimiter('/a/b/') = '/a/b/', 'TrailingDelimiter не подвою╓');
  Check(ImplIncludeTrailingPathDelimiter('') = '', 'TrailingDelimiter порожнього');

  if Failures = 0 then
    WriteLn('PASS: ядрова реал╕зац╕я шару vy_os - контракт виконано')
  else
  begin
    WriteLn('vy_os_kernel selftest: ', Failures, ' збо╖в');
    Halt(1);
  end;
end.
