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
{ П╕дставити К╕сточку (для тест╕в); порожн╕й шлях - звичайний пошук. }
procedure EditorHostSetKistochkaPath(const Path: string);

implementation

uses
  Classes, Process, SysUtils,
  vy_editor, vy_editfile, vy_wm, vy_region;

var
  BuildProcess: TProcess = nil;
  BuildLineBuffer: string = '';
  BuildWasCancelled: Boolean = False;
  CompilerOverride: string = '';
  KistochkaOverride: string = '';
  RunProcess: TProcess = nil;
  RunLineBuffer: string = '';
  RunWasStopped: Boolean = False;

{ Окрема тека для з╕браного: джерела не засм╕чуються об'╓ктними файлами. }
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

procedure EditorHostSetKistochkaPath(const Path: string);
begin
  KistochkaOverride := Path;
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

{ К╕сточка: WSM_KISTOCHKA, пот╕м PATH, пот╕м зб╕рка в дерев╕ про╓кту
  (tools/pascal/kistochka/kistochka) в╕дносно поточно╖ теки й теки програми. }
function FindKistochka: string;
var
  Candidate: string;
begin
  Candidate := KistochkaOverride;
  if Candidate = '' then Candidate := GetEnvironmentVariable('WSM_KISTOCHKA');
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
  Result := SearchPathFor('kistochka');
  if Result <> '' then Exit;
  Candidate := ExpandFileName('tools/pascal/kistochka/kistochka');
  if FileExists(Candidate) then Exit(Candidate);
  Candidate := ExtractFilePath(ParamStr(0)) + 'kistochka';
  if FileExists(Candidate) then Exit(Candidate);
  Result := '';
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
    EditorBuildOutputLine(Line, Wm, Damage);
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

{ $UNITPATH у сам╕й програм╕ FPC поширю╓ лише на ╖╖ модуль. Редактор чита╓ ц╕
  рядки й переда╓ -Fu, тод╕ шлях бачать ╕ вс╕ залежност╕. }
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
  CompilerPath, SourcePath: string;
begin
  if BuildProcess <> nil then
  begin
    { Повторний запит не повинен оголошувати поточну зб╕рку завершеною:
      доч╕рн╕й процес ╕ дал╕ працю╓, а BuildBusy ма╓ лишатися True. }
    EditorBuildOutputLine(Path + '(1,1) Error: FPC '#$D5#$D6#$C5' '#$D7#$C9#$CB#$CF#$CE#$D5#$A4' '#$A6#$CE#$DB#$D5' '#$DA#$C2#$A6#$D2#$CB#$D5'', Wm, Damage);
    Exit;
  end;
  SourcePath := ExpandFileName(Path);
  if not FileExists(SourcePath) then
  begin
    EditorBuildFinished(127, False, Wm, Damage);
    EditorBuildOutputLine('' + SourcePath + '(1,1) Error: '#$C6#$C1#$CA#$CC' '#$CE#$C5' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF'', Wm, Damage);
    Exit;
  end;
  if EditorBuildUsesKistochka then
  begin
    CompilerPath := FindKistochka;
    if CompilerPath = '' then
    begin
      EditorBuildOutputLine('' + SourcePath + '(1,1) Error: '#$EB#$A6#$D3#$D4#$CF#$DE#$CB#$D5' '#$CE#$C5' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF' ('#$DA#$C2#$C5#$D2#$A6#$D4#$D8' tools/pascal/kistochka '#$C1#$C2#$CF' '#$DA#$C1#$C4#$C1#$CA#$D4#$C5' WSM_KISTOCHKA)', Wm, Damage);
      EditorBuildFinished(127, False, Wm, Damage);
      Exit;
    end;
  end
  else
  begin
    CompilerPath := FindFpc;
    if CompilerPath = '' then
    begin
      EditorBuildOutputLine('' + SourcePath + '(1,1) Error: FPC '#$CE#$C5' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF' '#$D5' PATH ('#$DA#$C1#$C4#$C1#$CA#$D4#$C5' WSM_FPC)', Wm, Damage);
      EditorBuildFinished(127, False, Wm, Damage);
      Exit;
    end;
  end;

  BuildProcess := TProcess.Create(nil);
  try
    BuildProcess.Executable := CompilerPath;
    BuildProcess.CurrentDirectory := ExtractFileDir(SourcePath);
    BuildProcess.Options := [poUsePipes, poStderrToOutPut];
    { У FPC повн╕ шляхи в пов╕домленнях вмика╓ саме -vb (п╕дпараметр -v),
      а окремий -b генеру╓ browser info й тут не потр╕бен. }
    ForceDirectories(BuildOutputDir(SourcePath));
    { Стара програма не ма╓ видаватися за щойно з╕брану. }
    DeleteFile(BuiltProgramPath(SourcePath));
    if EditorBuildUsesKistochka then
    begin
      { --diag: помилки у формат╕ FPC "файл(рядок,стовпець) Error: текст",
        тож вони йдуть у ту саму панель д╕агностик ╕з переходом до рядка. }
      BuildProcess.Parameters.Add('--diag');
      BuildProcess.Parameters.Add('-o');
      BuildProcess.Parameters.Add(BuiltProgramPath(SourcePath));
    end
    else
    begin
      BuildProcess.Parameters.Add('-vewnh');
      BuildProcess.Parameters.Add('-vb');
      BuildProcess.Parameters.Add('-FU' + BuildOutputDir(SourcePath));
      BuildProcess.Parameters.Add('-FE' + BuildOutputDir(SourcePath));
    end;
    AddUnitPaths(SourcePath, BuildProcess.Parameters);
    BuildProcess.Parameters.Add(SourcePath);
    BuildLineBuffer := '';
    BuildWasCancelled := False;
    BuildProcess.Execute;       { без poWaitOnExit: UI продовжу╓ св╕й цикл }
    EditorBuildStarted(Wm, Damage);
  except
    on E: Exception do
    begin
      FreeAndNil(BuildProcess);
      EditorBuildOutputLine(SourcePath + '(1,1) Error: '#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$DA#$C1#$D0#$D5#$D3#$D4#$C9#$D4#$C9' FPC: ' + E.Message,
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

  { Не завершу╓мо UI-обробку, поки в pipe або line buffer ╓ необроблен╕ рядки:
    решту логу дочита╓мо наступними кадрами. }
  if (BuildProcess.Output.NumBytesAvailable > 0) or (Pos(#10, BuildLineBuffer) > 0) then
    Exit;
  if BuildLineBuffer <> '' then
  begin
    EditorBuildOutputLine(BuildLineBuffer, Wm, Damage);
    BuildLineBuffer := '';
  end;
  { 3.2.2: код у ExitStatus, а ExitCode да╓ 0; 3.3.1: ExitStatus це сирий стан wait. }
  {$IF FPC_FULLVERSION >= 30300}
  ExitCode := BuildProcess.ExitCode;
  if (ExitCode = 0) and (BuildProcess.ExitStatus <> 0) then
    ExitCode := -1;
  {$ELSE}
  ExitCode := BuildProcess.ExitStatus;
  { Сирий статус wait: код процесу лежить у старшому байт╕. Справжн╕й код ≤ 255. }
  if ExitCode > 255 then ExitCode := (ExitCode shr 8) and 255;
  {$ENDIF}
  FreeAndNil(BuildProcess);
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
    EditorRunOutputLine(#$EE#$C5#$CD#$C1' '#$DE#$CF#$C7#$CF' '#$DA#$C1#$D0#$D5#$D3#$CB#$C1#$D4#$C9': '#$DA#$A6#$C2#$D2#$C1#$CE#$CF' '#$CD#$CF#$C4#$D5#$CC#$D8', '#$C1' '#$CE#$C5' '#$D0#$D2#$CF#$C7#$D2#$C1#$CD#$D5'', Wm, Damage);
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
    { Вводу нема: програма, що чита╓, одразу бачить к╕нець файла. }
    RunProcess.CloseInput;
  except
    on E: Exception do
    begin
      FreeAndNil(RunProcess);
      EditorRunOutputLine(#$EE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$DA#$C1#$D0#$D5#$D3#$D4#$C9#$D4#$C9': ' + E.Message, Wm, Damage);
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
  { Обмежена порц╕я за кадр: балакуча програма не заморожу╓ ╕нтерфейс. }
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
  { Рядок без к╕нця, довший за буфер, показу╓мо як ╓. }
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
  { Сирий статус wait: код процесу лежить у старшому байт╕. Справжн╕й код ≤ 255. }
  if ExitCode > 255 then ExitCode := (ExitCode shr 8) and 255;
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
        Err := #$EE#$C5#$D7#$A6#$C4#$CF#$CD#$C1' '#$CF#$D0#$C5#$D2#$C1#$C3#$A6#$D1' '#$DA' '#$C6#$C1#$CA#$CC#$CF#$CD'';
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
  EditorSetIOHandler(nil);

end.
