{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперевірка ЯДРОВОЇ реалізації шару vy_os (K3, #1326).

  Навіщо окремий тест. vy_os_selftest перевіряє vy_os із хостовою
  реалізацією. Але в ядрі (-dWSM_KERNEL) працює vy_os_kernel - інший
  код, і досі його не перевіряв ніхто. Його рядкові й числові функції
  не залежать від платформи, тому їх можна прогнати ЗВИЧАЙНИМ FPC на
  хості, без QEMU.

  Що тут закріплено:

    - IntToStr на межах: 0, -1, High(LongInt);
    - IntToStr64 на Low(Int64) - там, де наївне заперечення ламається;
    - Trim не чіпає середину;
    - регістр змінює лише ASCII: кирилиця мусить лишитись як є;
    - Format: %d, %s, %%, і невідомий специфікатор не валить;
    - StrToIntDef розуміє $ і 0x, а сміття дає Def;
    - ClockNow без хука - False і нулі, з хуком - підставлені числа;
    - файлові операції в ядрі кажуть osNotSupported, а не "все гаразд";
    - GetEnv у ядрі - порожній рядок, і це не помилка.
}

program vy_os_kernel_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  { cwstring: без нього рядкові літерали стають UnicodeString, а шар
    повертає AnsiString - і порівняння "Привіт" = "Привіт" хибне, хоч
    байти ті самі. Саме так падали три перевірки на кирилиці. }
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

function HookOk(var Y, Mo, D, H, Mi, S: LongInt): Boolean;
begin
  Y := 2026; Mo := 12; D := 16; H := 9; Mi := 41; S := 7;
  HookOk := True;
end;

function HookFail(var Y, Mo, D, H, Mi, S: LongInt): Boolean;
begin
  Y := 0; Mo := 0; D := 0; H := 0; Mi := 0; S := 0;
  HookFail := False;
end;

var
  Y, Mo, D, H, Mi, S: LongInt;
  WideArg: UnicodeString;
begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Failures := 0;

  { 1. Числа. }
  Check(ImplIntToStr(0) = '0', 'IntToStr(0)');
  Check(ImplIntToStr(-1) = '-1', 'IntToStr(-1)');
  Check(ImplIntToStr(12345) = '12345', 'IntToStr(12345)');
  { LongInt у FPC - 32-бітний навіть на x86_64, тому межа саме така. }
  Check(ImplIntToStr(High(LongInt)) = '2147483647',
        'IntToStr(High(LongInt))');
  Check(ImplIntToStr(Low(LongInt)) = '-2147483648',
        'IntToStr(Low(LongInt))');

  Check(ImplIntToStr64(0) = '0', 'IntToStr64(0)');
  Check(ImplIntToStr64(Low(Int64)) = '-9223372036854775808',
        'IntToStr64(Low(Int64)) - наївне -Value тут переповнюється');
  Check(ImplIntToStr64(High(Int64)) = '9223372036854775807',
        'IntToStr64(High(Int64))');

  { 2. Trim. }
  Check(ImplTrim('  abc  ') = 'abc', 'Trim знімає з обох боків');
  Check(ImplTrim('a b') = 'a b', 'Trim не чіпає середину');
  Check(ImplTrim('') = '', 'Trim порожнього');
  Check(ImplTrim('   ') = '', 'Trim самих пробілів');
  Check(ImplTrimLeft('  ab  ') = 'ab  ', 'TrimLeft');
  Check(ImplTrimRight('  ab  ') = '  ab', 'TrimRight');

  { 3. Регістр: лише ASCII. }
  Check(ImplLowerCase('AbC') = 'abc', 'LowerCase ASCII');
  Check(ImplUpperCase('AbC') = 'ABC', 'UpperCase ASCII');
  Check(ImplLowerCase('Привіт') = 'Привіт', 'LowerCase не чіпає кирилицю');
  Check(ImplUpperCase('Привіт') = 'Привіт', 'UpperCase не чіпає кирилицю');

  { 4. Format. }
  Check(ImplFormat('%d', [ImplIntToStr(42)]) = '42', 'Format %d');
  Check(ImplFormat('%s', ['ok']) = 'ok', 'Format %s');
  Check(ImplFormat('%%', []) = '%', 'Format %%');
  Check(ImplFormat('a%db%sc', [ImplIntToStr(1), 'x']) = 'a1bxc', 'Format змішаний');
  Check(ImplFormat('без специфікаторів', []) = 'без специфікаторів',
        'Format без аргументів');

  { 5. StrToIntDef. }
  Check(ImplStrToIntDef('42', -1) = 42, 'StrToIntDef десяткове');
  Check(ImplStrToIntDef('-7', 0) = -7, 'StrToIntDef від''ємне');
  Check(ImplStrToIntDef('$FF', 0) = 255, 'StrToIntDef $FF');
  Check(ImplStrToIntDef('0x10', 0) = 16, 'StrToIntDef 0x10');
  Check(ImplStrToIntDef('сміття', 99) = 99, 'StrToIntDef сміття дає Def');
  Check(ImplStrToIntDef('', 5) = 5, 'StrToIntDef порожнього дає Def');

  { 6. IntToHex. }
  Check(ImplIntToHex(255, 2) = 'FF', 'IntToHex(255,2)');
  Check(ImplIntToHex(255, 4) = '00FF', 'IntToHex доповнює нулями');
  Check(ImplIntToHex(0, 1) = '0', 'IntToHex(0,1)');
  Check(ImplIntToHex(255, 16) = '00000000000000FF',
    'IntToHex обмежує результат 16 байтами');
  Check(ImplIntToHex(0, 0) = '0', 'IntToHex з нульовою шириною дає один знак');

  { 7. Годинник: без хука - False і нулі. }
  ImplSetClockHook(nil);
  Check(not ImplClockNow(Y, Mo, D, H, Mi, S), 'без хука ClockNow = False');
  Check((Y = 0) and (Mo = 0) and (D = 0) and (H = 0) and (Mi = 0) and (S = 0),
        'без хука всі поля нулі');

  { 8. Годинник: з хуком - підставлені числа. }
  ImplSetClockHook(@HookOk);
  Check(ImplClockNow(Y, Mo, D, H, Mi, S), 'з хуком ClockNow = True');
  Check((Y = 2026) and (Mo = 12) and (D = 16) and (H = 9) and (Mi = 41) and (S = 7),
        'з хуком поля підставлені');

  { 9. Годинник: хук може відмовити. }
  ImplSetClockHook(@HookFail);
  Check(not ImplClockNow(Y, Mo, D, H, Mi, S), 'хук відмовив - False');

  { 10. Файли в ядрі - чесне "не підтримується". }
  ImplSetClockHook(nil);
  Check(ImplFileExists('/etc/passwd') = osNotSupported,
        'FileExists у ядрі = osNotSupported, а не osOk');
  Check(ImplDirExists('/') = osNotSupported, 'DirExists у ядрі = osNotSupported');
  Check(ImplDeleteFile('/tmp/x') = osNotSupported, 'DeleteFile у ядрі = osNotSupported');
  Check(ImplForceDirs('/tmp/x') = osNotSupported, 'ForceDirs у ядрі = osNotSupported');

  { 11. Оточення в ядрі немає. }
  Check(ImplGetEnv('PATH') = '', 'GetEnv у ядрі порожній');
  Check(ImplGetEnv('') = '', 'GetEnv порожнього імені');

  { 12. Шляхи - чисті, без файлової системи. }
  Check(ImplExtractFileName('/a/b/c.txt') = 'c.txt', 'ExtractFileName');
  Check(ImplExtractFileName('c.txt') = 'c.txt', 'ExtractFileName без теки');
  Check(ImplExtractFileDir('/a/b/c.txt') = '/a/b', 'ExtractFileDir');
  Check(ImplIncludeTrailingPathDelimiter('/a/b') = '/a/b/', 'TrailingDelimiter додає');
  Check(ImplIncludeTrailingPathDelimiter('/a/b/') = '/a/b/', 'TrailingDelimiter не подвоює');
  Check(ImplIncludeTrailingPathDelimiter('') = '', 'TrailingDelimiter порожнього');

  if Failures = 0 then
    WriteLn('PASS: ядрова реалізація шару vy_os - контракт виконано')
  else
  begin
    WriteLn('vy_os_kernel selftest: ', Failures, ' збоїв');
    Halt(1);
  end;
end.
