{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Інтеграційний самотест FPC: процес не блокує UI, вивід парситься, процес скасовується. }
program vy_editor_build_selftest;

{$mode objfpc}{$H+}

uses
  Classes, SysUtils, BaseUnix,
  vy_region, vy_wm, vy_events, vy_cells, vy_editor, vy_editor_host, vy_editfile, vy_editbuf;

var
  Checks, Failed: LongInt;
  Wm: TWm;
  Damage: TRegion;
  Root, SourcePath, FakeCompiler, SlowCompiler: string;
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
    'grep -q "^program Demo;" "$src" || exit 7'#10 +
    'grep -q "^var wsmua_" "$src" || exit 8'#10 +
    'printf "%s\n" "${src}(2,10) Error: штучна помилка"'#10 +
    'sleep 1'#10 +
    'exit 1'#10);
  WriteExecutable(SlowCompiler, '#!/bin/sh'#10'exec /bin/sleep 30'#10);

  WmInit(Wm, 640, 480);
  SetLength(Damage, 0);
  EditorHostBind;
  EditorHostSetCompilerPath(FakeCompiler);
  EditorOpenMemory(Wm, SourcePath,
    'програма Demo;'#10'змінні Значення: Integer;'#10'початок'#10+
    '  Значення := 42;'#10'кінець.', Damage);
  B := EditorBuffer;
  Check(B <> nil, 'буфер редактора доступний');
  Check(EditSaveFile(SourcePath, B^) = '', 'вихідний Pascal-файл збережений');
  EditMoveTo(B^, EditPosAtColumn(B^, EditLineCount(B^) - 1, 100), False);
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
  Check((B^.Cursor.Line = 1) and (EditColumn(B^, B^.Cursor) = 7),
    'діагностика FPC повертається до українського рядка та стовпця');
  Check(Pos('програма', EditGetText(B^)) > 0,
    'редактор зберігає початкову українську проєкцію');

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

  EditorHostSetCompilerPath('');
  DeleteFile(SourcePath);
  DeleteFile(FakeCompiler);
  DeleteFile(SlowCompiler);
  RemoveDir(Root);
  WriteLn('Перевірок: ', Checks, ', провалів: ', Failed);
  if Failed > 0 then Halt(1);
end.
