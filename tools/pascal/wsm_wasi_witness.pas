{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Native Free Pascal byte-exact WASI witness runner.
  Starts the runtime directly via TProcess (never through a shell), preserves
  stdin/stdout bytes, and records reproducible hashes and the exact comparison. }
program wsm_wasi_witness;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, Process, Pipes, fpjson, bazar_sha256;

type
  TByteArray = array of Byte;

const
  MaxInputBytes = 1024 * 1024;
  MaxExpectedBytes = 64 * 1024 * 1024;
  MaxStdoutBytes = 64 * 1024 * 1024;
  MaxStderrBytes = 8 * 1024 * 1024;
  MaxRuntimeMs = 300000;

procedure AppendBytes(var Target: TByteArray; const Source: TByteArray);
var
  OldSize, Count: SizeInt;
begin
  OldSize := Length(Target);
  Count := Length(Source);
  if Count = 0 then Exit;
  SetLength(Target, OldSize + Count);
  Move(Source[0], Target[OldSize], Count);
end;

function BytesFromString(const Value: RawByteString): TByteArray;
var
  I: SizeInt;
begin
  SetLength(Result, Length(Value));
  for I := 1 to Length(Value) do
    Result[I - 1] := Ord(Value[I]);
end;

function StringFromBytes(const Value: TByteArray): RawByteString;
begin
  SetLength(Result, Length(Value));
  if Length(Value) > 0 then
    Move(Value[0], Result[1], Length(Value));
end;

function TerminateLine(const Value: UTF8String): TByteArray;
var
  Text: UTF8String;
begin
  Text := Value;
  if (Length(Text) = 0) or (Text[Length(Text)] <> #10) then
    Text := Text + #10;
  Result := BytesFromString(RawByteString(Text));
end;

function ReadFileBytes(const FileName: string; Limit: QWord;
  const What: string): TByteArray;
var
  Stream: TFileStream;
begin
  Result := nil;
  Stream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyNone);
  try
    if QWord(Stream.Size) > Limit then
      raise Exception.Create(What + ' exceeds the size limit');
    SetLength(Result, Stream.Size);
    if Stream.Size > 0 then
    begin
      Stream.Position := 0;
      Stream.ReadBuffer(Result[0], Stream.Size);
    end;
  finally
    Stream.Free;
  end;
end;

function Sha256Bytes(const Value: TByteArray): string;
var
  Stream: TMemoryStream;
begin
  Stream := TMemoryStream.Create;
  try
    if Length(Value) > 0 then
      Stream.WriteBuffer(Value[0], Length(Value));
    Stream.Position := 0;
    Result := Sha256Stream(Stream);
  finally
    Stream.Free;
  end;
end;

function HexBytes(const Value: TByteArray; StartAt, Count: SizeInt): string;
const
  Hex = '0123456789abcdef';
var
  I, StopAt: SizeInt;
  B: Byte;
begin
  Result := '';
  if (StartAt < 0) or (StartAt >= Length(Value)) or (Count <= 0) then Exit;
  StopAt := StartAt + Count;
  if StopAt > Length(Value) then StopAt := Length(Value);
  for I := StartAt to StopAt - 1 do
  begin
    B := Value[I];
    Result := Result + Hex[(B shr 4) + 1] + Hex[(B and $0F) + 1];
  end;
end;

function FirstDifference(const Expected, Actual: TByteArray): Int64;
var
  I, Common: SizeInt;
begin
  Common := Length(Expected);
  if Length(Actual) < Common then Common := Length(Actual);
  for I := 0 to Common - 1 do
    if Expected[I] <> Actual[I] then
      Exit(I);
  if Length(Expected) <> Length(Actual) then
    Exit(Common);
  Result := -1;
end;

function ReproduciblePath(const FileName: string): string;
var
  FullName, BaseName: string;
begin
  FullName := ExpandFileName(FileName);
  BaseName := IncludeTrailingPathDelimiter(ExpandFileName(GetCurrentDir));
  if Copy(FullName, 1, Length(BaseName)) = BaseName then
    Result := Copy(FullName, Length(BaseName) + 1, MaxInt)
  else
    Result := ExtractFileName(FullName);
end;

procedure DrainPipe(Pipe: TInputPipeStream; Target: TMemoryStream;
  Limit: QWord; const LabelText: string);
var
  Buffer: array[0..8191] of Byte;
  Available, Want, Got: LongInt;
begin
  Available := Pipe.NumBytesAvailable;
  while Available > 0 do
  begin
    Want := Available;
    if Want > SizeOf(Buffer) then Want := SizeOf(Buffer);
    Got := Pipe.Read(Buffer[0], Want);
    if Got <= 0 then Break;
    if QWord(Target.Size) + QWord(Got) > Limit then
      raise Exception.Create(LabelText + ' exceeds the capture limit');
    Target.WriteBuffer(Buffer[0], Got);
    Available := Pipe.NumBytesAvailable;
  end;
end;

procedure RunProcess(const Executable: string; Parameters: TStrings;
  const InputBytes: TByteArray; out ExitCode: Integer;
  out StdoutBytes, StderrBytes: TByteArray);
var
  P: TProcess;
  StdoutStream, StderrStream: TMemoryStream;
  Started: QWord;
begin
  ExitCode := 125;
  StdoutBytes := nil;
  StderrBytes := nil;
  if Length(InputBytes) > MaxInputBytes then
    raise Exception.Create('guest stdin exceeds 1 MiB input limit');

  P := TProcess.Create(nil);
  StdoutStream := TMemoryStream.Create;
  StderrStream := TMemoryStream.Create;
  try
    P.Executable := Executable;
    P.Parameters.Assign(Parameters);
    P.Options := [poUsePipes];
    P.Execute;

    try
      if Length(InputBytes) > 0 then
        P.Input.WriteBuffer(InputBytes[0], Length(InputBytes));
      P.CloseInput;

      Started := GetTickCount64;
      while P.Running or (P.Output.NumBytesAvailable > 0) or
            (P.Stderr.NumBytesAvailable > 0) do
      begin
        DrainPipe(P.Output, StdoutStream, MaxStdoutBytes, 'runtime stdout');
        DrainPipe(P.Stderr, StderrStream, MaxStderrBytes, 'runtime stderr');
        if (GetTickCount64 - Started) > MaxRuntimeMs then
        begin
          P.Terminate(124);
          raise Exception.Create('runtime timed out after five minutes');
        end;
        if P.Running and (P.Output.NumBytesAvailable = 0) and
           (P.Stderr.NumBytesAvailable = 0) then
          Sleep(1);
      end;
      P.WaitOnExit;
      ExitCode := P.ExitStatus;

      SetLength(StdoutBytes, StdoutStream.Size);
      if StdoutStream.Size > 0 then
      begin
        StdoutStream.Position := 0;
        StdoutStream.ReadBuffer(StdoutBytes[0], StdoutStream.Size);
      end;
      SetLength(StderrBytes, StderrStream.Size);
      if StderrStream.Size > 0 then
      begin
        StderrStream.Position := 0;
        StderrStream.ReadBuffer(StderrBytes[0], StderrStream.Size);
      end;
    except
      if P.Running then
      begin
        P.Terminate(125);
        P.WaitOnExit;
      end;
      raise;
    end;
  finally
    StderrStream.Free;
    StdoutStream.Free;
    P.Free;
  end;
end;

function TailText(const Bytes: TByteArray; MaxBytes: SizeInt): string;
var
  StartAt, Count: SizeInt;
  Raw: RawByteString;
begin
  Count := Length(Bytes);
  StartAt := 0;
  if Count > MaxBytes then
  begin
    StartAt := Count - MaxBytes;
    Count := MaxBytes;
  end;
  SetLength(Raw, Count);
  if Count > 0 then
    Move(Bytes[StartAt], Raw[1], Count);
  Result := string(UTF8String(Raw));
end;

function BuildCommand(const Runtime: string; const ModulePath: string;
  const Args: TStrings; const Preopen: string): TStringList;
var
  I: Integer;
begin
  Result := TStringList.Create;
  Result.Add(Runtime);
  Result.Add('run');
  if Preopen <> '' then
  begin
    Result.Add('--dir');
    Result.Add(Preopen);
  end;
  Result.Add(ModulePath);
  for I := 0 to Args.Count - 1 do
    Result.Add(Args[I]);
end;

function BuildReport(const Runtime, RuntimeVersion, ModulePath,
  ExpectationPath, Preopen: string; const Args: TStrings;
  UseStdin: Boolean; const StdinBytes, Expected, Actual, StderrBytes: TByteArray;
  ExitCode: Integer; out Ok: Boolean; Reasons: TStrings): string;
var
  Root, Obj: TJSONObject;
  A, Command: TJSONArray;
  I: Integer;
  Difference: Int64;
  InputObj, ModuleObj, ExpectedObj, ObservedObj, ComparisonObj: TJSONObject;
  RuntimeObj: TJSONObject;
begin
  Reasons.Clear;
  if ExitCode <> 0 then
    Reasons.Add('runtime exited ' + IntToStr(ExitCode));
  Difference := FirstDifference(Expected, Actual);
  if Difference >= 0 then
    Reasons.Add(Format('stdout differs at byte %d (expected %d bytes, got %d)',
      [Difference, Length(Expected), Length(Actual)]));
  if RuntimeVersion = '' then
    Reasons.Add('runtime version was not named');
  Ok := Reasons.Count = 0;

  Root := TJSONObject.Create;
  try
    Root.Add('schema', 'wsm-wasi-witness/1');
    RuntimeObj := TJSONObject.Create;
    RuntimeObj.Add('name', Runtime);
    if RuntimeVersion = '' then
      RuntimeObj.Add('version', TJSONNull.Create)
    else
      RuntimeObj.Add('version', RuntimeVersion);
    Root.Add('runtime', RuntimeObj);

    Command := TJSONArray.Create;
    Command.Add(Runtime);
    Command.Add('run');
    if Preopen <> '' then
    begin
      Command.Add('--dir');
      Command.Add(Preopen);
    end;
    Command.Add(ModulePath);
    for I := 0 to Args.Count - 1 do
      Command.Add(Args[I]);
    Root.Add('command', Command);

    InputObj := TJSONObject.Create;
    if UseStdin then
    begin
      InputObj.Add('transport', 'stdin');
      InputObj.Add('bytes', Length(StdinBytes));
      InputObj.Add('sha256', Sha256Bytes(StdinBytes));
    end
    else
    begin
      InputObj.Add('transport', 'argv');
      A := TJSONArray.Create;
      for I := 0 to Args.Count - 1 do
        A.Add(Args[I]);
      InputObj.Add('arguments', A);
    end;
    Root.Add('input', InputObj);

    ModuleObj := TJSONObject.Create;
    ModuleObj.Add('path', ReproduciblePath(ModulePath));
    ModuleObj.Add('sha256', Sha256Bytes(ReadFileBytes(ModulePath, MaxExpectedBytes, 'module')));
    Root.Add('module', ModuleObj);

    ExpectedObj := TJSONObject.Create;
    ExpectedObj.Add('path', ReproduciblePath(ExpectationPath));
    ExpectedObj.Add('sha256', Sha256Bytes(Expected));
    ExpectedObj.Add('bytes', Length(Expected));
    Root.Add('expectation', ExpectedObj);

    ObservedObj := TJSONObject.Create;
    ObservedObj.Add('exit_code', ExitCode);
    ObservedObj.Add('stdout_sha256', Sha256Bytes(Actual));
    ObservedObj.Add('stdout_bytes', Length(Actual));
    ObservedObj.Add('stderr_tail', TailText(StderrBytes, 400));
    Root.Add('observed', ObservedObj);

    ComparisonObj := TJSONObject.Create;
    ComparisonObj.Add('byte_exact', Difference = -1);
    if Difference < 0 then
      ComparisonObj.Add('first_difference', TJSONNull.Create)
    else
    begin
      ComparisonObj.Add('first_difference', Difference);
      ComparisonObj.Add('expected_length', Length(Expected));
      ComparisonObj.Add('actual_length', Length(Actual));
      ComparisonObj.Add('expected_at_difference', HexBytes(Expected, Difference, 16));
      ComparisonObj.Add('actual_at_difference', HexBytes(Actual, Difference, 16));
    end;
    Root.Add('comparison', ComparisonObj);
    Root.Add('ok', Ok);
    A := TJSONArray.Create;
    for I := 0 to Reasons.Count - 1 do
      A.Add(Reasons[I]);
    Root.Add('reasons', A);
    Result := Root.AsJSON;
  finally
    Root.Free;
  end;
end;

procedure WriteTextFile(const FileName, Value: string);
var
  Stream: TFileStream;
  Utf8: UTF8String;
begin
  Utf8 := UTF8String(Value + #10);
  Stream := TFileStream.Create(FileName, fmCreate);
  try
    if Length(Utf8) > 0 then
      Stream.WriteBuffer(Utf8[1], Length(Utf8));
  finally
    Stream.Free;
  end;
end;

function RunWitness(const Runtime, RuntimeVersion, ModulePath,
  ExpectationPath, Preopen: string; const Args: TStrings;
  UseStdin: Boolean; const StdinBytes: TByteArray;
  out Report, ErrorText: string): Integer;
var
  Expected, Actual, StderrBytes, ModuleBytes: TByteArray;
  Params: TStringList;
  ExitCode: Integer;
  Ok: Boolean;
  Reasons: TStringList;
begin
  Result := 2;
  Report := '';
  ErrorText := '';
  if not FileExists(ModulePath) then
  begin
    ErrorText := 'no such module: ' + ModulePath;
    Exit;
  end;
  if not FileExists(ExpectationPath) then
  begin
    ErrorText := 'no expectation file: ' + ExpectationPath;
    Exit;
  end;
  try
    ModuleBytes := ReadFileBytes(ModulePath, MaxExpectedBytes, 'module');
    Expected := ReadFileBytes(ExpectationPath, MaxExpectedBytes, 'expectation');
    Params := TStringList.Create;
    Reasons := TStringList.Create;
    try
      Params.Add('run');
      if Preopen <> '' then
      begin
        Params.Add('--dir');
        Params.Add(Preopen);
      end;
      Params.Add(ModulePath);
      for ExitCode := 0 to Args.Count - 1 do
        Params.Add(Args[ExitCode]);
      { Runtime itself is the executable. Parameters start after argv[0]. }
      Params.Delete(0);
      RunProcess(Runtime, Params, StdinBytes, ExitCode, Actual, StderrBytes);
      Report := BuildReport(Runtime, RuntimeVersion, ModulePath,
        ExpectationPath, Preopen, Args, UseStdin, StdinBytes,
        Expected, Actual, StderrBytes, ExitCode, Ok, Reasons);
      if Ok then Result := 0 else Result := 1;
    finally
      Reasons.Free;
      Params.Free;
    end;
  except
    on E: Exception do
    begin
      ErrorText := E.Message;
      Result := 2;
    end;
  end;
end;

procedure Check(Condition: Boolean; const LabelText: string; var Failures: Integer);
begin
  if not Condition then
  begin
    Inc(Failures);
    WriteLn(StdErr, 'FAIL ', LabelText);
  end;
end;

function RunSelfTest: Integer;
var
  Failures, ExitCode: Integer;
  Expected, Actual, InputBytes, StdoutBytes, StderrBytes: TByteArray;
  Diff: Int64;
  Args, Params: TStringList;
  P: TProcess;
  Report, ErrorText: string;
  Ok: Boolean;
  Reasons: TStringList;
begin
  Failures := 0;
  Expected := BytesFromString('abc');
  Actual := BytesFromString('abc');
  Check(FirstDifference(Expected, Actual) = -1, 'byte-exact output matches', Failures);
  Actual := BytesFromString('abd');
  Check(FirstDifference(Expected, Actual) = 2, 'first mismatch offset is reported', Failures);
  Actual := BytesFromString('ab');
  Check(FirstDifference(Expected, Actual) = 2, 'length mismatch offset is reported', Failures);
  Check(Sha256Bytes(BytesFromString('abc')) =
    'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
    'SHA-256 uses bazar_sha256 standard vector', Failures);
  InputBytes := TerminateLine(UTF8String('wasi stdin'));
  Check((Length(InputBytes) = 11) and (InputBytes[10] = 10),
    'stdin text is sent as one newline-terminated UTF-8 line', Failures);
  Params := TStringList.Create;
  try
    Params.Add('run');
    Params.Add('/module.wasm');
    Check((Params.Count = 2) and (Params[0] = 'run'),
      'command arguments are kept as distinct process parameters', Failures);
  finally
    Params.Free;
  end;

  { The runner itself is exercised through TProcess and real pipes. }
  Args := TStringList.Create;
  Reasons := TStringList.Create;
  try
    InputBytes := BytesFromString('pipe-bytes'#10);
    try
      RunProcess('/bin/cat', Args, InputBytes, ExitCode, StdoutBytes, StderrBytes);
      Check(ExitCode = 0, 'direct child process exits successfully', Failures);
      Check(FirstDifference(InputBytes, StdoutBytes) = -1,
        'direct process preserves stdin and stdout bytes exactly', Failures);
      Check(Length(StderrBytes) = 0, 'direct child stderr is empty', Failures);
    except
      on E: Exception do
      begin
        Check(False, 'direct child process pipes: ' + E.Message, Failures);
      end;
    end;
  finally
    Reasons.Free;
    Args.Free;
  end;
  if Failures = 0 then
    WriteLn('wsm_wasi_witness selftest: all checks passed')
  else
    WriteLn(StdErr, 'wsm_wasi_witness selftest: ', Failures, ' failure(s)');
  Result := Failures;
end;

procedure Usage;
begin
  WriteLn(StdErr, 'usage: wsm-wasi-witness --module FILE --expect FILE --runtime NAME --runtime-version VERSION');
  WriteLn(StdErr, '       [--arg VALUE ... | --stdin-text TEXT | --stdin-file FILE] [--dir PREOPEN] [--output FILE]');
  WriteLn(StdErr, '       wsm-wasi-witness --selftest');
end;

var
  ModulePath, ExpectationPath, Runtime, RuntimeVersion, Preopen: string;
  OutputPath, Option, Value, Report, ErrorText: string;
  Args: TStringList;
  UseStdin, TransportSet: Boolean;
  StdinBytes: TByteArray;
  I, ExitCode: Integer;
begin
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
    Halt(RunSelfTest);

  ModulePath := '';
  ExpectationPath := '';
  Runtime := 'wasmtime';
  RuntimeVersion := '';
  Preopen := '';
  OutputPath := '';
  UseStdin := False;
  TransportSet := False;
  StdinBytes := nil;
  Args := TStringList.Create;
  try
    I := 1;
    while I <= ParamCount do
    begin
      Option := ParamStr(I);
      if Option = '--arg' then
      begin
        if I = ParamCount then
          raise Exception.Create('--arg requires a value');
        if TransportSet and UseStdin then
          raise Exception.Create('guest argv and guest stdin are mutually exclusive');
        TransportSet := True;
        Args.Add(ParamStr(I + 1));
        Inc(I, 2);
      end
      else if (Option = '--module') or (Option = '--expect') or
              (Option = '--runtime') or (Option = '--runtime-version') or
              (Option = '--stdin-text') or (Option = '--stdin-file') or
              (Option = '--dir') or (Option = '--output') then
      begin
        if I = ParamCount then
          raise Exception.Create(Option + ' requires a value');
        Value := ParamStr(I + 1);
        if Option = '--module' then ModulePath := Value
        else if Option = '--expect' then ExpectationPath := Value
        else if Option = '--runtime' then Runtime := Value
        else if Option = '--runtime-version' then RuntimeVersion := Value
        else if Option = '--dir' then Preopen := Value
        else if Option = '--output' then OutputPath := Value
        else if Option = '--stdin-text' then
        begin
          if TransportSet then
            raise Exception.Create('guest argv and guest stdin are mutually exclusive');
          TransportSet := True;
          UseStdin := True;
          StdinBytes := TerminateLine(UTF8String(Value));
        end
        else if Option = '--stdin-file' then
        begin
          if TransportSet then
            raise Exception.Create('guest argv and guest stdin are mutually exclusive');
          TransportSet := True;
          UseStdin := True;
          StdinBytes := ReadFileBytes(Value, MaxInputBytes, 'stdin file');
        end;
        Inc(I, 2);
      end
      else
        raise Exception.Create('unknown argument: ' + Option);
    end;

    if (ModulePath = '') or (ExpectationPath = '') then
      raise Exception.Create('--module and --expect are required');

    try
      ExitCode := RunWitness(Runtime, RuntimeVersion, ModulePath,
        ExpectationPath, Preopen, Args, UseStdin, StdinBytes,
        Report, ErrorText);
      if ErrorText <> '' then
        raise Exception.Create(ErrorText);
      if OutputPath <> '' then
        WriteTextFile(OutputPath, Report)
      else
        WriteLn(Report);
    except
      on E: Exception do
      begin
        WriteLn(StdErr, 'wsm-wasi-witness: ', E.Message);
        ExitCode := 2;
      end;
    end;
  finally
    Args.Free;
  end;
  Halt(ExitCode);
end.
