{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Інтеграційний самотест FPC: процес не блокує UI, вивід парситься, процес скасовується. }
program vy_editor_build_selftest;

{$mode objfpc}{$H+}
{$codepage utf8}

uses
  Classes, SysUtils, BaseUnix,
  vy_region, vy_wm, vy_events, vy_cells, vy_editor, vy_editor_host, vy_editfile, vy_editbuf;

var
  Checks, Failed: LongInt;
  Wm: TWm;
  Damage: TRegion;
  Root, SourcePath, StandardSourcePath, FakeCompiler, SlowCompiler,
  CompilePathMarker, ArtifactMarker, ArtifactOutputDir,
  CompiledSourcePath: string;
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

function ContainsUtf8(const Text, Needle: UTF8String): Boolean;
var
  I, J: SizeInt;
  Matches: Boolean;
begin
  Result := False;
  if Needle = '' then Exit(True);
  if Length(Needle) > Length(Text) then Exit;
  for I := 1 to Length(Text) - Length(Needle) + 1 do
  begin
    Matches := True;
    for J := 1 to Length(Needle) do
      if Text[I + J - 1] <> Needle[J] then
      begin
        Matches := False;
        Break;
      end;
    if Matches then Exit(True);
  end;
end;

procedure WriteExecutable(const Path: string; const Body: UTF8String);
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
  CompilePathMarker := IncludeTrailingPathDelimiter(Root) + 'compiler-source.txt';
  ArtifactMarker := IncludeTrailingPathDelimiter(Root) + 'compiler-artifacts.txt';
  WriteExecutable(FakeCompiler,
    '#!/bin/sh'#10 +
    'src=""'#10 +
    ': > "' + ArtifactMarker + '"'#10 +
    'for arg in "$@"; do'#10 +
    '  case "$arg" in'#10 +
    '    -FU*) printf "FU=%s\n" "${arg#-FU}" >> "' + ArtifactMarker + '" ;;'#10 +
    '    -FE*) printf "FE=%s\n" "${arg#-FE}" >> "' + ArtifactMarker + '" ;;'#10 +
    '  esac'#10 +
    '  src="$arg"'#10 +
    'done'#10 +
    'printf "%s\n" "$src" > "' + CompilePathMarker + '"'#10 +
    'grep -q "^begin$" "$src" || exit 9'#10 +
    'identifier=$(grep -o "wsmua_[a-f0-9]*" "$src" | head -n 1)'#10 +
    'if [ -z "$identifier" ]; then exit 0; fi'#10 +
    'printf "%b\n" "${src}(6,7) Error: \321\210\321\202\321\203\321\207\320\275\320\260 \320\277\320\276\320\274\320\270\320\273\320\272\320\260 for $identifier"'#10 +
    'sleep 1'#10 +
    'exit 1'#10);
  WriteExecutable(SlowCompiler, '#!/bin/sh'#10'exec /bin/sleep 30'#10);

  WmInit(Wm, 640, 480);
  SetLength(Damage, 0);
  EditorHostBind;
  EditorHostSetCompilerPath(FakeCompiler);
  EditorOpenMemory(Wm, SourcePath,
    'program Demo;'#10 +
    '{$mode objfpc}{$H+}{$codepage utf8}'#10 +
    'змінні'#10 +
    '  значення: integer;'#10 +
    'початок'#10 +
    '  значення := 42;'#10 +
    'кінець.', Damage);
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
  if EditorDiagnosticCount > 0 then
    WriteLn('FPC-DIAGNOSTIC ', EditorDiagnosticText(0));
  Check((EditorDiagnosticCount = 1) and
    (ContainsUtf8(EditorDiagnosticText(0), 'штучна помилка')),
    'помилка надходить від підставного FPC, а не від підготовки проєкції');
  Check(ContainsUtf8(EditorDiagnosticText(0), 'значення') and
        not ContainsUtf8(EditorDiagnosticText(0), 'wsmua_'),
    'повідомлення FPC відновлює українське ім’я замість службового кодування');
  Check(not EditModified(B^), 'зміни збережено до запуску компілятора');

  WinIndex := ActiveTop(Wm);
  GridRows := Wm.Win[WinIndex].Grid^.Rows;
  DiagRow := GridRows - 6; { п'ятий рядок панелі діагностик починається тут }
  EditorMouseDown(Wm, Wm.Win[WinIndex].X + 4,
    Wm.Win[WinIndex].Y + TitleH + DiagRow * CellH + 1, Damage);
  Check((B^.Cursor.Line = 5) and (EditColumn(B^, B^.Cursor) = 2),
    'FPC byte-column всередині перекладеного імені повертається на ALGO-рядок і початок ідентифікатора');

  CompiledSourcePath := '';
  if FileExists(CompilePathMarker) then
  begin
    Marker := TStringList.Create;
    try
      Marker.LoadFromFile(CompilePathMarker);
      if Marker.Count > 0 then CompiledSourcePath := Trim(Marker[0]);
    finally
      Marker.Free;
    end;
  end;
  Check((CompiledSourcePath <> '') and (CompiledSourcePath <> SourcePath) and
    not FileExists(CompiledSourcePath),
    'FPC отримує тимчасову проєкцію, а тимчасові артефакти прибираються після збірки');

  { An ordinary FPC program must not be rejected by ALGO-only identifier rules. }
  StandardSourcePath := IncludeTrailingPathDelimiter(Root) + 'ordinary.pas';
  DeleteFile(CompilePathMarker);
  EditorOpenMemory(Wm, StandardSourcePath,
    'program Ordinary;'#10 +
    '{$codepage utf8}'#10 +
    '// український коментар; це не ALGO-код'#10 +
    'const Title = ''початок'';'#10 +
    'var ThisIdentifierIsLongerThanSixteenChars: Integer;'#10 +
    'begin'#10 +
    '  ThisIdentifierIsLongerThanSixteenChars := 1;'#10 +
    'end.', Damage);
  B := EditorBuffer;
  Check(EditSaveFile(StandardSourcePath, B^) = '',
    'звичайний Pascal із довгим ASCII-ідентифікатором збережений');
  EditorCommand(Wm, EditorCmdBuild, Damage);
  EditorPump(Wm, Damage);
  Check(EditorBuildIsBusy, 'звичайний Pascal передається FPC');
  PumpUntilFinished(4000);
  Check((not EditorBuildIsBusy) and (EditorDiagnosticCount = 0),
    'звичайний Pascal компілюється без помилок і без ALGO-проєкції');
  CompiledSourcePath := '';
  if FileExists(CompilePathMarker) then
  begin
    Marker := TStringList.Create;
    try
      Marker.LoadFromFile(CompilePathMarker);
      if Marker.Count > 0 then CompiledSourcePath := Trim(Marker[0]);
    finally
      Marker.Free;
    end;
  end;
  Check(CompiledSourcePath = StandardSourcePath,
    'звичайний Pascal компілюється напряму без ALGO 16-символьного обмеження');

  ArtifactOutputDir := '';
  if FileExists(ArtifactMarker) then
  begin
    Marker := TStringList.Create;
    try
      Marker.LoadFromFile(ArtifactMarker);
      if (Marker.Count = 2) and (Pos('FU=', Marker[0]) = 1) and
         (Pos('FE=', Marker[1]) = 1) then
      begin
        if Copy(Marker[0], 4, MaxInt) = Copy(Marker[1], 4, MaxInt) then
          ArtifactOutputDir := Copy(Marker[0], 4, MaxInt);
      end;
    finally
      Marker.Free;
    end;
  end;
  Check((ArtifactOutputDir <> '') and not DirectoryExists(ArtifactOutputDir),
    'звичайний Pascal отримує окремі -FU/-FE теки, які прибираються після FPC');

  EditorHostSetCompilerPath(SlowCompiler);
  Check(EditorHandleKey(Wm, Ord('y'), 0, Damage), 'редактор приймає зміну перед відкладеним F9');
  EditorCommand(Wm, EditorCmdBuild, Damage);
  EditorCommand(Wm, EditorCmdCancelBuild, Damage);
  EditorPump(Wm, Damage);
  Check((not EditorBuildIsBusy) and (EditorDiagnosticCount = 0),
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
  DeleteFile(CompilePathMarker);
  DeleteFile(ArtifactMarker);
  RemoveDir(Root);
  WriteLn('Перевірок: ', Checks, ', провалів: ', Failed);
  if Failed > 0 then Halt(1);
end.
