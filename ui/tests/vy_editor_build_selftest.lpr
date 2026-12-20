{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ ╤нтеграц╕йний самотест FPC: процес не блоку╓ UI, вив╕д парситься, процес скасову╓ться. }
program vy_editor_build_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  Classes, SysUtils, BaseUnix,
  vy_region, vy_wm, vy_events, vy_cells, vy_editor, vy_editor_host, vy_editfile, vy_editbuf;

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
  try
    if Body <> '' then F.WriteBuffer(Body[1], Length(Body));
  finally
    F.Free;
  end;
  if fpChmod(PChar(Path), &755) <> 0 then
    raise Exception.Create('не вдалося зробити тестовий комп╕лятор виконуваним');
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
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Checks := 0;
  Failed := 0;
  Root := IncludeTrailingPathDelimiter(GetTempDir(False)) +
    'wsm-editor-build-' + IntToStr(GetTickCount64);
  if not ForceDirectories(Root) then
    raise Exception.Create('не вдалося створити тимчасову теку');

  SourcePath := IncludeTrailingPathDelimiter(Root) + 'Програма з проб╕лом.pas';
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
  Check(EditSaveFile(SourcePath, B^) = '', 'вих╕дний Pascal-файл збережений');
  Check(EditorHandleKey(Wm, Ord('x'), 0, Damage), 'редактор прийма╓ зм╕ну перед збиранням');
  Check(EditModified(B^), 'перед збиранням ╓ незбережена зм╕на');

  EditorCommand(Wm, EditorCmdBuild, Damage);
  EditorPump(Wm, Damage);
  Check(EditorBuildIsBusy, 'FPC запуска╓ться асинхронно, цикл UI поверта╓ться');
  PumpUntilFinished(4000);
  Check(not EditorBuildIsBusy, 'п╕дставний комп╕лятор завершу╓ться без блокування UI');
  Check(EditorDiagnosticCount = 1, 'stdout/stderr FPC перетворено на д╕агностику');
  Check(not EditModified(B^), 'зм╕ни збережено до запуску комп╕лятора');

  WinIndex := ActiveTop(Wm);
  GridRows := Wm.Win[WinIndex].Grid^.Rows;
  DiagRow := GridRows - 6; { п'ятий рядок панел╕ д╕агностик почина╓ться тут }
  EditorMouseDown(Wm, Wm.Win[WinIndex].X + 4,
    Wm.Win[WinIndex].Y + TitleH + DiagRow * CellH + 1, Damage);
  Check((B^.Cursor.Line = 4) and (EditColumn(B^, B^.Cursor) = 6),
    'кл╕к по пов╕домленню веде на рядок 5, стовпець 7');

  EditorHostSetCompilerPath(SlowCompiler);
  Check(EditorHandleKey(Wm, Ord('y'), 0, Damage), 'редактор прийма╓ зм╕ну перед в╕дкладеним F9');
  EditorCommand(Wm, EditorCmdBuild, Damage);
  EditorCommand(Wm, EditorCmdCancelBuild, Damage);
  EditorPump(Wm, Damage);
  Check((not EditorBuildIsBusy) and (EditorDiagnosticCount = 1),
    'скасування до старту прибира╓ запит п╕сля автозбереження');

  EditorCommand(Wm, EditorCmdBuild, Damage);
  EditorPump(Wm, Damage);
  Check(EditorBuildIsBusy, 'тривалий тестовий процес запущено');
  EditorCommand(Wm, EditorCmdCancelBuild, Damage);
  PumpUntilFinished(3000);
  Check(not EditorBuildIsBusy, 'скасування завершу╓ процес без оч╕кування комп╕ляц╕╖');

  { Справжн╕й FPC: в╕дкрив, зм╕нив, з╕брав ╕ запустив. }
  EditorHostSetCompilerPath('');
  { ╤м'я файла - ASCII: FPC тлумачить шлях з argv як UTF-8 ╕ перекодову╓
    його для файлово╖ системи, тому KOI8-U-╕м'я в╕н в╕дкрити не може
    (перев╕рено: KOI8-U-╕м'я да╓ Cannot open file, UTF-8 ╕ ASCII - ok).
    Укра╖нський вм╕ст програми лиша╓ться KOI8-U. }
  HelloPath := IncludeTrailingPathDelimiter(Root) + 'hello.pas';
  EditorOpenMemory(Wm, HelloPath,
    'program Hello;'#10'begin'#10'  WriteLn(''раз'');'#10'  WriteLn(6 * 7);'#10'  Halt(3);'#10'end.', Damage);
  B := EditorBuffer;
  Check(EditSaveFile(HelloPath, B^) = '', 'програма збережена');
  Check(WmAppKeyCommand(Wm, ActiveApp(Wm), kF1 + 8, modCtrl) = EditorCmdRun - CmdAppBase,
    'Ctrl+F9 у редактор╕ це "Запустити"');
  EditorCommand(Wm, EditorCmdRun, Damage);
  PumpUntilIdle(60000);
  Check(EditorRunOutputCount = 2, 'вив╕д з╕брано╖ програми показано у в╕кн╕');
  Check((EditorRunOutputText(0) = 'раз') and (EditorRunOutputText(1) = '42'),
    'рядки виводу т╕ сам╕, що надрукувала програма');
  Check(not FileExists(ChangeFileExt(HelloPath, '.o')), 'тека джерела не засм╕чу╓ться');

  { Зм╕нив ╕ запустив знову: працю╓ вже нова програма. }
  EditorOpenMemory(Wm, HelloPath,
    'program Hello;'#10'begin'#10'  WriteLn(''два'');'#10'end.', Damage);
  Check(EditSaveFile(HelloPath, EditorBuffer^) = '', 'зм╕ну збережено');
  EditorCommand(Wm, EditorCmdRun, Damage);
  PumpUntilIdle(60000);
  Check((EditorRunOutputCount = 1) and (EditorRunOutputText(0) = 'два'), 'п╕сля зм╕ни запущено нову верс╕ю');

  { Помилка в код╕: н╕чого не запуска╓ться, ╓ д╕агностика. }
  EditorOpenMemory(Wm, HelloPath, 'program Hello;'#10'begin'#10'  цеНеPascal'#10'end.', Damage);
  Check(EditSaveFile(HelloPath, EditorBuffer^) = '', 'з╕псований текст збережено');
  EditorCommand(Wm, EditorCmdRun, Damage);
  PumpUntilIdle(60000);
  Check((EditorDiagnosticCount > 0) and (not EditorRunIsBusy), 'з помилкою комп╕ляц╕╖ запуску нема');

  { Програму, що не завершу╓ться, можна зупинити. }
  EditorOpenMemory(Wm, HelloPath,
    'program Hello;'#10'begin'#10'  while True do ;'#10'end.', Damage);
  Check(EditSaveFile(HelloPath, EditorBuffer^) = '', 'безк╕нечний цикл збережено');
  EditorCommand(Wm, EditorCmdRun, Damage);
  StartedAt := GetTickCount64;
  while (not EditorRunIsBusy) and (GetTickCount64 - StartedAt < 60000) do
  begin
    EditorPump(Wm, Damage);
    Sleep(10);
  end;
  Check(EditorRunIsBusy, 'довга програма працю╓, цикл UI поверта╓ться');
  EditorCommand(Wm, EditorCmdCancelBuild, Damage);
  PumpUntilIdle(5000);
  Check(not EditorRunIsBusy, '"Зупинити" завершу╓ програму');

  { К╕сточка: той самий конве╓р, ╕нший збирач. П╕дставний kistochka перев╕ря╓
    прапорц╕ й в╕дда╓ д╕агностику у формат╕ FPC. }
  FakeKistochka := IncludeTrailingPathDelimiter(Root) + 'fake-kistochka.sh';
  WriteExecutable(FakeKistochka,
    '#!/bin/sh'#10 +
    'src=""; diag=no; out=no'#10 +
    'for arg in "$@"; do'#10 +
    '  case "$arg" in --diag) diag=yes;; -o) out=yes;; esac'#10 +
    '  src="$arg"'#10 +
    'done'#10 +
    'if [ $diag = yes ] && [ $out = yes ]; then'#10 +
    '  printf "%s\n" "${src}(3,4) Error: п╕дставна помилка К╕сточки"'#10 +
    'else'#10 +
    '  printf "%s\n" "${src}(1,1) Error: К╕сточку запущено без --diag або -o"'#10 +
    'fi'#10 +
    'exit 1'#10);
  EditorHostSetKistochkaPath(FakeKistochka);
  EditorOpenMemory(Wm, HelloPath,
    'program Hello;'#10'begin'#10'  Halt(5);'#10'end.', Damage);
  Check(EditSaveFile(HelloPath, EditorBuffer^) = '', 'текст для К╕сточки збережено');
  EditorCommand(Wm, EditorCmdBuildK, Damage);
  EditorPump(Wm, Damage);
  Check(EditorBuildIsBusy and EditorBuildUsesKistochka, 'збирання К╕сточкою запущено, а не FPC');
  PumpUntilFinished(4000);
  Check(EditorDiagnosticCount = 1, 'д╕агностика К╕сточки потрапила в сп╕льну панель');
  EditorHostSetKistochkaPath('');
  DeleteFile(FakeKistochka);

  { Справжня К╕сточка, якщо ╖╖ збудовано в дерев╕: збира╓ й запуска╓. }
  if FileExists('tools/pascal/kistochka/kistochka') then
  begin
    EditorHostSetKistochkaPath(ExpandFileName('tools/pascal/kistochka/kistochka'));
    EditorOpenMemory(Wm, HelloPath,
      'program Hello;'#10'begin'#10'  Halt(5);'#10'end.', Damage);
    Check(EditSaveFile(HelloPath, EditorBuffer^) = '', 'програму для справжньо╖ К╕сточки збережено');
    EditorCommand(Wm, EditorCmdRunK, Damage);
    PumpUntilIdle(30000);
    WriteLn('Статус п╕сля запуску: ', EditorStatusText);
    Check((EditorDiagnosticCount = 0) and (not EditorRunIsBusy) and
      (Pos('5', EditorStatusText) > 0), 'справжня К╕сточка з╕брала й запустила програму');
    EditorOpenMemory(Wm, HelloPath,
      'program Hello;'#10'begin'#10'  X := 1;'#10'end.', Damage);
    Check(EditSaveFile(HelloPath, EditorBuffer^) = '', 'з╕псовану програму збережено');
    EditorCommand(Wm, EditorCmdBuildK, Damage);
    PumpUntilIdle(30000);
    Check(EditorDiagnosticCount = 1, 'помилку К╕сточки показано д╕агностикою рядка');
    EditorHostSetKistochkaPath('');
  end;

  { Звичайне "З╕брати" знову вжива╓ FPC. }
  EditorHostSetCompilerPath(SlowCompiler);
  EditorCommand(Wm, EditorCmdBuild, Damage);
  EditorPump(Wm, Damage);
  Check(EditorBuildIsBusy and (not EditorBuildUsesKistochka), 'звичайне "З╕брати" вжива╓ FPC');
  EditorCommand(Wm, EditorCmdCancelBuild, Damage);
  PumpUntilFinished(3000);
  EditorHostSetCompilerPath('');

  { З╕брати саму Вишню з редактора: той самий F9, без жодних прапорц╕в. }
  if FileExists('ui/src/vyshnia_m0.lpr') then
  begin
    Check(EditorRequestOpen(Wm, ExpandFileName('ui/src/vyshnia_m0.lpr'), Damage),
      'в╕дкрито вих╕дний код Вишн╕');
    EditorPump(Wm, Damage);
    EditorCommand(Wm, EditorCmdBuild, Damage);
    PumpUntilIdle(240000);
    Check((not EditorBuildIsBusy) and (Pos('усп╕х', EditorStatusText) > 0),
      'Вишня збира╓ться з власного редактора');
  end;

  DeleteFile(HelloPath);
  DeleteFile(SourcePath);
  DeleteFile(FakeCompiler);
  DeleteFile(SlowCompiler);
  RemoveDir(Root);
  WriteLn('Перев╕рок: ', Checks, ', провал╕в: ', Failed);
  if Failed > 0 then Halt(1);
end.
