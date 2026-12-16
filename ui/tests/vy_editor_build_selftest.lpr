{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Інтеграційний самотест FPC: процес не блокує UI, вивід парситься, процес скасовується. }
program vy_editor_build_selftest;

{$mode objfpc}{$H+}
{$codepage utf8}

uses
  Classes, SysUtils, BaseUnix,
  vy_region, vy_wm, vy_events, vy_cells, vy_editor, vy_editor_host, vy_editfile, vy_editbuf,
  vy_fpc_diag;

var
  Checks, Failed: LongInt;
  Wm: TWm;
  Damage: TRegion;
  Root, SourcePath, FakeCompiler, SlowCompiler, HelloPath: string;
  AlgoPath, AlgoCompiler, AlgoSuccessCompiler, CompilePathMarker, OutputPathMarker: string;
  GeneratedPath, GeneratedOutputPath: string;
  AlgoSource: string;
  AlgoDiagnostic: TFpcDiagnostic;
  Marker: TStringList;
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
  try
    if Body <> '' then F.WriteBuffer(Body[1], Length(Body));
  finally
    F.Free;
  end;
  if fpChmod(PChar(Path), &755) <> 0 then
    raise Exception.Create('не вдалося зробити тестовий компілятор виконуваним');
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
  Checks := 0;
  Failed := 0;
  Root := IncludeTrailingPathDelimiter(GetTempDir(False)) +
    'wsm-editor-build-' + IntToStr(GetTickCount64);
  if not ForceDirectories(Root) then
    raise Exception.Create('не вдалося створити тимчасову теку');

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
  AlgoPath := IncludeTrailingPathDelimiter(Root) + 'Українська програма.algo';
  AlgoCompiler := IncludeTrailingPathDelimiter(Root) + 'fake-algo-fpc.sh';
  AlgoSuccessCompiler := IncludeTrailingPathDelimiter(Root) + 'fake-algo-success-fpc.sh';
  CompilePathMarker := IncludeTrailingPathDelimiter(Root) + 'algo-source.txt';
  OutputPathMarker := IncludeTrailingPathDelimiter(Root) + 'algo-output.txt';
  WriteExecutable(AlgoCompiler,
    '#!/bin/sh'#10 +
    'src=""'#10 +
    'output=""'#10 +
    'for arg in "$@"; do'#10 +
    '  case "$arg" in -o*) output="${arg#-o}" ;; esac'#10 +
    '  src="$arg"'#10 +
    'done'#10 +
    'test -f "$src" || exit 31'#10 +
    'grep -q "^program " "$src" || exit 32'#10 +
    'grep -q "^begin$" "$src" || exit 33'#10 +
    'id=$(grep -o "wsmua_[a-f0-9]*" "$src" | tail -n 1)'#10 +
    '[ -n "$id" ] || exit 34'#10 +
    'printf "%s\n" "$src" > "' + CompilePathMarker + '"'#10 +
    'printf "%s\n" "$output" > "' + OutputPathMarker + '"'#10 +
    'sleep 1'#10 +
    'printf "%s\n" "${src}(5,3) Error: projected failure $id"'#10 +
    'exit 1'#10);
  WriteExecutable(AlgoSuccessCompiler,
    '#!/bin/sh'#10 +
    'src=""'#10 +
    'output=""'#10 +
    'for arg in "$@"; do'#10 +
    '  case "$arg" in -o*) output="${arg#-o}" ;; esac'#10 +
    '  src="$arg"'#10 +
    'done'#10 +
    'test -f "$src" || exit 31'#10 +
    '[ -n "$output" ] || exit 35'#10 +
    'cat > "$output" <<''SCRIPT'''#10 +
    '#!/bin/sh'#10 +
    'printf "ALGO-OK\n"'#10 +
    'SCRIPT'#10 +
    'chmod +x "$output"'#10 +
    'exit 0'#10);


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

  { Ukrainian ALGO is projected by the canonical module and sent to FPC asynchronously. }
  AlgoSource :=
    '{$codepage utf8}'#10 +
    'програма Демка;'#10 +
    'змінні Значення: LongInt;'#10 +
    'початок'#10 +
    '  Значення := 1;'#10 +
    'кінець.';
  Check(EditorSupportsPath(AlgoPath), '.algo is an editor-supported source file');
  EditorOpenMemory(Wm, AlgoPath, AlgoSource, Damage);
  B := EditorBuffer;
  Check(EditSaveFile(AlgoPath, B^) = '', 'українське ALGO-джерело збережене');
  EditorHostSetCompilerPath(AlgoCompiler);
  EditorCommand(Wm, EditorCmdBuild, Damage);
  EditorPump(Wm, Damage);
  Check(EditorBuildIsBusy, 'F9 запускає асинхронну ALGO-проєкцію через глобальну дію редактора');
  PumpUntilFinished(4000);
  Check(not EditorBuildIsBusy, 'підставний FPC завершує ALGO-збирання');
  Check(EditorDiagnosticCount = 1, 'FPC-діагностика з проєкції з’являється у спільній панелі');
  Check(EditorDiagnosticAt(0, AlgoDiagnostic) and
        (AlgoDiagnostic.FileName = AlgoPath) and
        (AlgoDiagnostic.Line = 5) and (AlgoDiagnostic.Column = 3),
    'діагностика повертається до оригінального UTF-8 шляху, рядка й колонки');
  Check((Pos('Значення', AlgoDiagnostic.MessageText) > 0) and
        (Pos('wsmua_', AlgoDiagnostic.MessageText) = 0),
    'службове ім’я проєкції відновлюється до українського ідентифікатора');

  GeneratedPath := '';
  GeneratedOutputPath := '';
  Marker := TStringList.Create;
  try
    Marker.LoadFromFile(CompilePathMarker);
    if Marker.Count > 0 then GeneratedPath := Trim(Marker[0]);
    Marker.LoadFromFile(OutputPathMarker);
    if Marker.Count > 0 then GeneratedOutputPath := Trim(Marker[0]);
  finally
    Marker.Free;
  end;
  Check((GeneratedPath <> '') and (GeneratedPath <> AlgoPath) and
        (not FileExists(GeneratedPath)),
    'тимчасовий Pascal-файл видаляється після завершення FPC');
  Check((GeneratedOutputPath <> '') and (GeneratedOutputPath <> AlgoPath),
    'виконуваний файл отримує окремий шлях, не перезаписує .algo');

  WinIndex := ActiveTop(Wm);
  GridRows := Wm.Win[WinIndex].Grid^.Rows;
  DiagRow := GridRows - 6;
  EditorMouseDown(Wm, Wm.Win[WinIndex].X + 4,
    Wm.Win[WinIndex].Y + TitleH + DiagRow * CellH + 1, Damage);
  Check((B^.Cursor.Line = 4) and (EditColumn(B^, B^.Cursor) = 2),
    'клік по українській діагностиці веде на початковий рядок і символ');

  { Ctrl+F9 uses the exact same projection and the existing host run pipeline. }
  EditorHostSetCompilerPath(AlgoSuccessCompiler);
  EditorCommand(Wm, EditorCmdRun, Damage);
  PumpUntilIdle(4000);
  Check((not EditorBuildIsBusy) and (not EditorRunIsBusy),
    'Ctrl+F9 збирає та запускає українську програму без блокування UI');
  Check((EditorRunOutputCount = 1) and
        (EditorRunOutputText(0) = 'ALGO-OK'),
    'результат зібраної української програми повертається у спільну панель виводу');
  DeleteFile(GeneratedOutputPath);
  if GeneratedOutputPath <> '' then
    RemoveDir(ExtractFileDir(GeneratedOutputPath));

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
  HelloPath := IncludeTrailingPathDelimiter(Root) + 'вітання.pas';
  EditorOpenMemory(Wm, HelloPath,
    'program Hello;'#10'begin'#10'  WriteLn(''раз'');'#10'  WriteLn(6 * 7);'#10'  Halt(3);'#10'end.', Damage);
  B := EditorBuffer;
  Check(EditSaveFile(HelloPath, B^) = '', 'програма збережена');
  Check(WmAppKeyCommand(Wm, ActiveApp(Wm), kF1 + 8, modCtrl) = EditorCmdRun - CmdAppBase,
    'Ctrl+F9 у редакторі це «Запустити»');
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
  Check(not EditorRunIsBusy, '«Зупинити» завершує програму');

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
  DeleteFile(AlgoCompiler);
  DeleteFile(AlgoSuccessCompiler);
  DeleteFile(AlgoPath);
  DeleteFile(CompilePathMarker);
  DeleteFile(OutputPathMarker);
  RemoveDir(Root);
  WriteLn('Перевірок: ', Checks, ', провалів: ', Failed);
  if Failed > 0 then Halt(1);
end.
