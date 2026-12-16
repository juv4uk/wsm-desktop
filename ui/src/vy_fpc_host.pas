{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Host-only runner для FPC (#1474).
  Процес запускається окремим процесом; poUsePipes + NumBytesAvailable дають
  неблокувальне читання stdout/stderr у циклі UI. Тут немає shell-команди.
}
unit vy_fpc_host;

{$mode objfpc}{$H+}

interface

procedure FpcHostStartCommand(const Executable: string; const Args: array of string;
  const WorkingDirectory: string; out ErrorText: string);
procedure FpcHostStartSource(const SourcePath: string; out ErrorText: string);
function FpcHostActive: Boolean;
function FpcHostPoll(out Line: string; out Finished: Boolean; out ExitCode: LongInt): Boolean;
procedure FpcHostCancel;
function FpcHostWasCancelled: Boolean;
function FpcHostResolveSourcePath(const Path: string): string;

implementation

uses
  Classes, Process, SysUtils;

var
  BuildProcess: TProcess = nil;
  OutputBuffer: string = '';
  Cancelled: Boolean = False;
  CompletedCancelled: Boolean = False;
  BuildSearchPaths: array[0..7] of string;
  BuildSearchPathCount: LongInt = 0;

procedure AddBuildSearchPath(const Path: string);
var
  I: LongInt;
  Expanded: string;
begin
  if (Path = '') or (BuildSearchPathCount > High(BuildSearchPaths)) then Exit;
  Expanded := ExpandFileName(Path);
  if not DirectoryExists(Expanded) then Exit;
  for I := 0 to BuildSearchPathCount - 1 do
    if BuildSearchPaths[I] = Expanded then Exit;
  BuildSearchPaths[BuildSearchPathCount] := Expanded;
  Inc(BuildSearchPathCount);
end;

function FpcHostResolveSourcePath(const Path: string): string;
var
  Candidate: string;
  I: LongInt;
begin
  Result := Path;
  if Path = '' then Exit;
  if FileExists(Path) then
  begin
    Result := ExpandFileName(Path);
    Exit;
  end;
  { Absolute Unix path and Windows drive path are not relative to the project. }
  if (Path[1] = DirectorySeparator) or ((Length(Path) > 1) and (Path[2] = ':')) then
  begin
    Result := ExpandFileName(Path);
    Exit;
  end;
  for I := 0 to BuildSearchPathCount - 1 do
  begin
    Candidate := IncludeTrailingPathDelimiter(BuildSearchPaths[I]) + Path;
    if FileExists(Candidate) then
    begin
      Result := ExpandFileName(Candidate);
      Exit;
    end;
  end;
end;

function ResolveExecutable(const Name: string): string;
var
  P: string;
begin
  if Name = '' then Exit('');
  if (Pos(DirectorySeparator, Name) > 0) then
  begin
    if FileExists(Name) then Result := ExpandFileName(Name)
    else Result := '';
    Exit;
  end;
  P := FileSearch(Name, GetEnvironmentVariable('PATH'));
  if P <> '' then Result := ExpandFileName(P)
  else Result := '';
end;

procedure FpcHostStartCommand(const Executable: string; const Args: array of string;
  const WorkingDirectory: string; out ErrorText: string);
var
  I: LongInt;
  ExePath: string;
begin
  ErrorText := '';
  BuildSearchPathCount := 0;
  AddBuildSearchPath(WorkingDirectory);
  if BuildProcess <> nil then
  begin
    ErrorText := 'Компілятор уже працює';
    Exit;
  end;
  ExePath := ResolveExecutable(Executable);
  if ExePath = '' then
  begin
    ErrorText := 'Не знайдено програму компілятора: ' + Executable;
    Exit;
  end;
  BuildProcess := TProcess.Create(nil);
  try
    BuildProcess.Executable := ExePath;
    BuildProcess.Options := [poUsePipes, poStderrToOutPut];
    if WorkingDirectory <> '' then
      BuildProcess.CurrentDirectory := WorkingDirectory;
    for I := 0 to High(Args) do
      BuildProcess.Parameters.Add(Args[I]);
    OutputBuffer := '';
    Cancelled := False;
    CompletedCancelled := False;
    BuildProcess.Execute;
  except
    on E: Exception do
    begin
      ErrorText := 'Не вдалося запустити компілятор: ' + E.Message;
      FreeAndNil(BuildProcess);
      OutputBuffer := '';
    end;
  end;
end;

procedure AddUnitSearchPath(const Dir: string; Params: TStrings);
begin
  if (Dir <> '') and DirectoryExists(Dir) then
    Params.Add('-Fu' + ExcludeTrailingPathDelimiter(Dir));
end;

procedure FpcHostStartSource(const SourcePath: string; out ErrorText: string);
var
  Params: TStringList;
  AbsSource, SourceDir, OutDir, Compiler, Root: string;
  Args: array of string;
  I: LongInt;
begin
  ErrorText := '';
  if not FileExists(SourcePath) then
  begin
    ErrorText := 'Файл для збірки не знайдено: ' + SourcePath;
    Exit;
  end;
  AbsSource := ExpandFileName(SourcePath);
  SourceDir := ExtractFileDir(AbsSource);
  OutDir := IncludeTrailingPathDelimiter(SourceDir) + 'build' +
    DirectorySeparator + 'fpc-editor';
  if not ForceDirectories(OutDir) then
  begin
    ErrorText := 'Не вдалося створити каталог результатів: ' + OutDir;
    Exit;
  end;

  Compiler := GetEnvironmentVariable('FPC');
  if Compiler = '' then Compiler := 'fpc';

  Params := TStringList.Create;
  try
    Params.Add('-Mobjfpc');
    Params.Add('-Sh');
    Params.Add('-O2');
    Params.Add('-vewn');
    AddUnitSearchPath(SourceDir, Params);
    Root := GetCurrentDir;
    AddUnitSearchPath(IncludeTrailingPathDelimiter(Root) + 'ui' + DirectorySeparator + 'src', Params);
    AddUnitSearchPath(IncludeTrailingPathDelimiter(Root) + 'src', Params);
    Params.Add('-FU' + OutDir);
    Params.Add('-FE' + OutDir);
    Params.Add(AbsSource);
    SetLength(Args, Params.Count);
    for I := 0 to Params.Count - 1 do
      Args[I] := Params[I];
    FpcHostStartCommand(Compiler, Args, SourceDir, ErrorText);
    { FPC may report helper units by a path relative to -Fu, not the main file. }
    AddBuildSearchPath(SourceDir);
    AddBuildSearchPath(Root);
    AddBuildSearchPath(IncludeTrailingPathDelimiter(Root) + 'ui' + DirectorySeparator + 'src');
    AddBuildSearchPath(IncludeTrailingPathDelimiter(Root) + 'src');
  finally
    Params.Free;
  end;
end;

function FpcHostActive: Boolean;
begin
  Result := BuildProcess <> nil;
end;

function StripLineEnd(const S: string): string;
begin
  Result := S;
  while (Result <> '') and ((Result[Length(Result)] = #13) or
        (Result[Length(Result)] = #10)) do
    Delete(Result, Length(Result), 1);
end;

function FpcHostPoll(out Line: string; out Finished: Boolean; out ExitCode: LongInt): Boolean;
var
  N, K: LongInt;
  Chunk: string;
begin
  Line := '';
  Finished := False;
  ExitCode := -1;
  Result := False;
  if BuildProcess = nil then
  begin
    Finished := True;
    Exit;
  end;

  { Читаємо лише байти, які вже лежать у pipe. Read більшого обсягу тут заблокував
    би UI до наступного виводу компілятора. }
  try
    while BuildProcess.Output.NumBytesAvailable > 0 do
    begin
      N := BuildProcess.Output.NumBytesAvailable;
      if N > 8192 then N := 8192;
      if N <= 0 then Break;
      SetLength(Chunk, N);
      N := BuildProcess.Output.Read(Chunk[1], N);
      if N <= 0 then Break;
      SetLength(Chunk, N);
      OutputBuffer := OutputBuffer + Chunk;
    end;
  except
    { Після завершення процесу pipe може закритися між перевіркою й читанням. }
  end;

  K := Pos(#10, OutputBuffer);
  if K > 0 then
  begin
    Line := StripLineEnd(Copy(OutputBuffer, 1, K - 1));
    Delete(OutputBuffer, 1, K);
    Exit(True);
  end;

  if not BuildProcess.Running then
  begin
    if OutputBuffer <> '' then
    begin
      Line := StripLineEnd(OutputBuffer);
      OutputBuffer := '';
      Exit(True);
    end;
    ExitCode := BuildProcess.ExitCode;
    CompletedCancelled := Cancelled;
    Finished := True;
    FreeAndNil(BuildProcess);
  end;
end;

procedure FpcHostCancel;
begin
  if BuildProcess = nil then Exit;
  Cancelled := True;
  if BuildProcess.Running then
    BuildProcess.Terminate(130);
end;

function FpcHostWasCancelled: Boolean;
begin
  Result := CompletedCancelled;
end;

finalization
  if BuildProcess <> nil then
  begin
    if BuildProcess.Running then
      BuildProcess.Terminate(130);
    FreeAndNil(BuildProcess);
  end;

end.
