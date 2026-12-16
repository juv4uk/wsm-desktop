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
  BuildOriginalSourcePath: string = '';
  BuildCompilerSourcePath: string = '';
  BuildSourceText: RawByteString = '';
  BuildGeneratedText: RawByteString = '';
  BuildPositionMap: TPositionMap = nil;
  BuildIdentifierMap: TIdentifierMap = nil;
  BuildProjectionActive: Boolean = False;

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

function ReadRawFile(const Path: string; out Data: RawByteString;
  out ErrorText: string): Boolean;
var
  F: TFileStream;
begin
  Result := False;
  Data := '';
  ErrorText := '';
  try
    F := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
    try
      SetLength(Data, F.Size);
      if Length(Data) > 0 then
        F.ReadBuffer(Data[1], Length(Data));
    finally
      F.Free;
    end;
    Result := True;
  except
    on E: Exception do
      ErrorText := 'не вдалося прочитати файл: ' + E.Message;
  end;
end;

procedure ClearProjectedSource;
begin
  if BuildCompilerSourcePath <> '' then
    DeleteFile(BuildCompilerSourcePath);
  BuildOriginalSourcePath := '';
  BuildCompilerSourcePath := '';
  BuildSourceText := '';
  BuildGeneratedText := '';
  BuildPositionMap := nil;
  BuildIdentifierMap := nil;
  BuildProjectionActive := False;
end;

function PrepareProjectedSource(const SourcePath: string;
  out ErrorText: string): Boolean;
var
  SourceText, Generated: RawByteString;
  Positions: TPositionMap;
  Identifiers: TIdentifierMap;
  TempSeed: string;
  F: TFileStream;
begin
  Result := False;
  ErrorText := '';
  ClearProjectedSource;

  if not ReadRawFile(SourcePath, SourceText, ErrorText) then
    Exit;

  if not ProjectToFPC(SourceText, Generated, Positions, Identifiers, ErrorText) then
  begin
    ErrorText := 'українська проєкція: ' + ErrorText;
    Exit;
  end;

  try
    TempSeed := GetTempFileName(GetTempDir(False), 'wsmua');
    BuildCompilerSourcePath := ChangeFileExt(TempSeed, '.pas');
    if not RenameFile(TempSeed, BuildCompilerSourcePath) then
    begin
      DeleteFile(TempSeed);
      BuildCompilerSourcePath := '';
      ErrorText := 'не вдалося створити тимчасовий Pascal-файл';
      Exit;
    end;

    F := TFileStream.Create(BuildCompilerSourcePath, fmCreate);
    try
      if Length(Generated) > 0 then
        F.WriteBuffer(Generated[1], Length(Generated));
    finally
      F.Free;
    end;

    BuildOriginalSourcePath := SourcePath;
    BuildSourceText := SourceText;
    BuildGeneratedText := Generated;
    BuildPositionMap := Positions;
    BuildIdentifierMap := Identifiers;
    BuildProjectionActive := True;
    Result := True;
  except
    on E: Exception do
    begin
      ClearProjectedSource;
      ErrorText := 'не вдалося записати проєкцію: ' + E.Message;
    end;
  end;
end;

function GeneratedLineColumnToOffset(const Text: RawByteString;
  LineNo, ColumnNo: LongInt): SizeInt;
var
  I, CurrentLine, LineStart, LineEnd, Target: SizeInt;
begin
  Result := -1;
  if LineNo < 1 then
    Exit;
  CurrentLine := 1;
  LineStart := 1;
  I := 1;
  while (I <= Length(Text)) and (CurrentLine < LineNo) do
  begin
    if Text[I] = #10 then
    begin
      Inc(CurrentLine);
      LineStart := I + 1;
    end;
    Inc(I);
  end;
  if CurrentLine <> LineNo then
    Exit;

  LineEnd := LineStart;
  while (LineEnd <= Length(Text)) and
        (Text[LineEnd] <> #10) and (Text[LineEnd] <> #13) do
    Inc(LineEnd);

  if ColumnNo <= 0 then
    Target := LineStart
  else
    Target := LineStart + ColumnNo - 1;
  if Target > LineEnd then
    Target := LineEnd;
  Result := Target - 1;
end;

function SourceOffsetToLineColumn(const Text: RawByteString;
  Offset: SizeInt; out LineNo, ColumnNo: LongInt): Boolean;
var
  I: SizeInt;
  B: Byte;
begin
  Result := False;
  LineNo := 0;
  ColumnNo := 0;
  if (Offset < 0) or (Offset > Length(Text)) then
    Exit;

  LineNo := 1;
  ColumnNo := 1;
  for I := 1 to Offset do
  begin
    B := Ord(Text[I]);
    if B = 10 then
    begin
      Inc(LineNo);
      ColumnNo := 1;
    end
    else if (B <> 13) and ((B and $C0) <> $80) then
      Inc(ColumnNo);
  end;
  Result := True;
end;

function FpcLevelToken(Kind: TFpcDiagKind): string;
begin
  case Kind of
    fdkError: Result := 'Error';
    fdkFatal: Result := 'Fatal';
    fdkWarning: Result := 'Warning';
    fdkNote: Result := 'Note';
    fdkHint: Result := 'Hint';
  end;
end;

function RestoreProjectedIdentifiers(const MessageText: string): string;
var
  I, StartAt, MapIndex: SizeInt;
  Token: string;
begin
  Result := '';
  I := 1;
  while I <= Length(MessageText) do
  begin
    if MessageText[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_'] then
    begin
      StartAt := I;
      while (I <= Length(MessageText)) and
            (MessageText[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) do
        Inc(I);
      Token := Copy(MessageText, StartAt, I - StartAt);
      MapIndex := -1;
      for StartAt := 0 to High(BuildIdentifierMap) do
        if CompareText(Token,
          string(BuildIdentifierMap[StartAt].GeneratedIdentifier)) = 0 then
        begin
          MapIndex := StartAt;
          Break;
        end;
      if MapIndex >= 0 then
        Result := Result + string(BuildIdentifierMap[MapIndex].SourceIdentifier)
      else
        Result := Result + Token;
    end
    else
    begin
      Result := Result + MessageText[I];
      Inc(I);
    end;
  end;
end;

function RemapBuildDiagnostic(const Line: string): string;
var
  D: TFpcDiagnostic;
  GeneratedOffset, SourceOffset: SizeInt;
  SourceLine, SourceColumn: LongInt;
  Location: string;
begin
  Result := Line;
  if not BuildProjectionActive then
    Exit;
  if not FpcDiagnosticParseLine(Line, D) then
    Exit;
  if ExpandFileName(D.FileName) <> ExpandFileName(BuildCompilerSourcePath) then
    Exit;

  GeneratedOffset := GeneratedLineColumnToOffset(
    BuildGeneratedText, D.Line, D.Column);
  SourceOffset := GeneratedToSourceOffset(BuildPositionMap, GeneratedOffset);
  if (SourceOffset >= 0) and
     SourceOffsetToLineColumn(BuildSourceText, SourceOffset,
       SourceLine, SourceColumn) then
  begin
    D.Line := SourceLine;
    if D.Column > 0 then
      D.Column := SourceColumn;
  end;
  D.FileName := BuildOriginalSourcePath;
  D.MessageText := RestoreProjectedIdentifiers(D.MessageText);

  if D.Column > 0 then
    Location := '(' + IntToStr(D.Line) + ',' + IntToStr(D.Column) + ')'
  else
    Location := '(' + IntToStr(D.Line) + ')';
  Result := D.FileName + Location + ' ' + FpcLevelToken(D.Kind) +
    ': ' + D.MessageText;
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
    EditorBuildOutputLine(RemapBuildDiagnostic(Line), Wm, Damage);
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
  CompilerPath, SourcePath, ProjectionError: string;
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

  if not PrepareProjectedSource(SourcePath, ProjectionError) then
  begin
    EditorBuildOutputLine(SourcePath + '(1,1) Error: ' + ProjectionError, Wm, Damage);
    EditorBuildFinished(1, False, Wm, Damage);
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
    BuildProcess.Parameters.Add('-Fu' + ExtractFileDir(SourcePath));
    BuildProcess.Parameters.Add('-Fi' + ExtractFileDir(SourcePath));
    BuildProcess.Parameters.Add(BuildCompilerSourcePath);
    BuildLineBuffer := '';
    BuildWasCancelled := False;
    BuildProcess.Execute;       { без poWaitOnExit: UI продовжує свій цикл }
    EditorBuildStarted(Wm, Damage);
  except
    on E: Exception do
    begin
      FreeAndNil(BuildProcess);
      ClearProjectedSource;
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
    EditorBuildOutputLine(RemapBuildDiagnostic(BuildLineBuffer), Wm, Damage);
    BuildLineBuffer := '';
  end;
  ExitCode := BuildProcess.ExitCode;
  FreeAndNil(BuildProcess);
  ClearProjectedSource;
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
  ClearProjectedSource;
  EditorSetIOHandler(nil);

end.
