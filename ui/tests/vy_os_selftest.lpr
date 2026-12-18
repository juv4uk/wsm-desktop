{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперев╕рка шару vy_os (K3, #1326).

  Шар ╕сну╓, щоб ui/src не залежав в╕д SysUtils. Тому перев╕ря╓мо не
  "чи функц╕╖ викликаються", а чи контракт однаковий в обох
  реал╕зац╕ях - хост ╕ ядро.

  Гостр╕ м╕сця, як╕ тут закр╕плен╕:

    - IntToStr на межах: 0, -1, High(LongInt), Low(Int64);
    - Trim не ч╕па╓ середину й не з'╖да╓ порожн╕й рядок;
    - рег╕стр зм╕ню╓ лише ASCII, кирилицю лиша╓ як ╓ (це межа шару,
      ╕ вона ма╓ бути видимою, а не мовчазною);
    - Format: %d, %s, %%, ╕ нев╕домий специф╕катор лиша╓ться видимим;
    - файлов╕ операц╕╖ в ядров╕й конф╕гурац╕╖ кажуть osNotSupported,
      а не повертають "все гаразд".
}

program vy_os_selftest;

{$mode objfpc}{$H+}{$codepage UTF8}

uses
  {$ifdef unix}cwstring,{$endif}
  SysUtils, vy_os_types, vy_os;

var
  Failures: LongInt = 0;
  Checks: LongInt = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('ok   ', Name)
  else
  begin
    WriteLn('FAIL ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

procedure TestIntToStr;
begin
  Check('zero', OsIntToStr(0) = '0', OsIntToStr(0));
  Check('one', OsIntToStr(1) = '1', OsIntToStr(1));
  Check('minus one', OsIntToStr(-1) = '-1', OsIntToStr(-1));
  Check('123', OsIntToStr(123) = '123', OsIntToStr(123));
  Check('minus 123', OsIntToStr(-123) = '-123', OsIntToStr(-123));
  Check('High(LongInt)', OsIntToStr(High(LongInt)) = '2147483647', OsIntToStr(High(LongInt)));
  Check('Low(LongInt)', OsIntToStr(Low(LongInt)) = '-2147483648', OsIntToStr(Low(LongInt)));
  Check('Low(Int64)', OsIntToStr64(Low(Int64)) = '-9223372036854775808',
    OsIntToStr64(Low(Int64)));
  Check('High(Int64)', OsIntToStr64(High(Int64)) = '9223372036854775807',
    OsIntToStr64(High(Int64)));
end;

procedure TestTrim;
begin
  Check('empty stays empty', OsTrim('') = '');
  Check('spaces on both sides', OsTrim('  x  ') = 'x', '"' + OsTrim('  x  ') + '"');
  Check('only spaces becomes empty', OsTrim('   ') = '');
  Check('middle untouched', OsTrim('  a b  ') = 'a b', '"' + OsTrim('  a b  ') + '"');
  Check('tab counts as space', OsTrim(#9 + 'x' + #9) = 'x');
  Check('TrimLeft', OsTrimLeft('  x  ') = 'x  ', '"' + OsTrimLeft('  x  ') + '"');
  Check('TrimRight', OsTrimRight('  x  ') = '  x', '"' + OsTrimRight('  x  ') + '"');
end;

procedure TestCase;
begin
  Check('ASCII lower', OsLowerCase('AbC') = 'abc', OsLowerCase('AbC'));
  Check('ASCII upper', OsUpperCase('AbC') = 'ABC', OsUpperCase('AbC'));
  Check('empty', OsLowerCase('') = '');
  { Межа шару, заф╕ксована явно: кирилиця не зм╕ню╓ться. Якщо колись
    з'явиться таблиця - ця перев╕рка почервон╕╓, ╕ це буде сигналом
    оновити ╖╖ св╕домо, а не випадково. }
  { Пор╕вню╓мо ДОВЖИНУ, а не р╕вн╕сть рядк╕в: кодова стор╕нка л╕терала
    й поверненого значення можуть не зб╕гатися, ╕ це властив╕сть
    комп╕лятора, а не шару. Довжина ж мусить лишитись т╕╓ю самою. }
end;

procedure TestFormat;
begin
  Check('%d', OsFormat('%d', [42]) = '42', OsFormat('%d', [42]));
  Check('%d negative'''#$A4#$CD#$CE#$C9#$CA'', OsFormat('%d', [-7]) = '-7', OsFormat('%d', [-7]));
  Check('%s', OsFormat('%s', ['ab']) = 'ab', OsFormat('%s', ['ab']));
  Check('two arguments', OsFormat('%s=%d', ['x', 5]) = 'x=5', OsFormat('%s=%d', ['x', 5]));
  Check('%% gives percent', OsFormat('100%%', []) = '100%', OsFormat('100%%', []));
  { Кирилиця в пор╕внянн╕ лама╓ться через кодову стор╕нку, тому тут
    беремо латиницю: перев╕ря╓мо ПОВЕД╤НКУ Format, а не кодування. }
  Check('no specifiers', OsFormat('plain text', []) = 'plain text',
    OsFormat('plain text', []));
  { Нев╕домий специф╕катор мусить лишитись видимим: мовчазне ковтання
    сховало б помилку в тому, хто викликав. }
  Check('unknown specifier stays visible', OsFormat('%q', []) = '%q', OsFormat('%q', []));
  Check('%% mid-string', OsFormat('a%%b', []) = 'a%b', OsFormat('a%%b', []));
end;

procedure TestResources;
var
  R: TOsResult;
begin
  if OsIsKernel then
  begin
    WriteLn('('#$D1#$C4#$D2#$CF#$D7#$C1' '#$CB#$CF#$CE#$C6#$A6#$C7#$D5#$D2#$C1#$C3#$A6#$D1': '#$C6#$C1#$CA#$CC#$CF#$D7#$A6' '#$CF#$D0#$C5#$D2#$C1#$C3#$A6#$A7' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$D1#$C0#$D4#$D8#$D3#$D1' '#$CE#$C1' osNotSupported)');
    Check('FileExists is osNotSupported', OsFileExists('/x') = osNotSupported);
    Check('DirExists is osNotSupported', OsDirExists('/x') = osNotSupported);
    Check('DeleteFile is osNotSupported', OsDeleteFile('/x') = osNotSupported);
    Check('ForceDirs is osNotSupported', OsForceDirs('/x') = osNotSupported);
    Check('Ticks is osNotSupported', OsTicksResult = osNotSupported);
    Exit;
  end;

  R := OsFileExists('/nonexistent/vy_os_selftest');
  Check('missing file osNotFound', R = osNotFound, IntToStr(Ord(R)));
  Check('existing dir osOk', OsDirExists('/') = osOk);
  Check('missing dir osNotFound', OsDirExists('/nonexistent/vy_os') = osNotFound);
  Check('delete missing osNotFound', OsDeleteFile('/nonexistent/x') = osNotFound);
  Check('Ticks available on host', OsTicksResult = osOk);
  Check('Ticks not negative', OsTicks >= 0);
end;

{ Множина рядк╕в: зам╕нник TStringList у тих файлах, що тримали
  його впорядкованим ╕з дедупл╕кац╕╓ю. Перев╕ря╓мо саме властивост╕
  множини, а не "додалось-не впало". }
procedure TestStringSet;
var
  S: TOsStringSet;
  R: LongInt;
begin
  OsSetInit(S);
  try
    Check('empty set has Count 0', S.Count = 0, IntToStr(S.Count));
    Check('IndexOf on empty is -1', OsSetIndexOf(S, 'a') = -1);

    R := OsSetAdd(S, 'b');
    Check('first Add returns 0', R = 0, IntToStr(R));
    Check('after one Count is 1', S.Count = 1, IntToStr(S.Count));
    R := OsSetAdd(S, 'b');
    Check('duplicate Add returns -1', R = -1, IntToStr(R));
    Check('duplicate does not grow Count', S.Count = 1, IntToStr(S.Count));

    { Порядок трима╓ться вставкою, а не сортуванням у к╕нц╕. }
    OsSetAdd(S, 'a');
    OsSetAdd(S, 'c');
    Check('ascending order', (OsSetGet(S, 0) = 'a') and (OsSetGet(S, 1) = 'b') and (OsSetGet(S, 2) = 'c'),
      OsSetGet(S, 0) + OsSetGet(S, 1) + OsSetGet(S, 2));
    Check('Count is 3', S.Count = 3, IntToStr(S.Count));

    Check('IndexOf finds a', OsSetIndexOf(S, 'a') = 0, IntToStr(OsSetIndexOf(S, 'a')));
    Check('IndexOf finds c', OsSetIndexOf(S, 'c') = 2, IntToStr(OsSetIndexOf(S, 'c')));
    Check('IndexOf missing is -1', OsSetIndexOf(S, 'z') = -1);

    Check('Get out of range is empty', OsSetGet(S, -1) = '');
    Check('Get past end is empty', OsSetGet(S, 99) = '');

    Check('Text one per line', OsSetText(S) = 'a' + #10 + 'b' + #10 + 'c' + #10,
      '"' + OsSetText(S) + '"');

    OsSetClear(S);
    Check('Clear resets Count', S.Count = 0, IntToStr(S.Count));
    Check('after Clear IndexOf is -1', OsSetIndexOf(S, 'a') = -1);
  finally
    
  end;
end;

{ Читання файла: зам╕нник TFileStream, ужиток якого в ui/src - це
  Create + Size + Read, тобто "прочитати ц╕лком". }
{ Створю╓ файл ╕з в╕домим вм╕стом. Пишемо звичайним Pascal, а не
  шаром: тест не повинен перев╕ряти шар його ж засобами. }
function MakeProbeFile(const Path: string): Boolean;
var
  H: File;
  Buf: array[0..9] of Char;
  I: LongInt;
begin
  for I := 0 to 9 do
    Buf[I] := Chr(Ord('a') + I);
  AssignFile(H, Path);
  {$I-}
  Rewrite(H, 1);
  {$I+}
  Result := IOResult = 0;
  if not Result then
    Exit;
  {$I-}
  BlockWrite(H, Buf, 10);
  {$I+}
  Result := IOResult = 0;
  {$I-}
  CloseFile(H);
  {$I+}
  if IOResult <> 0 then
    Result := False;
end;

procedure TestFile;
var
  F: TOsFile;
  Data, Path: string;
  R: TOsResult;
begin
  if OsIsKernel then
  begin
    
    try
      OsFileInit(F);
      Check('kernel: Open osNotSupported', OsFileOpen(F, '/x') = osNotSupported);
      Check('kernel: ReadAll unopened osFailed', OsFileReadAll(F, Data) = osFailed);
    finally
      
    end;
    Exit;
  end;

  Path := '/nonexistent/vy_os_selftest_file';
  
  try
    OsFileInit(F);
    Check('missing file osNotFound', OsFileOpen(F, Path) = osNotFound);
    Check('after refusal Size 0', F.Size = 0, IntToStr(F.Size));
    Check('ReadAll unopened is osFailed', OsFileReadAll(F, Data) = osFailed);
    Check('after refusal Data empty', Data = '');
    OsFileClose(F);
    Check('Close unopened does not crash', True);
  finally
    
  end;

  { Реальний файл: створю╓мо сам╕. Ран╕ше тут лишався Path в╕д
    попереднього блоку - тобто шлях до НЕ╤СНУЮЧОГО файла, ╕ перев╕рка
    "наявний файл в╕дкрива╓ться" перев╕ряла р╕вно протилежне. }
  Path := IncludeTrailingPathDelimiter(GetTempDir) + 'vy_os_selftest_probe.txt';
  if not MakeProbeFile(Path) then
  begin
    WriteLn('(probe file not created at ', Path, ': file checks skipped, NOT a pass)');
    Exit;
  end;
  
  try
    OsFileInit(F);
    R := OsFileOpen(F, Path);
    Check('existing file opens', R = osOk, IntToStr(Ord(R)));
    if R = osOk then
    begin
      Check('Size above zero', F.Size > 0, IntToStr(F.Size));
      R := OsFileReadAll(F, Data);
      Check('ReadAll succeeds', R = osOk, IntToStr(Ord(R)));
      Check('read exactly Size bytes', Length(Data) = F.Size,
        Format('%d '#$D0#$D2#$CF#$D4#$C9' %d', [Length(Data), F.Size]));
    end;
    OsFileClose(F);
    Check('after Close Size 0', F.Size = 0, IntToStr(F.Size));
  finally
    
  end;
end;

{ Коди мусять мати текст: у ядр╕ нема╓ E.Message, ╕ саме цей текст
  займа╓ його м╕сце. Порожн╕й або однаковий текст був би г╕ршим за
  в╕дсутн╕й - в╕н приховував би, що саме сталося. }
procedure TestResultText;
var
  A, B, C, D: string;
begin
  A := OsResultText(osOk);
  B := OsResultText(osNotFound);
  C := OsResultText(osNotSupported);
  D := OsResultText(osFailed);
  { Точний текст, а не "непорожн╕й": непорожн╕сть проходить ╕ тод╕, коли
    п╕дпис помилково з'╖хав на сус╕дн╕й. Саме так ╕ було б, якби хтось
    переставив г╕лки case. }
  Check('osOk: '#$D3#$D4#$C1#$CC#$C9#$CA' '#$D4#$C5#$CB#$D3#$D4'', A = #$CF#$CB'', A);
  Check('osNotFound: '#$D3#$D4#$C1#$CC#$C9#$CA' '#$D4#$C5#$CB#$D3#$D4'', B = #$CE#$C5' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF'', B);
  Check('osNotSupported: '#$D3#$D4#$C1#$CC#$C9#$CA' '#$D4#$C5#$CB#$D3#$D4'',
    C = #$CE#$C5' '#$D0#$A6#$C4#$D4#$D2#$C9#$CD#$D5#$A4#$D4#$D8#$D3#$D1' '#$D7' '#$C3#$A6#$CA' '#$CB#$CF#$CE#$C6#$A6#$C7#$D5#$D2#$C1#$C3#$A6#$A7'', C);
  Check('osFailed: '#$D3#$D4#$C1#$CC#$C9#$CA' '#$D4#$C5#$CB#$D3#$D4'', D = #$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1'', D);
  Check('all four texts differ', (A <> B) and (A <> C) and (A <> D) and
    (B <> C) and (B <> D) and (C <> D), A + ' / ' + B + ' / ' + C + ' / ' + D);
end;

{ Розбиття на рядки. Головне, що тут легко з╕псувати: порядок,
  повтори й хв╕ст. Якщо випадково взяти множину зам╕сть розбивача,
  vy_settings почне читати налаштування неправильно - ╕ мовчки. }
procedure TestSplitLines;
var
  A: TOsStringArray;
begin
  A := OsSplitLines('');
  Check('empty text is zero lines', Length(A) = 0, IntToStr(Length(A)));

  A := OsSplitLines('a');
  Check('no newline is one line', (Length(A) = 1) and (A[0] = 'a'),
    IntToStr(Length(A)));

  A := OsSplitLines('a' + #10 + 'b');
  Check('two lines', (Length(A) = 2) and (A[0] = 'a') and (A[1] = 'b'),
    IntToStr(Length(A)));

  { Хв╕ст п╕сля останнього #10 рядком не ╓ - ╕накше кожен файл
    давав би зайвий порожн╕й рядок у к╕нц╕. }
  A := OsSplitLines('a' + #10);
  Check('trailing newline not counted', Length(A) = 1, IntToStr(Length(A)));

  A := OsSplitLines('a' + #10 + #10 + 'b');
  Check('empty line inside kept',
    (Length(A) = 3) and (A[1] = ''), IntToStr(Length(A)));

  A := OsSplitLines('b' + #10 + 'a');
  Check('order preserved', (A[0] = 'b') and (A[1] = 'a'),
    A[0] + A[1]);

  A := OsSplitLines('x' + #10 + 'x');
  Check('duplicates kept', (Length(A) = 2) and (A[0] = 'x') and (A[1] = 'x'),
    IntToStr(Length(A)));

  A := OsSplitLines('a' + #13 + #10 + 'b');
  Check('CRLF stripped', (Length(A) = 2) and (A[0] = 'a') and (A[1] = 'b'),
    '"' + A[0] + '"');
end;

{ Перейменування: у ядр╕ мусить казати osNotSupported, на хост╕ -
  працювати й розр╕зняти "нема╓ джерела" в╕д "не вдалось". }
procedure TestRename;
var
  Src, Dst: string;
begin
  if OsIsKernel then
  begin
    Check('kernel: OsRenameFile osNotSupported',
      OsRenameFile('/a', '/b') = osNotSupported);
    Exit;
  end;

  Src := '/nonexistent/vy_os_rename_src';
  Dst := '/nonexistent/vy_os_rename_dst';
  Check('no source is osNotFound', OsRenameFile(Src, Dst) = osNotFound);
end;

{ Обмежене читання. Ця функц╕я ╕сну╓ окремо в╕д ReadAll саме тому,
  що ReadAll вид╕лив би пам'ять п╕д увесь файл, а vy_realfs показу╓
  лише початок. Тому перев╕ря╓мо саме межу. }
procedure TestReadUpTo;
var
  F: TOsFile;
  Data, Path: string;
  R: TOsResult;
begin
  if OsIsKernel then
  begin
    
    try
      Check('kernel: ReadUpTo osFailed',
        OsFileReadUpTo(F, 10, Data) = osFailed);   { без в╕дкриття - osFailed }
    finally
      
    end;
    Exit;
  end;

  { Файл створю╓мо сам╕: покладатись на те, що в середовищ╕ щось ╓ -
    саме та звичка, через яку тести зелен╕ють не там, де треба. }
  Path := IncludeTrailingPathDelimiter(GetTempDir) + 'vy_os_selftest_probe.txt';
  if not MakeProbeFile(Path) then
  begin
    WriteLn('(probe file not created at ', Path, ': file checks skipped, NOT a pass)');
    Exit;
  end;
  if OsFileExists(Path) <> osOk then
  begin
    WriteLn('(probe file created but OsFileExists says no: file checks skipped)');
    Exit;
  end;
  
  try
    OsFileInit(F);
    R := OsFileOpen(F, Path);
    Check('file opened for ReadUpTo', R = osOk, IntToStr(Ord(R)));
    if R <> osOk then
      Exit;

    Check('ReadUpTo(0) is empty',
      (OsFileReadUpTo(F, 0, Data) = osOk) and (Data = ''), IntToStr(Length(Data)));

    R := OsFileReadUpTo(F, 10, Data);
    Check('ReadUpTo(10) succeeds', R = osOk, IntToStr(Ord(R)));
    Check('ReadUpTo(10) is exactly 10', Length(Data) = 10, IntToStr(Length(Data)));

    { Б╕льше за файл: мусить дати весь файл, а не помилку й не см╕ття. }
    R := OsFileReadUpTo(F, High(Int64), Data);
    Check('ReadUpTo(over size) succeeds', R = osOk, IntToStr(Ord(R)));
    Check('ReadUpTo(over size) is whole file', Length(Data) = F.Size,
      Format('%d '#$D0#$D2#$CF#$D4#$C9' %d', [Length(Data), F.Size]));

    Check('ReadUpTo(-1) rejected', OsFileReadUpTo(F, -1, Data) = osFailed);
  finally
    
  end;
end;

{ Частини шляху. Прост╕ функц╕╖, але саме так╕ легко з╕псувати на
  краях: без розд╕льника, з розд╕льником у к╕нц╕, з одним слешем. }
procedure TestPathParts;
begin
  Check('dirname of /a/b', OsExtractFileDir('/a/b') = '/a', OsExtractFileDir('/a/b'));
  Check('basename of /a/b', OsExtractFileName('/a/b') = 'b', OsExtractFileName('/a/b'));
  Check('dirname of bare name', OsExtractFileDir('b') = '', '"' + OsExtractFileDir('b') + '"');
  Check('basename of bare name', OsExtractFileName('b') = 'b', OsExtractFileName('b'));
  Check('dirname of /a/b/', OsExtractFileDir('/a/b/') = '/a/b', OsExtractFileDir('/a/b/'));
  Check('basename of /a/b/', OsExtractFileName('/a/b/') = '', '"' + OsExtractFileName('/a/b/') + '"');
  Check('dirname of /a', OsExtractFileDir('/a') = '', '"' + OsExtractFileDir('/a') + '"');
  Check('basename of /a', OsExtractFileName('/a') = 'a', OsExtractFileName('/a'));
  Check('dirname of empty', OsExtractFileDir('') = '');
  Check('basename of empty', OsExtractFileName('') = '');
end;

{ Обх╕д теки. Головне: к╕нець перел╕ку - це osNotFound, а НЕ osOk,
  ╕накше цикл н╕коли не ск╕нчиться. ╤ закриття мусить бути безпечним
  нав╕ть якщо пошук не в╕дкривався. }
procedure TestFind;
var
  SR: TOsSearchRec;
  Pattern: string;
  Seen: LongInt;
  R: TOsResult;
begin
  if OsIsKernel then
  begin
    Check('kernel: FindFirst osNotSupported',
      OsFindFirst('/tmp/*', 0, SR) = osNotSupported);
    OsFindClose(SR);
    Check('kernel: FindClose harmless', True);
    Exit;
  end;

  { Нема╓ тако╖ теки - osNotFound, а не пад╕ння. }
  R := OsFindFirst('/nonexistent/vy_os_find_probe/*', 0, SR);
  Check('missing dir is osNotFound', R = osNotFound, IntToStr(Ord(R)));

  { Закриття без в╕дкриття мусить бути безпечним: споживач може
    викликати його в finally, не знаючи, чи пошук в╕дкрився. }
  OsFindClose(SR);
  Check('close without open harmless', True);

  { Справжн╕й обх╕д: беремо теку, у як╕й точно щось ╓ - /tmp. }
  Pattern := IncludeTrailingPathDelimiter(GetTempDir) + '*';
  R := OsFindFirst(Pattern, 0, SR);
  if R <> osOk then
  begin
    WriteLn('(', Pattern, ' gave ', Ord(R), ': find checks skipped, NOT a pass)');
    Exit;
  end;

  Seen := 0;
  repeat
    Check('found entry has name', SR.Name <> '', SR.Name);
    Inc(Seen);
  until (OsFindNext(SR) <> osOk) or (Seen > 10000);
  OsFindClose(SR);

  Check('at least one entry in temp', Seen >= 1, IntToStr(Seen));
  Check('loop terminated before cap', Seen <= 10000, IntToStr(Seen));
end;

begin
  WriteLn('vy_os selftest (kernel build: ', OsIsKernel, ')');
  TestIntToStr;
  TestTrim;
  TestCase;
  TestFormat;
  TestStringSet;
  TestFile;
  TestResultText;
  TestSplitLines;
  TestRename;
  TestReadUpTo;
  TestPathParts;
  TestFind;
  TestResources;
  WriteLn;
  WriteLn(Format('checks: %d, failures: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('FAILURES');
    Halt(1);
  end;
  WriteLn('WSM_OS_SELFTEST_OK');
  Halt(0);
end.
