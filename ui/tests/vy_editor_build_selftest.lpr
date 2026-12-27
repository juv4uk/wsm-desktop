{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Інтеграційний самотест FPC: процес не блокує UI, вивід парситься, процес скасовується. }
program vy_editor_build_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  vy_wm_types,
  {$IFDEF UNIX}cwstring,{$ENDIF}
  Classes, SysUtils, BaseUnix,
  vy_region, vy_wm, vy_events, vy_cells, vy_editor, vy_editor_host, vy_editfile, vy_editbuf, vy_wm_menu, vy_wm_windows, vy_wm_core;

var
  Checks, Failed: LongInt;
  Wm: TWm;
  Damage: TRegion;
  Root, SourcePath, FakeCompiler, SlowCompiler, HelloPath, FakeKistochka: string;
  B: PEditBuf;
  WinIndex, GridRows, DiagRow: LongInt;
  StartedAt: QWord;

procedure Check(Ok: Boolean; const Name: string);
begin
  Inc(Checks);
  if Ok then WriteLn('PASS ', Name)
  else begin Inc(Failed); WriteLn('FAIL ', Name); end;
end;

procedure WriteExecutable(const Path, Body: string);
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmCreate);
  if Body <> '' then F.WriteBuffer(Body[1], Length(Body));
  F.Free;
  if fpChmod(PChar(Path), &755) <> 0 then
  begin
    WriteLn('НЕ ВДАЛОСЯ: тестовий компілятор не став виконуваним');
    Halt(1);
  end;
end;

{ Крутить цикл UI, доки йде збирання чи запущена програма. }
procedure PumpUntilIdle(TimeoutMs: QWord);
var
  Quiet: LongInt;
begin
  StartedAt := GetTickCount64;
  Quiet := 0;
  while (Quiet < 3) and (GetTickCount64 - StartedAt < TimeoutMs) do
  begin
    EditorPump(Wm, Damage);
    if EditorBuildIsBusy or EditorRunIsBusy then Quiet := 0 else Inc(Quiet);
    Sleep(10);
  end;
end;

procedure PumpUntilFinished(TimeoutMs: QWord);
begin
  StartedAt := GetTickCount64;
  while EditorBuildIsBusy and (GetTickCount64 - StartedAt < TimeoutMs) do
  begin
    EditorPump(Wm, Damage);
    Sleep(10);
  end;
  EditorPump(Wm, Damage);
end;

begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Checks := 0;
  Failed := 0;
  Root := IncludeTrailingPathDelimiter(GetTempDir(False)) +
    'wsm-editor-build-' + IntToStr(GetTickCount64);
  if not ForceDirectories(Root) then
  begin
    WriteLn('НЕ ВДАЛОСЯ: тимчасова тека не створюється');
    Halt(1);
  end;

  SourcePath := IncludeTrailingPathDelimiter(Root) + 'Програма з пробілом.pas';
  FakeCompiler := IncludeTrailingPathDelimiter(Root) + 'fake-fpc.sh';
  SlowCompiler := IncludeTrailingPathDelimiter(Root) + 'slow-fpc.sh';
  WriteExecutable(FakeCompiler,
    '#!/bin/sh'#10 +
    'src=""'#10 +
    'for arg in "$@"; do src="$arg"; done'#10 +
    'printf "%s\n" "${src}(5,7) Error: штучна помилка"'#10 +
    'sleep 1'#10 +
    'exit 1'#10);
  WriteExecutable(SlowCompiler, '#!/bin/sh'#10'exec /bin/sleep 30'#10);

  WmInit(Wm, 640, 480);
  SetLength(Damage, 0);
  EditorHostBind;
  EditorHostSetCompilerPath(FakeCompiler);
  EditorOpenMemory(Wm, SourcePath,
    'program Demo;'#10'begin'#10'  WriteLn(42);'#10'  WriteLn(7);'#10'  WriteLn(13);'#10'end.', Damage);
  B := EditorBuffer;
  Check(B <> nil, 'буфер редактора доступний');
  Check(EditSaveFile(SourcePath, B^) = '', 'вихідний Pascal-файл збережений');
  Check(EditorHandleKey(Wm, Ord('x'), 0, Damage), 'редактор приймає зміну перед збиранням');
  Check(EditModified(B^), 'перед збиранням є незбережена зміна');

  EditorCommand(Wm, EditorCmdBuild, Damage);
  EditorPump(Wm, Damage);
  Check(EditorBuildIsBusy, 'FPC запускається асинхронно, цикл UI повертається');
  PumpUntilFinished(4000);
  Check(not EditorBuildIsBusy, 'підставний компілятор завершується без блокування UI');
  Check(EditorDiagnosticCount = 1, 'stdout/stderr FPC перетворено на діагностику');
  Check(not EditModified(B^), 'зміни збережено до запуску компілятора');

  WinIndex := ActiveTop(Wm);
  GridRows := Wm.Win[WinIndex].Grid^.Rows;
  DiagRow := GridRows - 6; { п'ятий рядок панелі діагностик починається тут }
  EditorMouseDown(Wm, Wm.Win[WinIndex].X + 4,
    Wm.Win[WinIndex].Y + TitleH + DiagRow * CellH + 1, Damage);
  Check((B^.Cursor.Line = 4) and (EditColumn(B^, B^.Cursor) = 6),
    'клік по повідомленню веде на рядок 5, стовпець 7');

  EditorHostSetCompilerPath(SlowCompiler);
  Check(EditorHandleKey(Wm, Ord('y'), 0, Damage), 'редактор приймає зміну перед відкладеним F9');
  EditorCommand(Wm, EditorCmdBuild, Damage);
  EditorCommand(Wm, EditorCmdCancelBuild, Damage);
  EditorPump(Wm, Damage);
  Check((not EditorBuildIsBusy) and (EditorDiagnosticCount = 1),
    'скасування до старту прибирає запит після автозбереження');

  EditorCommand(Wm, EditorCmdBuild, Damage);
  EditorPump(Wm, Damage);
  Check(EditorBuildIsBusy, 'тривалий тестовий процес запущено');
  EditorCommand(Wm, EditorCmdCancelBuild, Damage);
  PumpUntilFinished(3000);
  Check(not EditorBuildIsBusy, 'скасування завершує процес без очікування компіляції');

  { Справжній FPC: відкрив, змінив, зібрав і запустив. }
  EditorHostSetCompilerPath('');
  { Ім'я файла - ASCII: FPC тлумачить шлях з argv як UTF-8 і перекодовує
    його для файлової системи, тому KOI8-U-ім'я він відкрити не може
    (перевірено: KOI8-U-ім'я дає Cannot open file, UTF-8 і ASCII - ok).
    Український вміст програми лишається KOI8-U. }
  HelloPath := IncludeTrailingPathDelimiter(Root) + 'hello.pas';
  EditorOpenMemory(Wm, HelloPath,
    'program Hello;'#10'begin'#10'  WriteLn(''раз'');'#10'  WriteLn(6 * 7);'#10'  Halt(3);'#10'end.', Damage);
  B := EditorBuffer;
  Check(EditSaveFile(HelloPath, B^) = '', 'програма збережена');
  Check(WmAppKeyCommand(Wm, ActiveApp(Wm), kF1 + 8, modCtrl) = EditorCmdRun - CmdAppBase,
    'Ctrl+F9 у редакторі це "Запустити"');
  EditorCommand(Wm, EditorCmdRun, Damage);
  PumpUntilIdle(60000);
  Check(EditorRunOutputCount = 2, 'вивід зібраної програми показано у вікні');
  Check((EditorRunOutputText(0) = 'раз') and (EditorRunOutputText(1) = '42'),
    'рядки виводу ті самі, що надрукувала програма');
  Check(not FileExists(ChangeFileExt(HelloPath, '.o')), 'тека джерела не засмічується');

  { Змінив і запустив знову: працює вже нова програма. }
  EditorOpenMemory(Wm, HelloPath,
    'program Hello;'#10'begin'#10'  WriteLn(''два'');'#10'end.', Damage);
  Check(EditSaveFile(HelloPath, EditorBuffer^) = '', 'зміну збережено');
  EditorCommand(Wm, EditorCmdRun, Damage);
  PumpUntilIdle(60000);
  Check((EditorRunOutputCount = 1) and (EditorRunOutputText(0) = 'два'), 'після зміни запущено нову версію');

  { Помилка в коді: нічого не запускається, є діагностика. }
  EditorOpenMemory(Wm, HelloPath, 'program Hello;'#10'begin'#10'  цеНеPascal'#10'end.', Damage);
  Check(EditSaveFile(HelloPath, EditorBuffer^) = '', 'зіпсований текст збережено');
  EditorCommand(Wm, EditorCmdRun, Damage);
  PumpUntilIdle(60000);
  Check((EditorDiagnosticCount > 0) and (not EditorRunIsBusy), 'з помилкою компіляції запуску нема');

  { Програму, що не завершується, можна зупинити. }
  EditorOpenMemory(Wm, HelloPath,
    'program Hello;'#10'begin'#10'  while True do ;'#10'end.', Damage);
  Check(EditSaveFile(HelloPath, EditorBuffer^) = '', 'безкінечний цикл збережено');
  EditorCommand(Wm, EditorCmdRun, Damage);
  StartedAt := GetTickCount64;
  while (not EditorRunIsBusy) and (GetTickCount64 - StartedAt < 60000) do
  begin
    EditorPump(Wm, Damage);
    Sleep(10);
  end;
  Check(EditorRunIsBusy, 'довга програма працює, цикл UI повертається');
  EditorCommand(Wm, EditorCmdCancelBuild, Damage);
  PumpUntilIdle(5000);
  Check(not EditorRunIsBusy, '"Зупинити" завершує програму');

  { Кісточка: той самий конвеєр, інший збирач. Підставний kistochka перевіряє
    прапорці й віддає діагностику у форматі FPC. }
  FakeKistochka := IncludeTrailingPathDelimiter(Root) + 'fake-kistochka.sh';
  WriteExecutable(FakeKistochka,
    '#!/bin/sh'#10 +
    'src=""; diag=no; out=no'#10 +
    'for arg in "$@"; do'#10 +
    '  case "$arg" in --diag) diag=yes;; -o) out=yes;; esac'#10 +
    '  src="$arg"'#10 +
    'done'#10 +
    'if [ $diag = yes ] && [ $out = yes ]; then'#10 +
    '  printf "%s\n" "${src}(3,4) Error: підставна помилка Кісточки"'#10 +
    'else'#10 +
    '  printf "%s\n" "${src}(1,1) Error: Кісточку запущено без --diag або -o"'#10 +
    'fi'#10 +
    'exit 1'#10);
  EditorHostSetKistochkaPath(FakeKistochka);
  EditorOpenMemory(Wm, HelloPath,
    'program Hello;'#10'begin'#10'  Halt(5);'#10'end.', Damage);
  Check(EditSaveFile(HelloPath, EditorBuffer^) = '', 'текст для Кісточки збережено');
  EditorCommand(Wm, EditorCmdBuildK, Damage);
  EditorPump(Wm, Damage);
  Check(EditorBuildIsBusy and EditorBuildUsesKistochka, 'збирання Кісточкою запущено, а не FPC');
  PumpUntilFinished(4000);
  Check(EditorDiagnosticCount = 1, 'діагностика Кісточки потрапила в спільну панель');
  EditorHostSetKistochkaPath('');
  DeleteFile(FakeKistochka);

  { Справжня Кісточка, якщо її збудовано в дереві: збирає й запускає. }
  if FileExists('tools/pascal/kistochka/kistochka') then
  begin
    EditorHostSetKistochkaPath(ExpandFileName('tools/pascal/kistochka/kistochka'));
    EditorOpenMemory(Wm, HelloPath,
      'program Hello;'#10'begin'#10'  Halt(5);'#10'end.', Damage);
    Check(EditSaveFile(HelloPath, EditorBuffer^) = '', 'програму для справжньої Кісточки збережено');
    EditorCommand(Wm, EditorCmdRunK, Damage);
    PumpUntilIdle(30000);
    WriteLn('Статус після запуску: ', EditorStatusText);
    Check((EditorDiagnosticCount = 0) and (not EditorRunIsBusy) and
      (Pos('5', EditorStatusText) > 0), 'справжня Кісточка зібрала й запустила програму');
    EditorOpenMemory(Wm, HelloPath,
      'program Hello;'#10'begin'#10'  X := 1;'#10'end.', Damage);
    Check(EditSaveFile(HelloPath, EditorBuffer^) = '', 'зіпсовану програму збережено');
    EditorCommand(Wm, EditorCmdBuildK, Damage);
    PumpUntilIdle(30000);
    Check(EditorDiagnosticCount = 1, 'помилку Кісточки показано діагностикою рядка');
    EditorHostSetKistochkaPath('');
  end;

  { Звичайне "Зібрати" знову вживає FPC. }
  EditorHostSetCompilerPath(SlowCompiler);
  EditorCommand(Wm, EditorCmdBuild, Damage);
  EditorPump(Wm, Damage);
  Check(EditorBuildIsBusy and (not EditorBuildUsesKistochka), 'звичайне "Зібрати" вживає FPC');
  EditorCommand(Wm, EditorCmdCancelBuild, Damage);
  PumpUntilFinished(3000);
  EditorHostSetCompilerPath('');

  { Зібрати саму Вишню з редактора: той самий F9, без жодних прапорців. }
  if FileExists('ui/src/vyshnia_m0.lpr') then
  begin
    Check(EditorRequestOpen(Wm, ExpandFileName('ui/src/vyshnia_m0.lpr'), Damage),
      'відкрито вихідний код Вишні');
    EditorPump(Wm, Damage);
    EditorCommand(Wm, EditorCmdBuild, Damage);
    PumpUntilIdle(240000);
    Check((not EditorBuildIsBusy) and (Pos('успіх', EditorStatusText) > 0),
      'Вишня збирається з власного редактора');
  end;

  DeleteFile(HelloPath);
  DeleteFile(SourcePath);
  DeleteFile(FakeCompiler);
  DeleteFile(SlowCompiler);
  RemoveDir(Root);
  WriteLn('Перевірок: ', Checks, ', провалів: ', Failed);
  if Failed > 0 then Halt(1);
end.
