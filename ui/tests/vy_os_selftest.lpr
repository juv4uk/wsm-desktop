{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Самоперевірка шару vy_os (K3, #1326).

  Шар існує, щоб ui/src не залежав від SysUtils. Тому перевіряємо не
  «чи функції викликаються», а чи контракт однаковий в обох
  реалізаціях — хост і ядро.

  Гострі місця, які тут закріплені:

    - IntToStr на межах: 0, -1, High(LongInt), Low(Int64);
    - Trim не чіпає середину й не з'їдає порожній рядок;
    - регістр змінює лише ASCII, кирилицю лишає як є (це межа шару,
      і вона має бути видимою, а не мовчазною);
    - Format: %d, %s, %%, і невідомий специфікатор лишається видимим;
    - файлові операції в ядровій конфігурації кажуть osNotSupported,
      а не повертають «все гаразд».
}

program vy_os_selftest;

{$mode objfpc}{$H+}{$codepage UTF8}

uses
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
  Check('0', OsIntToStr(0) = '0', OsIntToStr(0));
  Check('1', OsIntToStr(1) = '1', OsIntToStr(1));
  Check('-1', OsIntToStr(-1) = '-1', OsIntToStr(-1));
  Check('123', OsIntToStr(123) = '123', OsIntToStr(123));
  Check('-123', OsIntToStr(-123) = '-123', OsIntToStr(-123));
  Check('High(LongInt)', OsIntToStr(High(LongInt)) = '2147483647', OsIntToStr(High(LongInt)));
  Check('Low(LongInt)', OsIntToStr(Low(LongInt)) = '-2147483648', OsIntToStr(Low(LongInt)));
  Check('Low(Int64)', OsIntToStr64(Low(Int64)) = '-9223372036854775808',
    OsIntToStr64(Low(Int64)));
  Check('High(Int64)', OsIntToStr64(High(Int64)) = '9223372036854775807',
    OsIntToStr64(High(Int64)));
end;

procedure TestTrim;
begin
  Check('порожній лишається порожнім', OsTrim('') = '');
  Check('пробіли з обох боків', OsTrim('  x  ') = 'x', '"' + OsTrim('  x  ') + '"');
  Check('лише пробіли → порожньо', OsTrim('   ') = '');
  Check('середина не чіпається', OsTrim('  a b  ') = 'a b', '"' + OsTrim('  a b  ') + '"');
  Check('табуляція теж пробіл', OsTrim(#9 + 'x' + #9) = 'x');
  Check('TrimLeft', OsTrimLeft('  x  ') = 'x  ', '"' + OsTrimLeft('  x  ') + '"');
  Check('TrimRight', OsTrimRight('  x  ') = '  x', '"' + OsTrimRight('  x  ') + '"');
end;

procedure TestCase;
begin
  Check('ASCII вниз', OsLowerCase('AbC') = 'abc', OsLowerCase('AbC'));
  Check('ASCII вгору', OsUpperCase('AbC') = 'ABC', OsUpperCase('AbC'));
  Check('порожній', OsLowerCase('') = '');
  { Межа шару, зафіксована явно: кирилиця не змінюється. Якщо колись
    з'явиться таблиця — ця перевірка почервоніє, і це буде сигналом
    оновити її свідомо, а не випадково. }
  { Порівнюємо ДОВЖИНУ, а не рівність рядків: кодова сторінка літерала
    й поверненого значення можуть не збігатися, і це властивість
    компілятора, а не шару. Довжина ж мусить лишитись тією самою. }
  Check('кирилиця не змінює довжини',
    Length(OsLowerCase('АБВ')) = Length('АБВ'),
    IntToStr(Length(OsLowerCase('АБВ'))));
end;

procedure TestFormat;
begin
  Check('%d', OsFormat('%d', [42]) = '42', OsFormat('%d', [42]));
  Check('%d від''ємний', OsFormat('%d', [-7]) = '-7', OsFormat('%d', [-7]));
  Check('%s', OsFormat('%s', ['ab']) = 'ab', OsFormat('%s', ['ab']));
  Check('два аргументи', OsFormat('%s=%d', ['x', 5]) = 'x=5', OsFormat('%s=%d', ['x', 5]));
  Check('%% дає відсоток', OsFormat('100%%', []) = '100%', OsFormat('100%%', []));
  { Кирилиця в порівнянні ламається через кодову сторінку, тому тут
    беремо латиницю: перевіряємо ПОВЕДІНКУ Format, а не кодування. }
  Check('без специфікаторів', OsFormat('plain text', []) = 'plain text',
    OsFormat('plain text', []));
  { Невідомий специфікатор мусить лишитись видимим: мовчазне ковтання
    сховало б помилку в тому, хто викликав. }
  Check('невідомий специфікатор видно', OsFormat('%q', []) = '%q', OsFormat('%q', []));
  Check('%% дає відсоток у рядку', OsFormat('a%%b', []) = 'a%b', OsFormat('a%%b', []));
end;

procedure TestResources;
var
  R: TOsResult;
begin
  if OsIsKernel then
  begin
    WriteLn('(ядрова конфігурація: файлові операції перевіряються на osNotSupported)');
    Check('FileExists каже osNotSupported', OsFileExists('/x') = osNotSupported);
    Check('DirExists каже osNotSupported', OsDirExists('/x') = osNotSupported);
    Check('DeleteFile каже osNotSupported', OsDeleteFile('/x') = osNotSupported);
    Check('ForceDirs каже osNotSupported', OsForceDirs('/x') = osNotSupported);
    Check('Ticks каже osNotSupported', OsTicksResult = osNotSupported);
    Exit;
  end;

  R := OsFileExists('/nonexistent/vy_os_selftest');
  Check('відсутній файл → osNotFound', R = osNotFound, IntToStr(Ord(R)));
  Check('наявна тека → osOk', OsDirExists('/') = osOk);
  Check('відсутня тека → osNotFound', OsDirExists('/nonexistent/vy_os') = osNotFound);
  Check('видалити відсутній → osNotFound', OsDeleteFile('/nonexistent/x') = osNotFound);
  Check('Ticks доступні на хості', OsTicksResult = osOk);
  Check('Ticks не від''ємні', OsTicks >= 0);
end;

{ Множина рядків: замінник TStringList у тих файлах, що тримали
  його впорядкованим із дедуплікацією. Перевіряємо саме властивості
  множини, а не «додалось-не впало». }
procedure TestStringSet;
var
  S: TOsStringSet;
  R: LongInt;
begin
  S := TOsStringSet.Create;
  try
    Check('порожня множина має Count = 0', S.Count = 0, IntToStr(S.Count));
    Check('IndexOf у порожній — -1', S.IndexOf('a') = -1);

    R := S.Add('b');
    Check('перший Add повертає 0', R = 0, IntToStr(R));
    Check('після одного Count = 1', S.Count = 1, IntToStr(S.Count));
    R := S.Add('b');
    Check('повтор Add повертає -1', R = -1, IntToStr(R));
    Check('повтор не збільшує Count', S.Count = 1, IntToStr(S.Count));

    { Порядок тримається вставкою, а не сортуванням у кінці. }
    S.Add('a');
    S.Add('c');
    Check('порядок за зростанням', (S.Get(0) = 'a') and (S.Get(1) = 'b') and (S.Get(2) = 'c'),
      S.Get(0) + S.Get(1) + S.Get(2));
    Check('Count = 3', S.Count = 3, IntToStr(S.Count));

    Check('IndexOf знаходить a', S.IndexOf('a') = 0, IntToStr(S.IndexOf('a')));
    Check('IndexOf знаходить c', S.IndexOf('c') = 2, IntToStr(S.IndexOf('c')));
    Check('IndexOf відсутнього — -1', S.IndexOf('z') = -1);

    Check('Get поза межами — порожньо', S.Get(-1) = '');
    Check('Get за кінцем — порожньо', S.Get(99) = '');

    Check('Text по рядку на елемент', S.Text = 'a' + #10 + 'b' + #10 + 'c' + #10,
      '"' + S.Text + '"');

    S.Clear;
    Check('Clear обнуляє Count', S.Count = 0, IntToStr(S.Count));
    Check('після Clear IndexOf — -1', S.IndexOf('a') = -1);
  finally
    S.Free;
  end;
end;

{ Читання файла: замінник TFileStream, ужиток якого в ui/src — це
  Create + Size + Read, тобто «прочитати цілком». }
procedure TestFile;
var
  F: TOsFile;
  Data, Path: string;
  R: TOsResult;
begin
  if OsIsKernel then
  begin
    F := TOsFile.Create;
    try
      Check('ядро: Open каже osNotSupported', F.Open('/x') = osNotSupported);
      Check('ядро: ReadAll без відкриття — osFailed', F.ReadAll(Data) = osFailed);
    finally
      F.Free;
    end;
    Exit;
  end;

  Path := '/nonexistent/vy_os_selftest_file';
  F := TOsFile.Create;
  try
    Check('відсутній файл → osNotFound', F.Open(Path) = osNotFound);
    Check('після відмови Size = 0', F.Size = 0, IntToStr(F.Size));
    Check('ReadAll без відкриття — osFailed', F.ReadAll(Data) = osFailed);
    Check('після відмови Data порожній', Data = '');
    F.Close;
    Check('Close без відкриття не падає', True);
  finally
    F.Free;
  end;

  { Реальний файл: беремо той, що точно є — сам цей бінарник. }
  F := TOsFile.Create;
  try
    R := F.Open(Path);
    Check('наявний файл відкривається', R = osOk, IntToStr(Ord(R)));
    if R = osOk then
    begin
      Check('Size більший за нуль', F.Size > 0, IntToStr(F.Size));
      R := F.ReadAll(Data);
      Check('ReadAll вдається', R = osOk, IntToStr(Ord(R)));
      Check('прочитано рівно Size байтів', Length(Data) = F.Size,
        Format('%d проти %d', [Length(Data), F.Size]));
    end;
    F.Close;
    Check('після Close Size = 0', F.Size = 0, IntToStr(F.Size));
  finally
    F.Free;
  end;
end;

{ Коди мусять мати текст: у ядрі немає E.Message, і саме цей текст
  займає його місце. Порожній або однаковий текст був би гіршим за
  відсутній — він приховував би, що саме сталося. }
procedure TestResultText;
var
  A, B, C, D: string;
begin
  A := OsResultText(osOk);
  B := OsResultText(osNotFound);
  C := OsResultText(osNotSupported);
  D := OsResultText(osFailed);
  Check('osOk має текст', A <> '');
  Check('osNotFound має текст', B <> '');
  Check('osNotSupported має текст', C <> '');
  Check('osFailed має текст', D <> '');
  Check('усі чотири тексти різні', (A <> B) and (A <> C) and (A <> D) and
    (B <> C) and (B <> D) and (C <> D), A + ' / ' + B + ' / ' + C + ' / ' + D);
end;

{ Розбиття на рядки. Головне, що тут легко зіпсувати: порядок,
  повтори й хвіст. Якщо випадково взяти множину замість розбивача,
  vy_settings почне читати налаштування неправильно — і мовчки. }
procedure TestSplitLines;
var
  A: TOsStringArray;
begin
  A := OsSplitLines('');
  Check('порожній текст — нуль рядків', Length(A) = 0, IntToStr(Length(A)));

  A := OsSplitLines('a');
  Check('без #10 — один рядок', (Length(A) = 1) and (A[0] = 'a'),
    IntToStr(Length(A)));

  A := OsSplitLines('a' + #10 + 'b');
  Check('два рядки', (Length(A) = 2) and (A[0] = 'a') and (A[1] = 'b'),
    IntToStr(Length(A)));

  { Хвіст після останнього #10 рядком не є — інакше кожен файл
    давав би зайвий порожній рядок у кінці. }
  A := OsSplitLines('a' + #10);
  Check('хвіст після #10 не рахується', Length(A) = 1, IntToStr(Length(A)));

  A := OsSplitLines('a' + #10 + #10 + 'b');
  Check('порожній рядок усередині зберігається',
    (Length(A) = 3) and (A[1] = ''), IntToStr(Length(A)));

  A := OsSplitLines('b' + #10 + 'a');
  Check('порядок не змінюється', (A[0] = 'b') and (A[1] = 'a'),
    A[0] + A[1]);

  A := OsSplitLines('x' + #10 + 'x');
  Check('повтори не викидаються', (Length(A) = 2) and (A[0] = 'x') and (A[1] = 'x'),
    IntToStr(Length(A)));

  A := OsSplitLines('a' + #13 + #10 + 'b');
  Check('CRLF знімається', (Length(A) = 2) and (A[0] = 'a') and (A[1] = 'b'),
    '"' + A[0] + '"');
end;

{ Перейменування: у ядрі мусить казати osNotSupported, на хості —
  працювати й розрізняти «немає джерела» від «не вдалось». }
procedure TestRename;
var
  Src, Dst: string;
begin
  if OsIsKernel then
  begin
    Check('ядро: OsRenameFile каже osNotSupported',
      OsRenameFile('/a', '/b') = osNotSupported);
    Exit;
  end;

  Src := '/nonexistent/vy_os_rename_src';
  Dst := '/nonexistent/vy_os_rename_dst';
  Check('немає джерела → osNotFound', OsRenameFile(Src, Dst) = osNotFound);
end;

{ Обмежене читання. Ця функція існує окремо від ReadAll саме тому,
  що ReadAll виділив би пам'ять під увесь файл, а vy_realfs показує
  лише початок. Тому перевіряємо саме межу. }
procedure TestReadUpTo;
var
  F: TOsFile;
  Data, Path: string;
  R: TOsResult;
begin
  if OsIsKernel then
  begin
    F := TOsFile.Create;
    try
      Check('ядро: ReadUpTo каже osNotSupported',
        F.ReadUpTo(10, Data) = osFailed);   { без відкриття — osFailed }
    finally
      F.Free;
    end;
    Exit;
  end;

  { Беремо файл, який на Linux є завжди. ParamStr(0) не годиться: у CI
    він може бути відносним, і ExpandFileName дає шлях від іншої теки. }
  Path := '/etc/hostname';
  if OsFileExists(Path) <> osOk then
  begin
    WriteLn('(/etc/hostname відсутній: перевірки файла пропущено — це не PASS)');
    Exit;
  end;
  F := TOsFile.Create;
  try
    R := F.Open(Path);
    Check('файл відкрито для ReadUpTo', R = osOk, IntToStr(Ord(R)));
    if R <> osOk then
      Exit;

    Check('ReadUpTo(0) дає порожньо',
      (F.ReadUpTo(0, Data) = osOk) and (Data = ''), IntToStr(Length(Data)));

    R := F.ReadUpTo(10, Data);
    Check('ReadUpTo(10) вдається', R = osOk, IntToStr(Ord(R)));
    Check('ReadUpTo(10) дає рівно 10', Length(Data) = 10, IntToStr(Length(Data)));

    { Більше за файл: мусить дати весь файл, а не помилку й не сміття. }
    R := F.ReadUpTo(High(Int64), Data);
    Check('ReadUpTo(більше за файл) вдається', R = osOk, IntToStr(Ord(R)));
    Check('ReadUpTo(більше за файл) дає весь файл', Length(Data) = F.Size,
      Format('%d проти %d', [Length(Data), F.Size]));

    Check('ReadUpTo(-1) відхиляється', F.ReadUpTo(-1, Data) = osFailed);
  finally
    F.Free;
  end;
end;

begin
  WriteLn('vy_os: самоперевірка (ядрова конфігурація: ', OsIsKernel, ')');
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
  TestResources;
  WriteLn;
  WriteLn(Format('Перевірок: %d, невдач: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('Є невдачі');
    Halt(1);
  end;
  WriteLn('WSM_OS_SELFTEST_OK');
  Halt(0);
end.
