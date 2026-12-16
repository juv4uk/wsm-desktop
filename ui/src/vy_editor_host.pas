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
  BuildOriginalSourcePath: string = '';
  BuildCompilerSourcePath: string = '';
  BuildProjectionTempDir: string = '';
  BuildOriginalSourceText: RawByteString = '';
  BuildGeneratedSourceText: RawByteString = '';
  BuildPositionMap: TProjectionMap;
  BuildIdentifierMap: TIdentifierMap;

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



procedure ClearBuildProjection;
var
  Search: TSearchRec;
  ItemPath: string;
begin
  if BuildProjectionTempDir <> '' then
  begin
    if FindFirst(IncludeTrailingPathDelimiter(BuildProjectionTempDir) + '*',
      faAnyFile, Search) = 0 then
    begin
      repeat
        if (Search.Name <> '.') and (Search.Name <> '..') then
        begin
          ItemPath := IncludeTrailingPathDelimiter(BuildProjectionTempDir) + Search.Name;
          if (Search.Attr and faDirectory) <> 0 then
            RemoveDir(ItemPath)
          else
            DeleteFile(ItemPath);
        end;
      until FindNext(Search) <> 0;
      FindClose(Search);
    end;
    RemoveDir(BuildProjectionTempDir);
  end;
  BuildProjectionTempDir := '';
  BuildOriginalSourcePath := '';
  BuildCompilerSourcePath := '';
  BuildOriginalSourceText := '';
  BuildGeneratedSourceText := '';
  BuildPositionMap := nil;
  BuildIdentifierMap := nil;
end;

function ReadSourceBytes(const Path: string; out Data: RawByteString;
  out ErrorText: string): Boolean;
var
  Stream: TFileStream;
begin
  Result := False;
  Data := '';
  ErrorText := '';
  try
    Stream := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
    try
      if Stream.Size > 16 * 1024 * 1024 then
      begin
        ErrorText := 'файл перевищує безпечну межу проєкції 16 MiB';
        Exit;
      end;
      SetLength(Data, Stream.Size);
      if Length(Data) > 0 then
        Stream.ReadBuffer(Data[1], Length(Data));
    finally
      Stream.Free;
    end;
    Result := True;
  except
    on E: Exception do
      ErrorText := E.Message;
  end;
end;

function WriteSourceBytes(const Path: string; const Data: RawByteString;
  out ErrorText: string): Boolean;
var
  Stream: TFileStream;
begin
  Result := False;
  ErrorText := '';
  try
    Stream := TFileStream.Create(Path, fmCreate);
    try
      if Length(Data) > 0 then
        Stream.WriteBuffer(Data[1], Length(Data));
    finally
      Stream.Free;
    end;
    Result := True;
  except
    on E: Exception do
      ErrorText := E.Message;
  end;
end;

function PrepareBuildSource(const SourcePath: string;
  out ErrorText: string): Boolean;
var
  SourceText, GeneratedText, ProjectionMessage: RawByteString;
  ErrorOffset: SizeInt;
  TempName, GeneratedPath, Extension: string;
begin
  Result := False;
  ErrorText := '';
  ClearBuildProjection;
  BuildOriginalSourcePath := SourcePath;
  BuildCompilerSourcePath := SourcePath;

  Extension := LowerCase(ExtractFileExt(SourcePath));
  if not ((Extension = '.pas') or (Extension = '.pp') or
          (Extension = '.lpr')) then
  begin
    Result := True;
    Exit;
  end;

  if not ReadSourceBytes(SourcePath, SourceText, ErrorText) then Exit;
  if not ProjectPascalUA(SourceText, GeneratedText,
      BuildPositionMap, BuildIdentifierMap, ErrorOffset, ProjectionMessage) then
  begin
    ErrorText := 'помилка ALGO-проєкції у байті ' +
      IntToStr(ErrorOffset) + ': ' + string(ProjectionMessage);
    BuildPositionMap := nil;
    BuildIdentifierMap := nil;
    Exit;
  end;

  { Звичайний Pascal без ALGO-конструкцій компілюється зі свого файла. }
  if GeneratedText = SourceText then
  begin
    Result := True;
    Exit;
  end;

  TempName := GetTempFileName(GetTempDir(False), 'wsmua');
  if TempName = '' then
  begin
    ErrorText := 'не вдалося створити тимчасову теку для проєкції';
    Exit;
  end;
  if not DeleteFile(TempName) or not CreateDir(TempName) then
  begin
    DeleteFile(TempName);
    ErrorText := 'не вдалося підготувати тимчасову теку проєкції';
    Exit;
  end;

  BuildProjectionTempDir := TempName;
  GeneratedPath := IncludeTrailingPathDelimiter(BuildProjectionTempDir) +
    ExtractFileName(SourcePath);
  if not WriteSourceBytes(GeneratedPath, GeneratedText, ErrorText) then
  begin
    ClearBuildProjection;
    Exit;
  end;

  BuildCompilerSourcePath := GeneratedPath;
  BuildOriginalSourceText := SourceText;
  BuildGeneratedSourceText := GeneratedText;
  Result := True;
end;

function IsProjectedSourceDiagnostic(const FileName: string): Boolean;
var
  Candidate: string;
begin
  Result := False;
  if BuildProjectionTempDir = '' then Exit;
  if ExtractFilePath(FileName) = '' then
    Candidate := IncludeTrailingPathDelimiter(BuildProjectionTempDir) + FileName
  else
    Candidate := FileName;
  Result := CompareText(ExpandFileName(Candidate),
    ExpandFileName(BuildCompilerSourcePath)) = 0;
end;

procedure SourceOffsetToLineColumn(const Source: RawByteString;
  Offset: SizeInt; out Line, Column: LongInt);
var
  I, Limit: SizeInt;
  B: Byte;
begin
  Line := 1;
  Column := 1;
  Limit := Offset - 1;
  if Limit > Length(Source) then Limit := Length(Source);
  I := 1;
  while I <= Limit do
  begin
    B := Ord(Source[I]);
    if B = 13 then
    begin
      Inc(Line);
      Column := 1;
      Inc(I);
      if (I <= Limit) and (Ord(Source[I]) = 10) then Inc(I);
    end
    else if B = 10 then
    begin
      Inc(Line);
      Column := 1;
      Inc(I);
    end
    else
    begin
      if (B and $C0) <> $80 then Inc(Column);
      Inc(I);
    end;
  end;
end;

function DiagnosticKindToken(Kind: TFpcDiagKind): string;
begin
  case Kind of
    fdkError: Result := 'Error';
    fdkFatal: Result := 'Fatal';
    fdkWarning: Result := 'Warning';
    fdkNote: Result := 'Note';
    fdkHint: Result := 'Hint';
  end;
end;

procedure DeliverBuildOutput(const Text: string;
  var Wm: TWm; var Damage: TRegion);
var
  Diagnostic: TFpcDiagnostic;
  SourceOffset: SizeInt;
  SourceLine, SourceColumn: LongInt;
  OutputLine: string;
begin
  OutputLine := Text;
  if (BuildProjectionTempDir <> '') and
     FpcDiagnosticParseLine(Text, Diagnostic) and
     IsProjectedSourceDiagnostic(Diagnostic.FileName) then
  begin
    if Diagnostic.Column > 0 then
      SourceOffset := SourceOffsetForGeneratedLineColumn(
        BuildGeneratedSourceText, BuildPositionMap,
        Diagnostic.Line, Diagnostic.Column, Length(BuildOriginalSourceText))
    else
      SourceOffset := SourceOffsetForGeneratedLineColumn(
        BuildGeneratedSourceText, BuildPositionMap,
        Diagnostic.Line, 1, Length(BuildOriginalSourceText));

    if SourceOffset > 0 then
      SourceOffsetToLineColumn(BuildOriginalSourceText, SourceOffset,
        SourceLine, SourceColumn)
    else
    begin
      SourceLine := Diagnostic.Line;
      SourceColumn := 0;
    end;

    if (Diagnostic.Column > 0) and (SourceColumn > 0) then
      OutputLine := BuildOriginalSourcePath + '(' +
        IntToStr(SourceLine) + ',' + IntToStr(SourceColumn) + ') ' +
        DiagnosticKindToken(Diagnostic.Kind) + ': ' + Diagnostic.MessageText
    else
      OutputLine := BuildOriginalSourcePath + '(' +
        IntToStr(SourceLine) + ') ' +
        DiagnosticKindToken(Diagnostic.Kind) + ': ' + Diagnostic.MessageText;
  end;
  EditorBuildOutputLine(OutputLine, Wm, Damage);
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
    DeliverBuildOutput(Line, Wm, Damage);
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
  CompilerPath, SourcePath, ProjectionError, SourceDirectory: string;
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
  if not PrepareBuildSource(SourcePath, ProjectionError) then
  begin
    EditorBuildOutputLine(SourcePath + '(1,1) Error: українська проєкція: ' +
      ProjectionError, Wm, Damage);
    EditorBuildFinished(2, False, Wm, Damage);
    ClearBuildProjection;
    Exit;
  end;

  CompilerPath := FindFpc;
  if CompilerPath = '' then
  begin
    EditorBuildOutputLine('' + SourcePath + '(1,1) Error: FPC не знайдено у PATH (задайте WSM_FPC)', Wm, Damage);
    EditorBuildFinished(127, False, Wm, Damage);
    ClearBuildProjection;
    Exit;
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
    if BuildProjectionTempDir <> '' then
    begin
      SourceDirectory := ExtractFileDir(BuildOriginalSourcePath);
      BuildProcess.Parameters.Add('-Fu' + SourceDirectory);
      BuildProcess.Parameters.Add('-Fi' + SourceDirectory);
      BuildProcess.Parameters.Add('-FU' + BuildProjectionTempDir);
      BuildProcess.Parameters.Add('-FE' + BuildProjectionTempDir);
    end;
    BuildProcess.Parameters.Add(BuildCompilerSourcePath);
    BuildLineBuffer := '';
    BuildWasCancelled := False;
    BuildProcess.Execute;       { без poWaitOnExit: UI продовжує свій цикл }
    EditorBuildStarted(Wm, Damage);
  except
    on E: Exception do
    begin
      FreeAndNil(BuildProcess);
      EditorBuildOutputLine(SourcePath + '(1,1) Error: не вдалося запустити FPC: ' + E.Message,
        Wm, Damage);
      EditorBuildFinished(127, False, Wm, Damage);
      ClearBuildProjection;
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
    DeliverBuildOutput(BuildLineBuffer, Wm, Damage);
    BuildLineBuffer := '';
  end;
  ExitCode := BuildProcess.ExitCode;
  FreeAndNil(BuildProcess);
  EditorBuildFinished(ExitCode, BuildWasCancelled, Wm, Damage);
  ClearBuildProjection;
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
  ClearBuildProjection;
  EditorSetIOHandler(nil);

end.
