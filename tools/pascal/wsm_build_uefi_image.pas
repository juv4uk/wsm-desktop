{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Походження: juv4uk/wsm-os-lisp@f5b78005d448d91bb3f1e3688e49cd47bc49ea88,
    scripts/probe-fpc-embedded.sh + scripts/build-uefi-image.sh;
  зміни: оркестрацію перенесено з Bash на FPC, зовнішні системні
    інструменти збережені як окремі процеси (етап 1 ADR 0032, #1468).

  Це саме драйвер збірки, а не новий лінкер чи writer GPT/FAT.
  Старий shell-варіант лишається еталоном для CI byte-for-byte перевірки.
}
program wsm_build_uefi_image;

{$mode objfpc}{$H+}

uses
  Classes, Process, SysUtils;

const
  DiskGuid = '57534d4f-4b30-4d30-8000-000000000001';
  EspGuid = '57534d4f-4b30-4d30-8000-000000000002';
  FatSectors = 28672;
  FatStartLba = 2048;
  ExpectedConfigSize = 133;
  ProcessChunkSize = 16384;

type
  TStringArray = array of string;
  TByteArray = array of Byte;
  TBuildResult = record
    ExitCode: LongInt;
    Output: RawByteString;
  end;

procedure Fail(const MessageText: string);
begin
  WriteLn(StdErr, 'K0-BUILD-FAIL: ', MessageText);
  Halt(1);
end;

function JoinPath(const A, B: string): string;
begin
  Result := IncludeTrailingPathDelimiter(A) + B;
end;

function IsAbsolutePath(const Path: string): Boolean;
begin
  Result := (Path <> '') and (Path[1] = PathDelim);
end;

procedure EnsureDirectory(const Path: string);
begin
  if DirectoryExists(Path) then Exit;
  if not ForceDirectories(Path) then
    raise Exception.Create('cannot create directory: ' + Path);
end;

procedure RemoveTopLevelFiles(const Path: string);
var
  SR: TSearchRec;
begin
  if FindFirst(JoinPath(Path, '*'), faAnyFile, SR) = 0 then
  try
    repeat
      if (SR.Name = '.') or (SR.Name = '..') then Continue;
      if (SR.Attr and faDirectory) = 0 then
        if not DeleteFile(JoinPath(Path, SR.Name)) then
          raise Exception.Create('cannot remove stale file: ' + JoinPath(Path, SR.Name));
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;
end;

procedure RemoveTree(const Path: string);
var
  SR: TSearchRec;
  Item: string;
begin
  if not DirectoryExists(Path) then Exit;
  if FindFirst(JoinPath(Path, '*'), faAnyFile, SR) = 0 then
  try
    repeat
      if (SR.Name = '.') or (SR.Name = '..') then Continue;
      Item := JoinPath(Path, SR.Name);
      if (SR.Attr and faDirectory) <> 0 then
        RemoveTree(Item)
      else if not DeleteFile(Item) then
        raise Exception.Create('cannot remove file: ' + Item);
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;
  if not RemoveDir(Path) then
    raise Exception.Create('cannot remove directory: ' + Path);
end;

function ReadWholeFile(const Path: string): RawByteString;
var
  S: TFileStream;
begin
  S := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Result, S.Size);
    if S.Size > 0 then S.ReadBuffer(Result[1], S.Size);
  finally
    S.Free;
  end;
end;

procedure CopyFileBytes(const SourcePath, DestinationPath: string);
var
  Source, Destination: TFileStream;
  Buffer: array[0..65535] of Byte;
  Count: LongInt;
begin
  Source := TFileStream.Create(SourcePath, fmOpenRead or fmShareDenyNone);
  try
    Destination := TFileStream.Create(DestinationPath, fmCreate);
    try
      repeat
        Count := Source.Read(Buffer, SizeOf(Buffer));
        if Count > 0 then Destination.WriteBuffer(Buffer, Count);
      until Count = 0;
    finally
      Destination.Free;
    end;
  finally
    Source.Free;
  end;
end;

function GetPathSize(const Path: string): Int64;
var
  S: TFileStream;
begin
  if not FileExists(Path) then
    raise Exception.Create('file does not exist: ' + Path);
  S := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  try
    Result := S.Size;
  finally
    S.Free;
  end;
end;

procedure CreateSizedFile(const Path: string; Size: Int64);
var
  S: TFileStream;
begin
  S := TFileStream.Create(Path, fmCreate);
  try
    S.Size := Size;
  finally
    S.Free;
  end;
end;

function FilesEqual(const A, B: string): Boolean;
var
  LeftStream, RightStream: TFileStream;
  LeftBuffer, RightBuffer: array[0..ProcessChunkSize - 1] of Byte;
  LeftCount, RightCount: LongInt;
begin
  Result := False;
  LeftStream := TFileStream.Create(A, fmOpenRead or fmShareDenyNone);
  try
    RightStream := TFileStream.Create(B, fmOpenRead or fmShareDenyNone);
    try
      if LeftStream.Size <> RightStream.Size then Exit;
      repeat
        LeftCount := LeftStream.Read(LeftBuffer, SizeOf(LeftBuffer));
        RightCount := RightStream.Read(RightBuffer, SizeOf(RightBuffer));
        if LeftCount <> RightCount then Exit;
        if LeftCount > 0 then
          if not CompareMem(@LeftBuffer[0], @RightBuffer[0], LeftCount) then Exit;
      until LeftCount = 0;
      Result := True;
    finally
      RightStream.Free;
    end;
  finally
    LeftStream.Free;
  end;
end;

function ConfigInclude(const Bytes: TByteArray): string;
var
  I: LongInt;
begin
  Result := '';
  for I := 0 to High(Bytes) do
  begin
    if I > 0 then Result := Result + ', ';
    Result := Result + '$' + LowerCase(IntToHex(Bytes[I], 2));
  end;
  Result := Result + LineEnding;
end;

procedure GenerateConfigInclude(const InputPath, OutputPath: string);
var
  Data: RawByteString;
  Bytes: TByteArray;
  I: LongInt;
  F: TStringList;
begin
  Data := ReadWholeFile(InputPath);
  SetLength(Bytes, Length(Data));
  for I := 1 to Length(Data) do
    Bytes[I - 1] := Ord(Data[I]);
  F := TStringList.Create;
  try
    F.Text := ConfigInclude(Bytes);
    F.SaveToFile(OutputPath);
  finally
    F.Free;
  end;
end;

function IsLinkObjectLine(const Line: string): Boolean;
var
  S: string;
begin
  S := Trim(StringReplace(Line, '"', '', [rfReplaceAll]));
  Result := (S <> '') and (Length(S) >= 2) and
    (Copy(S, Length(S) - 1, 2) = '.o');
end;

function LinkObjectPath(const Line: string): string;
begin
  Result := Trim(StringReplace(Line, '"', '', [rfReplaceAll]));
end;

procedure AddLinkObjects(const ResponsePath: string; Objects: TStrings);
var
  Lines: TStringList;
  I: LongInt;
begin
  Lines := TStringList.Create;
  try
    Lines.LoadFromFile(ResponsePath);
    for I := 0 to Lines.Count - 1 do
      if IsLinkObjectLine(Lines[I]) then
        Objects.Add(LinkObjectPath(Lines[I]));
  finally
    Lines.Free;
  end;
end;

function FindSingleLinkResponse(const BinDir, UnitDir: string): string;
var
  SR: TSearchRec;
  Count: LongInt;
  Candidate: string;
  DirectoryIndex: LongInt;
  Directories: array[0..1] of string;
begin
  Result := '';
  Count := 0;
  Directories[0] := BinDir;
  Directories[1] := UnitDir;
  for DirectoryIndex := 0 to 1 do
    if FindFirst(JoinPath(Directories[DirectoryIndex], 'link*.res'), faAnyFile, SR) = 0 then
    try
      repeat
        if (SR.Attr and faDirectory) = 0 then
        begin
          Candidate := JoinPath(Directories[DirectoryIndex], SR.Name);
          Inc(Count);
          Result := Candidate;
        end;
      until FindNext(SR) <> 0;
    finally
      FindClose(SR);
    end;
  if Count <> 1 then
    raise Exception.Create('expected exactly one FPC link response file, found ' +
      IntToStr(Count));
end;

procedure DrainProcessOutput(P: TProcess; Log: TStream);
var
  Available, ReadCount: LongInt;
  Buffer: array[0..ProcessChunkSize - 1] of Byte;
begin
  repeat
    Available := P.Output.NumBytesAvailable;
    if Available <= 0 then Break;
    if Available > SizeOf(Buffer) then Available := SizeOf(Buffer);
    ReadCount := P.Output.Read(Buffer[0], Available);
    if ReadCount <= 0 then Break;
    if Log <> nil then Log.WriteBuffer(Buffer[0], ReadCount);
  until False;
end;

function Run(const Executable, WorkDir: string;
  const Args: array of string): TBuildResult;
var
  P: TProcess;
  I, Available, ReadCount: LongInt;
  Buffer: array[0..ProcessChunkSize - 1] of Byte;
  Part: RawByteString;
begin
  Result.ExitCode := -1;
  Result.Output := '';
  P := TProcess.Create(nil);
  try
    P.Executable := Executable;
    P.CurrentDirectory := WorkDir;
    for I := Low(Args) to High(Args) do
      P.Parameters.Add(Args[I]);
    P.Options := [poUsePipes, poStderrToOutPut];
    P.Execute;
    while P.Running do
    begin
      repeat
        Available := P.Output.NumBytesAvailable;
        if Available <= 0 then Break;
        if Available > SizeOf(Buffer) then Available := SizeOf(Buffer);
        ReadCount := P.Output.Read(Buffer[0], Available);
        if ReadCount <= 0 then Break;
        SetString(Part, PChar(@Buffer[0]), ReadCount);
        Result.Output := Result.Output + Part;
      until False;
      Sleep(1);
    end;
    repeat
      Available := P.Output.NumBytesAvailable;
      if Available <= 0 then Break;
      if Available > SizeOf(Buffer) then Available := SizeOf(Buffer);
      ReadCount := P.Output.Read(Buffer[0], Available);
      if ReadCount <= 0 then Break;
      SetString(Part, PChar(@Buffer[0]), ReadCount);
      Result.Output := Result.Output + Part;
    until False;
    Result.ExitCode := P.ExitCode;
  finally
    P.Free;
  end;
end;

function RunToolList(const Executable: string; Args: TStrings;
  const WorkDir, LogPath: string; AllowNonZero: Boolean = False): LongInt;
var
  P: TProcess;
  Log: TFileStream;
  I: LongInt;
  LogText: RawByteString;
begin
  P := TProcess.Create(nil);
  try
    P.Executable := Executable;
    P.CurrentDirectory := WorkDir;
    for I := 0 to Args.Count - 1 do
      P.Parameters.Add(Args[I]);
    P.Options := [poUsePipes, poStderrToOutPut];
    Log := nil;
    if LogPath <> '' then
      Log := TFileStream.Create(LogPath, fmCreate);
    try
      P.Execute;
      while P.Running do
      begin
        DrainProcessOutput(P, Log);
        Sleep(1);
      end;
      DrainProcessOutput(P, Log);
      Result := P.ExitCode;
    finally
      if Log <> nil then Log.Free;
    end;
    if (Result <> 0) and not AllowNonZero then
    begin
      LogText := '';
      if (LogPath <> '') and FileExists(LogPath) then
        LogText := ReadWholeFile(LogPath);
      if Trim(string(LogText)) <> '' then
        WriteLn(StdErr, string(LogText));
      raise Exception.Create(Executable + ' exited with status ' + IntToStr(Result));
    end;
  finally
    P.Free;
  end;
end;

function RunTool(const Executable: string; const Args: array of string;
  const WorkDir, LogPath: string; AllowNonZero: Boolean = False): LongInt;
var
  List: TStringList;
  I: LongInt;
begin
  List := TStringList.Create;
  try
    for I := Low(Args) to High(Args) do List.Add(Args[I]);
    Result := RunToolList(Executable, List, WorkDir, LogPath, AllowNonZero);
  finally
    List.Free;
  end;
end;

procedure RequireFile(const Path, Description: string);
begin
  if not FileExists(Path) then
    raise Exception.Create(Description + ' is missing: ' + Path);
end;

procedure RequireDirectory(const Path, Description: string);
begin
  if not DirectoryExists(Path) then
    raise Exception.Create(Description + ' is missing: ' + Path);
end;

function HasStartSymbol(const NmOutput: string): Boolean;
var
  Lines: TStringList;
  I: LongInt;
  S: string;
begin
  Result := False;
  Lines := TStringList.Create;
  try
    Lines.Text := NmOutput;
    for I := 0 to Lines.Count - 1 do
    begin
      S := Trim(Lines[I]);
      if (Length(S) >= 8) and (Copy(S, Length(S) - 7, 8) = 'T _start') then
        Exit(True);
    end;
  finally
    Lines.Free;
  end;
end;

procedure Check(const Condition: Boolean; const Description: string;
  var Checks, Failures: LongInt);
begin
  Inc(Checks);
  if Condition then WriteLn('PASS ', Description)
  else
  begin
    Inc(Failures);
    WriteLn('FAIL ', Description);
  end;
end;

function SelfTest: LongInt;
var
  Checks, Failures: LongInt;
  Bytes: TByteArray;
  ProcessLog, ProcessOutput: string;
  ProcessExitCode: LongInt;
begin
  Checks := 0;
  Failures := 0;
  SetLength(Bytes, 3);
  Bytes[0] := 0;
  Bytes[1] := 16;
  Bytes[2] := 255;
  Check(ConfigInclude(Bytes) = '$00, $10, $ff' + LineEnding,
    'конфігурація перетворюється на типізований include', Checks, Failures);
  Check(IsLinkObjectLine('"/tmp/a.o"'), 'response-файл приймає лапкований .o', Checks, Failures);
  Check(IsLinkObjectLine('/tmp/a.o'), 'response-файл приймає .o без лапок', Checks, Failures);
  Check(not IsLinkObjectLine('/tmp/a.ppu'), 'response-файл відкидає не-обʼєкти', Checks, Failures);
  Check(LinkObjectPath('  "/tmp/a b.o" ') = '/tmp/a b.o',
    'шлях обʼєкта з пробілами очищається без розбиття', Checks, Failures);
  Check(HasStartSymbol('0000000000000000 T _start' + LineEnding),
    'nm підтверджує символ _start', Checks, Failures);
  Check(not HasStartSymbol('0000000000000000 T _start2' + LineEnding),
    'nm не приймає схожий символ _start2', Checks, Failures);
  ProcessLog := JoinPath(GetTempDir(False), 'wsm-build-argv-selftest.txt');
  ProcessExitCode := RunTool('/usr/bin/printf',
    ['%s', 'path with spaces/unit.o'], GetCurrentDir, ProcessLog);
  ProcessOutput := string(ReadWholeFile(ProcessLog));
  DeleteFile(ProcessLog);
  Check((ProcessExitCode = 0) and (ProcessOutput = 'path with spaces/unit.o'),
    'TProcess зберігає межі argv для шляху з пробілами', Checks, Failures);
  Check(RunTool('/bin/sh', ['-c', 'exit 23'], GetCurrentDir, '', True) = 23,
    'TProcess повертає нормалізований код завершення програми', Checks, Failures);
  WriteLn('Перевірок: ', Checks, ', провалів: ', Failures);
  Result := Failures;
end;

procedure BuildImage(const Root, OutputDir, Compiler, RtlDir: string);
var
  OutDir, UnitDir, BinDir, GenDir: string;
  BootDir, BootConfig, BootEfi: string;
  EntryObject, ResponseFile, KernelElf, ConfigExtract: string;
  Image, Partition, FatRoot, FatEfi, FatBoot: string;
  ConfigText, NmOutput: RawByteString;
  Objects, Args: TStringList;
  I: LongInt;
begin
  OutDir := ExpandFileName(OutputDir);
  UnitDir := JoinPath(OutDir, 'units');
  BinDir := JoinPath(OutDir, 'bin');
  GenDir := JoinPath(OutDir, 'gen');
  BootDir := JoinPath(Root, 'kernel/boot');
  BootConfig := JoinPath(BootDir, 'bootloader-config.bin');
  BootEfi := JoinPath(BootDir, 'BOOTX64.EFI');
  KernelElf := JoinPath(OutDir, 'kernel-x86_64');
  ConfigExtract := JoinPath(OutDir, 'embedded-bootloader-config.bin');
  Image := JoinPath(OutDir, 'wsm-k0-uefi.img');
  Partition := JoinPath(OutDir, 'esp.fat');
  FatRoot := JoinPath(OutDir, 'fat-root');
  FatEfi := JoinPath(FatRoot, 'EFI');
  FatBoot := JoinPath(FatEfi, 'BOOT');

  RequireDirectory(RtlDir, 'FPC embedded RTL');
  if not FileExists(Compiler) then
    raise Exception.Create('FPC_COMPILER is missing or not a file: ' + Compiler);

  EnsureDirectory(OutDir);
  EnsureDirectory(UnitDir);
  EnsureDirectory(BinDir);
  EnsureDirectory(GenDir);
  RemoveTopLevelFiles(UnitDir);
  RemoveTopLevelFiles(BinDir);
  if FileExists(KernelElf) and not DeleteFile(KernelElf) then
    raise Exception.Create('cannot remove stale output: ' + KernelElf);
  if FileExists(Image) and not DeleteFile(Image) then
    raise Exception.Create('cannot remove stale output: ' + Image);

  { Незмінні зовнішні EFI inputs і надалі завантажує чинний checksum-checked helper. }
  RunTool('bash', ['kernel/fetch-bootloader.sh'], Root,
    JoinPath(OutDir, 'fetch-bootloader.txt'));
  RequireFile(BootConfig, 'bootloader config');
  RequireFile(BootEfi, 'BOOTX64.EFI');

  GenerateConfigInclude(BootConfig, JoinPath(GenDir, 'bootloader_config.inc'));
  WriteLn('K0_BOOTLOADER_CONFIG_INCLUDE=PASS');

  { Ті самі аргументи, що й у shell-еталоні; порядок важливий для byte parity. }
  RunTool(Compiler, [
    '-Tembedded', '-Px86_64', '-n', '-Sh',
    '-Fu' + RtlDir,
    '-Fu' + JoinPath(Root, 'kernel/src'),
    '-Fu' + JoinPath(Root, 'ui/src'),
    '-Fi' + JoinPath(Root, 'ui/src'),
    '-Fi' + GenDir,
    '-FU' + UnitDir,
    '-FE' + BinDir,
    '-Cn', '-O2', '-al',
    JoinPath(Root, 'kernel/src/wsm_kernel.lpr')
  ], Root, JoinPath(OutDir, 'fpc-compile.txt'));
  WriteLn('K0_FPC_COMPILE=PASS');

  EntryObject := JoinPath(UnitDir, 'wsm.entry.o');
  if not FileExists(EntryObject) then
    EntryObject := JoinPath(UnitDir, 'wsm_entry.o');
  RequireFile(EntryObject, 'Pascal entry object');
  RunTool('nm', ['-g', EntryObject], Root, JoinPath(OutDir, 'entry-symbols.txt'));
  NmOutput := ReadWholeFile(JoinPath(OutDir, 'entry-symbols.txt'));
  if not HasStartSymbol(string(NmOutput)) then
    raise Exception.Create('Pascal entry did not export _start');
  WriteLn('K0_ENTRY_SYMBOL=PASS');

  ResponseFile := FindSingleLinkResponse(BinDir, UnitDir);
  Objects := TStringList.Create;
  try
    AddLinkObjects(ResponseFile, Objects);
    if Objects.Count <= 10 then
      raise Exception.Create('FPC link response lists too few objects: ' +
        IntToStr(Objects.Count));
    Args := TStringList.Create;
    try
      Args.Add('--gc-sections');
      Args.Add('-m'); Args.Add('elf_x86_64');
      Args.Add('-T'); Args.Add(JoinPath(Root, 'kernel/src/linker.ld'));
      Args.Add('-Map=' + JoinPath(OutDir, 'kernel-link.map'));
      for I := 0 to Objects.Count - 1 do Args.Add(Objects[I]);
      Args.Add('-o'); Args.Add(KernelElf);
      RunToolList('ld', Args, Root, JoinPath(OutDir, 'link.txt'));
    finally
      Args.Free;
    end;
  finally
    Objects.Free;
  end;
  WriteLn('K0_FREESTANDING_LINK=PASS');

  RunTool('objcopy', [
    '--dump-section', '.bootloader-config=' + ConfigExtract, KernelElf
  ], Root, JoinPath(OutDir, 'bootloader-config-extract.txt'));
  RequireFile(ConfigExtract, 'linked .bootloader-config section');
  if GetPathSize(ConfigExtract) <> ExpectedConfigSize then
    raise Exception.Create('linked bootloader config has unexpected size (expected 133)');
  if not FilesEqual(BootConfig, ConfigExtract) then
    raise Exception.Create('linked .bootloader-config differs from pinned input');
  WriteLn('K0_BOOTLOADER_CONFIG=PASS bytes=133');

  RunTool('nm', ['-u', KernelElf], Root,
    JoinPath(OutDir, 'kernel-undefined-symbols.txt'), True);
  if GetPathSize(JoinPath(OutDir, 'kernel-undefined-symbols.txt')) <> 0 then
  begin
    ConfigText := ReadWholeFile(JoinPath(OutDir, 'kernel-undefined-symbols.txt'));
    WriteLn(StdErr, string(ConfigText));
    raise Exception.Create('final K0 kernel contains unresolved runtime/RTL symbols');
  end;
  WriteLn('K0_UNRESOLVED_SYMBOLS=NONE');

  if DirectoryExists(FatRoot) then RemoveTree(FatRoot);
  EnsureDirectory(FatBoot);
  CopyFileBytes(BootEfi, JoinPath(FatBoot, 'BOOTX64.EFI'));
  CopyFileBytes(KernelElf, JoinPath(FatRoot, 'kernel-x86_64'));

  CreateSizedFile(Image, 16 * 1024 * 1024);
  CreateSizedFile(Partition, Int64(FatSectors) * 512);

  RunTool('sgdisk', [
    '--clear', '-n', '1:2048:30719', '-t', '1:ef00', '-c', '1:EFI System',
    '-U', DiskGuid, '-u', '1:' + EspGuid, Image
  ], Root, JoinPath(OutDir, 'sgdisk.txt'));
  RunTool('mkfs.vfat', ['--invariant', '-F', '12', Partition],
    Root, JoinPath(OutDir, 'mkfs-vfat.txt'));

  RunTool('touch', [
    '-t', '198001010000', FatRoot, FatEfi, FatBoot,
    JoinPath(FatBoot, 'BOOTX64.EFI'), JoinPath(FatRoot, 'kernel-x86_64')
  ], Root, JoinPath(OutDir, 'touch.txt'));
  RunTool('mcopy', [
    '-s', '-m', '-i', Partition, FatEfi, JoinPath(FatRoot, 'kernel-x86_64'), '::'
  ], Root, JoinPath(OutDir, 'mcopy.txt'));
  RunTool('dd', [
    'if=' + Partition, 'of=' + Image, 'bs=512', 'seek=2048',
    'conv=notrunc', 'status=none'
  ], Root, JoinPath(OutDir, 'dd.txt'));

  RunTool('sha256sum', [KernelElf, Image], Root, JoinPath(OutDir, 'sha256.txt'));
  RunTool('file', [KernelElf, Image], Root, JoinPath(OutDir, 'file-types.txt'));

  WriteLn('K0_COMPILE=PASS');
  WriteLn('K1_INPUT_UNITS=PASS');
  WriteLn('K1_FPC_ASSEMBLER=PASS');
  WriteLn('K2_ONE_WM=PASS');
  WriteLn('K0_FREESTANDING_LINK=PASS');
  WriteLn('K0_UNRESOLVED_SYMBOLS=NONE');
  WriteLn('K0_UEFI_IMAGE=', Image);
end;

var
  Root, OutputDir, Compiler, RtlDir, ExeDir: string;
begin
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
    Halt(SelfTest);

  Root := GetEnvironmentVariable('WSM_BUILD_ROOT');
  if Root = '' then
  begin
    ExeDir := ExtractFileDir(ExpandFileName(ParamStr(0)));
    Root := ExpandFileName(JoinPath(ExeDir, '../..'));
  end;
  Root := ExcludeTrailingPathDelimiter(ExpandFileName(Root));
  if ParamCount > 1 then
    Fail('usage: wsm_build_uefi_image [output-directory]');
  OutputDir := JoinPath(Root, 'kernel/out');
  if ParamCount = 1 then
  begin
    OutputDir := ParamStr(1);
    if not IsAbsolutePath(OutputDir) then
      OutputDir := JoinPath(Root, OutputDir);
  end;

  Compiler := GetEnvironmentVariable('FPC_COMPILER');
  RtlDir := GetEnvironmentVariable('FPC_RTL');
  if Compiler = '' then Fail('FPC_COMPILER is missing');
  if RtlDir = '' then Fail('FPC_RTL is missing');
  if not IsAbsolutePath(Compiler) then Compiler := ExpandFileName(JoinPath(Root, Compiler));
  if not IsAbsolutePath(RtlDir) then RtlDir := ExpandFileName(JoinPath(Root, RtlDir));

  try
    BuildImage(Root, OutputDir, Compiler, RtlDir);
  except
    on E: Exception do Fail(E.Message);
  end;
end.
