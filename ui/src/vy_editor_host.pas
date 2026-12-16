{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Host-only I/O bridge for the Pascal editor.
  The editor core queues file and build requests; this adapter owns the host
  filesystem and the external FPC process. It is never imported by the kernel.
}
unit vy_editor_host;

{$mode objfpc}{$H+}

interface

procedure EditorHostBind;
procedure EditorHostSetCompilerPath(const Path: string);

implementation

uses
  Classes, Process, SysUtils,
  vy_editor, vy_editfile, vy_wm, vy_region, vy_fpc_diag, wsm_pascal_ua;

var
  BuildProcess: TProcess = nil;
  BuildLineBuffer: string = '';
  BuildWasCancelled: Boolean = False;
  CompilerOverride: string = '';
  ProjectionDirectory: string = '';
  ProjectionGeneratedPath: string = '';
  ProjectionOriginalPath: string = '';
  ProjectionDisplayPath: string = '';
  ProjectionOriginal: RawByteString = '';
  ProjectionGenerated: RawByteString = '';
  ProjectionPositions: TProjectionMap;
  ProjectionIdentifiers: TIdentifierMap;
  RunProcess: TProcess = nil;
  RunLineBuffer: string = '';
  RunWasStopped: Boolean = False;

{ Окрема тека для зібраного: джерела не засмічуються об'єктними файлами. }
function BuildOutputDir(const SourcePath: string): string;
var
  I: LongInt;
  H: LongWord;
begin
  H := 2166136261;
  for I := 1 to Length(SourcePath) do
    H := LongWord((QWord(H xor Ord(SourcePath[I])) * 16777619) and $FFFFFFFF);
  Result := IncludeTrailingPathDelimiter(GetTempDir(False)) + 'vyshnia-build-' +
    LowerCase(IntToHex(Int64(H), 8));
end;

function BuiltProgramPath(const SourcePath: string): string;
begin
  Result := IncludeTrailingPathDelimiter(BuildOutputDir(SourcePath)) +
    ChangeFileExt(ExtractFileName(SourcePath), '');
  {$IFDEF WINDOWS}
  Result := Result + '.exe';
  {$ENDIF}
end;

procedure EditorHostSetCompilerPath(const Path: string);
begin
  CompilerOverride := Path;
end;

function SearchPathFor(const ProgramName: string): string;
var
  Paths, Part, Candidate: string;
  StartAt, P: LongInt;
begin
  Result := '';
  Paths := GetEnvironmentVariable('PATH');
  StartAt := 1;
  while StartAt <= Length(Paths) + 1 do
  begin
    P := StartAt;
    while (P <= Length(Paths)) and (Paths[P] <> PathSeparator) do Inc(P);
    Part := Copy(Paths, StartAt, P - StartAt);
    if Part = '' then Part := GetCurrentDir;
    Candidate := IncludeTrailingPathDelimiter(Part) + ProgramName;
    if FileExists(Candidate) then Exit(Candidate);
    {$IFDEF WINDOWS}
    if ExtractFileExt(ProgramName) = '' then
    begin
      Candidate := Candidate + '.exe';
      if FileExists(Candidate) then Exit(Candidate);
    end;
    {$ENDIF}
    StartAt := P + 1;
  end;
end;

function FindFpc: string;
var
  Candidate: string;
begin
  Candidate := CompilerOverride;
  if Candidate = '' then Candidate := GetEnvironmentVariable('WSM_FPC');
  if Candidate <> '' then
  begin
    if ExtractFilePath(Candidate) <> '' then
    begin
      if FileExists(Candidate) then Exit(ExpandFileName(Candidate));
    end
    else
    begin
      Result := SearchPathFor(Candidate);
      if Result <> '' then Exit;
    end;
  end;
  Result := SearchPathFor('fpc');
end;

function IsAlgoSource(const Path: string): Boolean;
begin
  Result := CompareText(ExtractFileExt(Path), '.algo') = 0;
end;

procedure ClearProjection;
begin
  if (ProjectionGeneratedPath <> '') and FileExists(ProjectionGeneratedPath) then
    DeleteFile(ProjectionGeneratedPath);
  if ProjectionDirectory <> '' then
    RemoveDir(ProjectionDirectory);
  ProjectionDirectory := '';
  ProjectionGeneratedPath := '';
  ProjectionOriginalPath := '';
  ProjectionDisplayPath := '';
  ProjectionOriginal := '';
  ProjectionGenerated := '';
  SetLength(ProjectionPositions, 0);
  SetLength(ProjectionIdentifiers, 0);
end;

procedure ReadSourceBytes(const Path: string; out Data: RawByteString;
  out ErrorText: string);
var
  Stream: TFileStream;
begin
  Data := '';
  ErrorText := '';
  try
    Stream := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
    try
      if Stream.Size > EditFileMax then
      begin
        ErrorText := 'файл завеликий для проєкції (межа 1 MiB)';
        Exit;
      end;
      SetLength(Data, Stream.Size);
      if Stream.Size > 0 then
        Stream.ReadBuffer(Data[1], Stream.Size);
    finally
      Stream.Free;
    end;
  except
    on E: Exception do
      ErrorText := 'не вдалося прочитати ALGO-файл: ' + E.Message;
  end;
end;

procedure SourceByteOffsetToPosition(const Source: RawByteString;
  Offset: SizeInt; out Line, Column: LongInt);
var
  I: SizeInt;
  B: Byte;
begin
  Line := 1;
  Column := 1;
  if Offset < 1 then Exit;
  if Offset > Length(Source) + 1 then
    Offset := Length(Source) + 1;
  I := 1;
  while I < Offset do
  begin
    B := Ord(Source[I]);
    if B = 13 then
    begin
      if (I + 1 < Offset) and (I < Length(Source)) and
         (Ord(Source[I + 1]) = 10) then
        Inc(I);
      Inc(Line);
      Column := 1;
    end
    else if B = 10 then
    begin
      Inc(Line);
      Column := 1;
    end
    else if (B and $C0) <> $80 then
      Inc(Column);
    Inc(I);
  end;
end;

function PrepareAlgoSource(const SourcePath: string;
  out CompilerSourcePath, ErrorText: string;
  out ErrorOffset: SizeInt): Boolean;
var
  TempBase: string;
  Stream: TFileStream;
  ProjectionError: RawByteString;
begin
  Result := False;
  CompilerSourcePath := '';
  ErrorText := '';
  ErrorOffset := 0;
  ClearProjection;
  ProjectionOriginalPath := SourcePath;
  ReadSourceBytes(SourcePath, ProjectionOriginal, ErrorText);
  if ErrorText <> '' then Exit;

  if not ProjectPascalUA(ProjectionOriginal, ProjectionGenerated,
      ProjectionPositions, ProjectionIdentifiers, ErrorOffset,
      ProjectionError) then
  begin
    ErrorText := string(ProjectionError);
    Exit;
  end;

  try
    TempBase := GetTempFileName(GetTempDir(False), 'wsmua');
    if TempBase = '' then
    begin
      ErrorText := 'не вдалося створити тимчасову теку проєкції';
      Exit;
    end;
    if FileExists(TempBase) and not DeleteFile(TempBase) then
    begin
      ErrorText := 'не вдалося звільнити ім’я тимчасової теки проєкції';
      Exit;
    end;
    if not CreateDir(TempBase) then
    begin
      ErrorText := 'не вдалося підготувати тимчасову теку проєкції';
      Exit;
    end;
    ProjectionDirectory := TempBase;
    ProjectionGeneratedPath :=
      IncludeTrailingPathDelimiter(ProjectionDirectory) + 'source.pas';
    Stream := TFileStream.Create(ProjectionGeneratedPath, fmCreate);
    try
      if Length(ProjectionGenerated) > 0 then
        Stream.WriteBuffer(ProjectionGenerated[1], Length(ProjectionGenerated));
    finally
      Stream.Free;
    end;
    CompilerSourcePath := ProjectionGeneratedPath;
    Result := True;
  except
    on E: Exception do
      ErrorText := 'не вдалося записати проєкцію ALGO: ' + E.Message;
  end;
end;

function IsIdentifierByte(C: Char): Boolean;
begin
  Result := (C in ['a'..'z', 'A'..'Z', '0'..'9', '_']);
end;

function RestoreProjectedNames(const Text: string): string;
var
  I, P, SearchAt, AfterPos: LongInt;
  Encoded, Original, Remaining: string;
begin
  Result := Text;
  for I := 0 to High(ProjectionIdentifiers) do
  begin
    Encoded := string(ProjectionIdentifiers[I].GeneratedName);
    Original := string(ProjectionIdentifiers[I].SourceName);
    if (Encoded = '') or (Original = '') then Continue;
    SearchAt := 1;
    Remaining := Copy(Result, SearchAt, Length(Result));
    P := Pos(Encoded, Remaining);
    while P > 0 do
    begin
      P := P + SearchAt - 1;
      AfterPos := P + Length(Encoded);
      if ((P = 1) or not IsIdentifierByte(Result[P - 1])) and
         ((AfterPos > Length(Result)) or not IsIdentifierByte(Result[AfterPos])) then
      begin
        Delete(Result, P, Length(Encoded));
        Insert(Original, Result, P);
        SearchAt := P + Length(Original);
      end
      else
        SearchAt := P + 1;
      if SearchAt > Length(Result) then
        Break;
      Remaining := Copy(Result, SearchAt, Length(Result));
      P := Pos(Encoded, Remaining);
    end;
  end;
end;

function DiagnosticKindText(Kind: TFpcDiagKind): string;
begin
  case Kind of
    fdkError: Result := 'Error';
    fdkFatal: Result := 'Fatal';
    fdkWarning: Result := 'Warning';
    fdkNote: Result := 'Note';
    fdkHint: Result := 'Hint';
  end;
end;

procedure OutputBuildLine(const Line: string; var Wm: TWm;
  var Damage: TRegion);
var
  Diagnostic: TFpcDiagnostic;
  SourceOffset: SizeInt;
  SourceLine, SourceColumn, Column: LongInt;
  IsProjectedFile: Boolean;
  MappedLine: string;
begin
  if (ProjectionGeneratedPath <> '') and
     FpcDiagnosticParseLine(Line, Diagnostic) and (Diagnostic.Line > 0) then
  begin
    IsProjectedFile :=
      (CompareText(ExpandFileName(Diagnostic.FileName),
        ExpandFileName(ProjectionGeneratedPath)) = 0) or
      (CompareText(ExtractFileName(Diagnostic.FileName),
        ExtractFileName(ProjectionGeneratedPath)) = 0);
    if IsProjectedFile then
    begin
      Column := Diagnostic.Column;
      if Column < 1 then Column := 1;
      SourceOffset := SourceOffsetForGeneratedLineColumn(
        ProjectionGenerated, ProjectionPositions, Diagnostic.Line,
        Column, Length(ProjectionOriginal));
      if SourceOffset > 0 then
      begin
        SourceByteOffsetToPosition(ProjectionOriginal, SourceOffset,
          SourceLine, SourceColumn);
        if ProjectionDisplayPath <> '' then
          MappedLine := ProjectionDisplayPath + '('
        else
          MappedLine := ProjectionOriginalPath + '(';
        MappedLine := MappedLine + IntToStr(SourceLine) + ',' +
          IntToStr(SourceColumn) + ') ' +
          DiagnosticKindText(Diagnostic.Kind) + ': ' +
          RestoreProjectedNames(Diagnostic.MessageText);
        EditorBuildOutputLine(MappedLine, Wm, Damage);
        Exit;
      end;
    end;
  end;
  EditorBuildOutputLine(Line, Wm, Damage);
end;

procedure FlushBuildLine(var Wm: TWm; var Damage: TRegion; var LinesProcessed: LongInt);
var
  Line: string;
  P: LongInt;
begin
  while (LinesProcessed < 8) and (Pos(#10, BuildLineBuffer) > 0) do
  begin
    P := Pos(#10, BuildLineBuffer);
    Line := Copy(BuildLineBuffer, 1, P - 1);
    Delete(BuildLineBuffer, 1, P);
    if (Length(Line) > 0) and (Line[Length(Line)] = #13) then
      Delete(Line, Length(Line), 1);
    OutputBuildLine(Line, Wm, Damage);
    Inc(LinesProcessed);
  end;
end;

procedure DrainBuildOutput(var Wm: TWm; var Damage: TRegion; var LinesProcessed: LongInt);
var
  Available, ReadCount, BytesProcessed: LongInt;
  Chunk: array[0..4095] of Byte;
  Part: string;
begin
  if BuildProcess = nil then Exit;
  BytesProcessed := 0;
  FlushBuildLine(Wm, Damage, LinesProcessed);
  while (LinesProcessed < 8) and (BytesProcessed < 32768) do
  begin
    Available := BuildProcess.Output.NumBytesAvailable;
    if Available <= 0 then Break;
    if Available > SizeOf(Chunk) then Available := SizeOf(Chunk);
    if Available > 32768 - BytesProcessed then
      Available := 32768 - BytesProcessed;
    if Available <= 0 then Break;
    ReadCount := BuildProcess.Output.Read(Chunk[0], Available);
    if ReadCount <= 0 then Break;
    Inc(BytesProcessed, ReadCount);
    SetString(Part, PChar(@Chunk[0]), ReadCount);
    BuildLineBuffer := BuildLineBuffer + Part;
    FlushBuildLine(Wm, Damage, LinesProcessed);
  end;
end;

{ $UNITPATH у самій програмі FPC поширює лише на її модуль. Редактор читає ці
  рядки й передає -Fu, тоді шлях бачать і всі залежності. }
procedure AddUnitPaths(const SourcePath: string; Params: TStrings);
var
  Lines: TStringList;
  I, P, Q: LongInt;
  S, Dir: string;
begin
  Lines := TStringList.Create;
  try
    Lines.LoadFromFile(SourcePath);
    for I := 0 to Lines.Count - 1 do
    begin
      if I >= 80 then Break;
      S := Trim(Lines[I]);
      P := Pos('{$UNITPATH ', S);
      Q := Pos('}', S);
      if (P <> 1) or (Q <= 12) then Continue;
      Dir := Trim(Copy(S, 12, Q - 12));
      Params.Add('-Fu' + ExpandFileName(
        IncludeTrailingPathDelimiter(ExtractFileDir(SourcePath)) + Dir));
    end;
  finally
    Lines.Free;
  end;
end;

procedure StartBuild(const Path: string; var Wm: TWm; var Damage: TRegion);
var
  CompilerPath, SourcePath, CompilerSourcePath, ProjectionError: string;
  ProjectionErrorOffset: SizeInt;
  ProjectionErrorLine, ProjectionErrorColumn: LongInt;
  Projected: Boolean;
begin
  if BuildProcess <> nil then
  begin
    EditorBuildOutputLine(Path + '(1,1) Error: FPC уже виконує іншу збірку', Wm, Damage);
    Exit;
  end;

  ClearProjection;
  SourcePath := ExpandFileName(Path);
  if not FileExists(SourcePath) then
  begin
    EditorBuildFinished(127, False, Wm, Damage);
    EditorBuildOutputLine(SourcePath + '(1,1) Error: файл не знайдено', Wm, Damage);
    Exit;
  end;
  CompilerPath := FindFpc;
  if CompilerPath = '' then
  begin
    EditorBuildOutputLine(SourcePath + '(1,1) Error: FPC не знайдено у PATH (задайте WSM_FPC)', Wm, Damage);
    EditorBuildFinished(127, False, Wm, Damage);
    Exit;
  end;

  Projected := IsAlgoSource(SourcePath);
  CompilerSourcePath := SourcePath;
  if Projected then
  begin
    if not PrepareAlgoSource(SourcePath, CompilerSourcePath,
        ProjectionError, ProjectionErrorOffset) then
    begin
      if ProjectionErrorOffset > 0 then
        SourceByteOffsetToPosition(ProjectionOriginal, ProjectionErrorOffset,
          ProjectionErrorLine, ProjectionErrorColumn)
      else
      begin
        ProjectionErrorLine := 1;
        ProjectionErrorColumn := 1;
      end;
      EditorBuildStarted(Wm, Damage);
      EditorBuildOutputLine(Path + '(' + IntToStr(ProjectionErrorLine) + ',' +
        IntToStr(ProjectionErrorColumn) + ') Error: ' + ProjectionError,
        Wm, Damage);
      EditorBuildFinished(1, False, Wm, Damage);
      ClearProjection;
      Exit;
    end;
    ProjectionDisplayPath := Path;
  end;

  BuildProcess := TProcess.Create(nil);
  try
    BuildProcess.Executable := CompilerPath;
    BuildProcess.CurrentDirectory := ExtractFileDir(SourcePath);
    BuildProcess.Options := [poUsePipes, poStderrToOutPut];
    BuildProcess.Parameters.Add('-vewnh');
    BuildProcess.Parameters.Add('-vb');

    ForceDirectories(BuildOutputDir(SourcePath));
    DeleteFile(BuiltProgramPath(SourcePath));
    BuildProcess.Parameters.Add('-FU' + BuildOutputDir(SourcePath));
    BuildProcess.Parameters.Add('-FE' + BuildOutputDir(SourcePath));
    if Projected then
    begin
      BuildProcess.Parameters.Add('-Fu' + ExtractFileDir(SourcePath));
      BuildProcess.Parameters.Add('-Fi' + ExtractFileDir(SourcePath));
      BuildProcess.Parameters.Add('-o' + BuiltProgramPath(SourcePath));
    end;
    AddUnitPaths(SourcePath, BuildProcess.Parameters);
    BuildProcess.Parameters.Add(CompilerSourcePath);

    BuildLineBuffer := '';
    BuildWasCancelled := False;
    BuildProcess.Execute;
    EditorBuildStarted(Wm, Damage);
  except
    on E: Exception do
    begin
      FreeAndNil(BuildProcess);
      ClearProjection;
      EditorBuildOutputLine(SourcePath + '(1,1) Error: не вдалося запустити FPC: ' + E.Message,
        Wm, Damage);
      EditorBuildFinished(127, False, Wm, Damage);
    end;
  end;
end;

procedure PollBuild(var Wm: TWm; var Damage: TRegion);
var
  ExitCode, LinesProcessed: LongInt;
begin
  if BuildProcess = nil then Exit;
  LinesProcessed := 0;
  DrainBuildOutput(Wm, Damage, LinesProcessed);
  if BuildProcess.Running then Exit;

  { Не завершуємо UI-обробку, поки в pipe або line buffer є необроблені рядки:
    решту логу дочитаємо наступними кадрами. }
  if (BuildProcess.Output.NumBytesAvailable > 0) or (Pos(#10, BuildLineBuffer) > 0) then
    Exit;
  if BuildLineBuffer <> '' then
  begin
    OutputBuildLine(BuildLineBuffer, Wm, Damage);
    BuildLineBuffer := '';
  end;
  { 3.2.2: код у ExitStatus, а ExitCode дає 0; 3.3.1: ExitStatus це сирий стан wait. }
  {$IF FPC_FULLVERSION >= 30300}
  ExitCode := BuildProcess.ExitCode;
  if (ExitCode = 0) and (BuildProcess.ExitStatus <> 0) then
    ExitCode := -1;
  {$ELSE}
  ExitCode := BuildProcess.ExitStatus;
  {$ENDIF}
  FreeAndNil(BuildProcess);
  ClearProjection;
  EditorBuildFinished(ExitCode, BuildWasCancelled, Wm, Damage);
  BuildWasCancelled := False;
end;

procedure CancelBuild;
begin
  if BuildProcess = nil then Exit;
  BuildWasCancelled := True;
  BuildProcess.Terminate(130);
end;

procedure StartRun(const SourcePath: string; var Wm: TWm; var Damage: TRegion);
var
  Path: string;
begin
  if RunProcess <> nil then Exit;
  Path := BuiltProgramPath(ExpandFileName(SourcePath));
  EditorRunStarted(Wm, Damage);
  if not FileExists(Path) then
  begin
    EditorRunOutputLine('Нема чого запускати: зібрано модуль, а не програму', Wm, Damage);
    EditorRunFinished(127, False, Wm, Damage);
    Exit;
  end;
  RunProcess := TProcess.Create(nil);
  try
    RunProcess.Executable := Path;
    RunProcess.CurrentDirectory := ExtractFileDir(ExpandFileName(SourcePath));
    RunProcess.Options := [poUsePipes, poStderrToOutPut];
    RunLineBuffer := '';
    RunWasStopped := False;
    RunProcess.Execute;
    { Вводу нема: програма, що читає, одразу бачить кінець файла. }
    RunProcess.CloseInput;
  except
    on E: Exception do
    begin
      FreeAndNil(RunProcess);
      EditorRunOutputLine('Не вдалося запустити: ' + E.Message, Wm, Damage);
      EditorRunFinished(127, False, Wm, Damage);
    end;
  end;
end;

procedure PollRun(var Wm: TWm; var Damage: TRegion);
var
  Available, ReadCount, Lines, P, ExitCode: LongInt;
  Chunk: array[0..4095] of Byte;
  Part, Line: string;
begin
  if RunProcess = nil then Exit;
  { Обмежена порція за кадр: балакуча програма не заморожує інтерфейс. }
  Available := RunProcess.Output.NumBytesAvailable;
  if (Available > 0) and (Length(RunLineBuffer) < 32768) then
  begin
    if Available > SizeOf(Chunk) then Available := SizeOf(Chunk);
    ReadCount := RunProcess.Output.Read(Chunk[0], Available);
    if ReadCount > 0 then
    begin
      SetString(Part, PChar(@Chunk[0]), ReadCount);
      RunLineBuffer := RunLineBuffer + Part;
    end;
  end;
  Lines := 0;
  P := Pos(#10, RunLineBuffer);
  while (P > 0) and (Lines < 32) do
  begin
    Line := Copy(RunLineBuffer, 1, P - 1);
    Delete(RunLineBuffer, 1, P);
    if (Line <> '') and (Line[Length(Line)] = #13) then SetLength(Line, Length(Line) - 1);
    EditorRunOutputLine(Line, Wm, Damage);
    Inc(Lines);
    P := Pos(#10, RunLineBuffer);
  end;
  { Рядок без кінця, довший за буфер, показуємо як є. }
  if (P = 0) and (Length(RunLineBuffer) >= 32768) then
  begin
    EditorRunOutputLine(Copy(RunLineBuffer, 1, 200), Wm, Damage);
    RunLineBuffer := '';
  end;
  if RunProcess.Running then Exit;
  if (not RunWasStopped) and
     ((RunProcess.Output.NumBytesAvailable > 0) or (Pos(#10, RunLineBuffer) > 0)) then
    Exit;
  if RunLineBuffer <> '' then EditorRunOutputLine(RunLineBuffer, Wm, Damage);
  RunLineBuffer := '';
  {$IF FPC_FULLVERSION >= 30300}
  ExitCode := RunProcess.ExitCode;
  if (ExitCode = 0) and (RunProcess.ExitStatus <> 0) then ExitCode := -1;
  {$ELSE}
  ExitCode := RunProcess.ExitStatus;
  {$ENDIF}
  FreeAndNil(RunProcess);
  EditorRunFinished(ExitCode, RunWasStopped, Wm, Damage);
end;

procedure EditorHostPump(var Wm: TWm; var Damage: TRegion);
var
  Kind: TEditorIOKind;
  Path, Err: string;
  B: PEditBuf;
begin
  if EditorTakeIORequest(Kind, Path) then
  begin
    B := EditorBuffer;
    if B <> nil then
    begin
      case Kind of
        eioOpen: Err := EditLoadFile(Path, B^);
        eioSave: Err := EditSaveFile(Path, B^);
      else
        Err := 'Невідома операція з файлом';
      end;
      EditorCompleteIO(Wm, Kind, Path, Err, Damage);
    end;
  end;

  if EditorTakeBuildCancel then
    CancelBuild;
  if EditorTakeBuildRequest(Path) then
    StartBuild(Path, Wm, Damage);
  PollBuild(Wm, Damage);
  if EditorTakeRunStop and (RunProcess <> nil) then
  begin
    RunWasStopped := True;
    RunProcess.Terminate(130);
  end;
  if EditorTakeRunRequest(Path) then
    StartRun(Path, Wm, Damage);
  PollRun(Wm, Damage);
end;

procedure EditorHostBind;
begin
  EditorSetIOHandler(@EditorHostPump);
end;

finalization
  if BuildProcess <> nil then
  begin
    BuildProcess.Terminate(130);
    FreeAndNil(BuildProcess);
  end;
  if RunProcess <> nil then
  begin
    RunProcess.Terminate(130);
    FreeAndNil(RunProcess);
  end;
  ClearProjection;
  EditorSetIOHandler(nil);

end.
