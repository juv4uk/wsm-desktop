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
  vy_editor, vy_editfile, vy_wm, vy_region, vy_fpc_diag,
  wsm_pascal_ua;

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
var
  Search: TSearchRec;
  ItemPath: string;
begin
  if ProjectionDirectory <> '' then
  begin
    if FindFirst(IncludeTrailingPathDelimiter(ProjectionDirectory) + '*',
        faAnyFile, Search) = 0 then
    begin
      repeat
        if (Search.Name <> '.') and (Search.Name <> '..') then
        begin
          ItemPath := IncludeTrailingPathDelimiter(ProjectionDirectory) + Search.Name;
          if (Search.Attr and faDirectory) <> 0 then
            RemoveDir(ItemPath)
          else
            DeleteFile(ItemPath);
        end;
      until FindNext(Search) <> 0;
      FindClose(Search);
    end;
    RemoveDir(ProjectionDirectory);
  end;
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
        ErrorText := 'файл завеликий для проєкції';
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
  if Offset < 1 then
    Exit;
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
  if ErrorText <> '' then
    Exit;

  if not ProjectPascalUA(ProjectionOriginal, ProjectionGenerated,
      ProjectionPositions, ProjectionIdentifiers, ErrorOffset,
      ProjectionError) then
  begin
    ErrorText := string(ProjectionError);
    Exit;
  end;

  try
    { Use a collision-resistant private directory; keep generated FPC output here. }
    TempBase := GetTempFileName(GetTempDir(False), 'wsmua');
    if TempBase = '' then
    begin
      ErrorText := 'не вдалося створити тимчасову теку проєкції';
      Exit;
    end;
    { GetTempFileName may reserve a name without leaving a file on disk.
      Remove a placeholder only when it exists; absence is not an error. }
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
    ProjectionGeneratedPath := IncludeTrailingPathDelimiter(ProjectionDirectory) +
      ExtractFileName(ProjectionDirectory) + '.pas';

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

  if not Result then
    ClearProjection;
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
  SourceLine, SourceColumn: LongInt;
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
      if Diagnostic.Column > 0 then
        SourceOffset := SourceOffsetForGeneratedLineColumn(
          ProjectionGenerated, ProjectionPositions, Diagnostic.Line,
          Diagnostic.Column, Length(ProjectionOriginal))
      else
        SourceOffset := SourceOffsetForGeneratedLineColumn(
          ProjectionGenerated, ProjectionPositions, Diagnostic.Line, 1,
          Length(ProjectionOriginal));
      if SourceOffset > 0 then
      begin
        SourceByteOffsetToPosition(ProjectionOriginal, SourceOffset,
          SourceLine, SourceColumn);
        if ProjectionDisplayPath <> '' then
          MappedLine := ProjectionDisplayPath + '('
        else
          MappedLine := ProjectionOriginalPath + '(';
        MappedLine := MappedLine +
          IntToStr(SourceLine) + ',' + IntToStr(SourceColumn) + ') ' +
          DiagnosticKindText(Diagnostic.Kind) + ': ' + Diagnostic.MessageText;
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

procedure StartBuild(const Path: string; var Wm: TWm; var Damage: TRegion);
var
  CompilerPath, SourcePath, CompilerSourcePath, ProjectionError: string;
  ProjectionErrorOffset: SizeInt;
  ProjectionErrorLine, ProjectionErrorColumn: LongInt;
begin
  if BuildProcess <> nil then
  begin
    { Повторний запит не повинен оголошувати поточну збірку завершеною:
      дочірній процес і далі працює, а BuildBusy має лишатися True. }
    EditorBuildOutputLine(Path + '(1,1) Error: FPC уже виконує іншу збірку', Wm, Damage);
    Exit;
  end;
  SourcePath := ExpandFileName(Path);
  if not FileExists(SourcePath) then
  begin
    EditorBuildFinished(127, False, Wm, Damage);
    EditorBuildOutputLine('' + SourcePath + '(1,1) Error: файл не знайдено', Wm, Damage);
    Exit;
  end;
  CompilerPath := FindFpc;
  if CompilerPath = '' then
  begin
    EditorBuildOutputLine('' + SourcePath + '(1,1) Error: FPC не знайдено у PATH (задайте WSM_FPC)', Wm, Damage);
    EditorBuildFinished(127, False, Wm, Damage);
    Exit;
  end;

  CompilerSourcePath := SourcePath;
  if IsAlgoSource(SourcePath) then
  begin
    if not PrepareAlgoSource(SourcePath, CompilerSourcePath,
        ProjectionError, ProjectionErrorOffset) then
    begin
      ProjectionDisplayPath := Path;
      EditorBuildStarted(Wm, Damage);
      if ProjectionErrorOffset > 0 then
        SourceByteOffsetToPosition(ProjectionOriginal, ProjectionErrorOffset,
          ProjectionErrorLine, ProjectionErrorColumn)
      else
      begin
        ProjectionErrorLine := 1;
        ProjectionErrorColumn := 1;
      end;
      EditorBuildOutputLine(Path + '(' +
        IntToStr(ProjectionErrorLine) + ',' + IntToStr(ProjectionErrorColumn) +
        ') Error: ' + ProjectionError, Wm, Damage);
      EditorBuildFinished(1, False, Wm, Damage);
      ClearProjection;
      Exit;
    end;
    { Preserve exactly the path held by the editor; ExpandFileName is only
      for host I/O, not for the diagnostic navigation identity. }
    ProjectionDisplayPath := Path;
  end;

  BuildProcess := TProcess.Create(nil);
  try
    BuildProcess.Executable := CompilerPath;
    BuildProcess.CurrentDirectory := ExtractFileDir(SourcePath);
    BuildProcess.Options := [poUsePipes, poStderrToOutPut];
    { У FPC повні шляхи в повідомленнях вмикає саме -vb (підпараметр -v),
      а окремий -b генерує browser info й тут не потрібен. }
    BuildProcess.Parameters.Add('-vewnh');
    BuildProcess.Parameters.Add('-vb');
    if ProjectionGeneratedPath <> '' then
    begin
      { Resolve sibling units/includes against the original ALGO source folder;
        keep generated FPC artefacts inside the private temporary directory. }
      BuildProcess.Parameters.Add('-Fu' + ExtractFileDir(ProjectionOriginalPath));
      BuildProcess.Parameters.Add('-Fi' + ExtractFileDir(ProjectionOriginalPath));
      BuildProcess.Parameters.Add('-FU' + ProjectionDirectory);
      BuildProcess.Parameters.Add('-FE' + ProjectionDirectory);
    end;
    BuildProcess.Parameters.Add(CompilerSourcePath);
    BuildLineBuffer := '';
    BuildWasCancelled := False;
    BuildProcess.Execute;       { без poWaitOnExit: UI продовжує свій цикл }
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
  ClearProjection;
  EditorSetIOHandler(nil);

end.
