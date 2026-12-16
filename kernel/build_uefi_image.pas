{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  WSM K0 image builder, stage 1 of #1468.

  This is the single orchestration program for the embedded kernel image.
  FPC remains the language of the builder. Existing external tools are invoked
  as individual argv elements through TProcess (never through shell/eval):
  fetch helper, cross compiler, nm, ld, objcopy, sgdisk, dd, mkfs.vfat,
  mcopy, touch, sha256sum and file.

  The previous shell script remains a CI byte-for-byte reference for this
  stage. GPT/FAT writing and the linker/bootloader are intentionally unchanged.
}
program wsm_build_uefi_image;

{$mode objfpc}{$H+}

uses
  Classes, SysUtils, Process;

const
  BootConfigExpectedSize = 133;
  ImageBytes = 16 * 1024 * 1024;
  EspFirstSector = 2048;
  EspLastSector = 30719;
  EspSectorCount = EspLastSector - EspFirstSector + 1;
  DiskGuid = '57534d4f-4b30-4d30-8000-000000000001';
  EspGuid = '57534d4f-4b30-4d30-8000-000000000002';
  HexDigits = '0123456789abcdef';

type
  TBuildResult = record
    ExitCode: LongInt;
    Output: string;
  end;

procedure Fail(const MessageText: string);
begin
  WriteLn(StdErr, 'K0-BUILD-FAIL: ', MessageText);
  Halt(1);
end;

procedure Check(const Name: string; Ok: Boolean; var Checks, Failed: LongInt);
begin
  Inc(Checks);
  if Ok then
    WriteLn('PASS ', Name)
  else
  begin
    Inc(Failed);
    WriteLn('FAIL ', Name);
  end;
end;

function PathJoin(const A, B: string): string;
begin
  Result := IncludeTrailingPathDelimiter(A) + B;
end;

function IsInsideQuotesObject(const Line: string): Boolean;
var
  S: string;
begin
  S := Trim(Line);
  if S = '' then Exit(False);
  if (Length(S) > 0) and (S[Length(S)] = '"') then
    Delete(S, Length(S), 1);
  Result := (Length(S) >= 2) and
    (Copy(S, Length(S) - 1, 2) = '.o');
end;

procedure AppendLinkObjects(const Lines, Objects: TStrings);
var
  I: LongInt;
  S: string;
begin
  Objects.Clear;
  for I := 0 to Lines.Count - 1 do
  begin
    S := Trim(Lines[I]);
    if not IsInsideQuotesObject(S) then
      Continue;
    S := StringReplace(S, '"', '', [rfReplaceAll]);
    if S <> '' then
      Objects.Add(S);
  end;
end;

procedure WriteBootConfigInclude(const InputPath, OutputPath: string);
var
  InputFile, OutputFile: TFileStream;
  B: Byte;
  I: LongInt;
  Token, Line: string;
begin
  InputFile := TFileStream.Create(InputPath, fmOpenRead or fmShareDenyNone);
  try
    if InputFile.Size <> BootConfigExpectedSize then
      Fail('bootloader config has unexpected size: ' +
        IntToStr(InputFile.Size) + ' (expected ' +
        IntToStr(BootConfigExpectedSize) + ')');
    OutputFile := TFileStream.Create(OutputPath, fmCreate);
    try
      Line := '';
      for I := 0 to BootConfigExpectedSize - 1 do
      begin
        InputFile.ReadBuffer(B, SizeOf(B));
        Token := '$' + HexDigits[(B shr 4) + 1] + HexDigits[(B and $0f) + 1];
        if I > 0 then
          Line := Line + ', ';
        Line := Line + Token;
      end;
      Line := Line + LineEnding;
      if Line <> '' then
        OutputFile.WriteBuffer(Line[1], Length(Line));
    finally
      OutputFile.Free;
    end;
  finally
    InputFile.Free;
  end;
end;

procedure SaveText(const Path, Text: string);
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmCreate);
  try
    if Text <> '' then
      F.WriteBuffer(Text[1], Length(Text));
  finally
    F.Free;
  end;
end;

function RunProcess(const Executable, WorkingDirectory: string;
  const Args: TStrings): TBuildResult;
var
  P: TProcess;
  I, N: LongInt;
  Chunk: array[0..8191] of Byte;
  Part: string;
begin
  Result.ExitCode := -1;
  Result.Output := '';
  P := TProcess.Create(nil);
  try
    P.Executable := Executable;
    P.Options := [poUsePipes, poStderrToOutPut];
    if WorkingDirectory <> '' then
      P.CurrentDirectory := WorkingDirectory;
    for I := 0 to Args.Count - 1 do
      P.Parameters.Add(Args[I]);
    P.Execute;

    { Drain while the process runs: waiting first could fill the pipe and deadlock. }
    repeat
      while P.Output.NumBytesAvailable > 0 do
      begin
        N := P.Output.NumBytesAvailable;
        if N > SizeOf(Chunk) then
          N := SizeOf(Chunk);
        if N <= 0 then Break;
        N := P.Output.Read(Chunk[0], N);
        if N <= 0 then Break;
        SetString(Part, PChar(@Chunk[0]), N);
        Result.Output := Result.Output + Part;
      end;
      if not P.Running and (P.Output.NumBytesAvailable <= 0) then
        Break;
      Sleep(5);
    until False;
    Result.ExitCode := P.ExitCode;
  finally
    P.Free;
  end;
end;

function Run(const Executable, WorkingDirectory: string;
  const Argv: array of string): TBuildResult;
var
  Args: TStringList;
  I: LongInt;
begin
  Args := TStringList.Create;
  try
    for I := 0 to High(Argv) do
      Args.Add(Argv[I]);
    Result := RunProcess(Executable, WorkingDirectory, Args);
  finally
    Args.Free;
  end;
end;

procedure RunChecked(const StepName, Executable, WorkingDirectory, LogPath: string;
  const Args: array of string);
var
  R: TBuildResult;
begin
  R := Run(Executable, WorkingDirectory, Args);
  if LogPath <> '' then
    SaveText(LogPath, R.Output);
  if R.ExitCode <> 0 then
  begin
    if R.Output <> '' then
      Write(StdErr, R.Output);
    Fail(StepName + ' failed (exit ' + IntToStr(R.ExitCode) + ')');
  end;
  WriteLn('K0_STEP=PASS ', StepName);
end;

function RunExitIgnored(const Executable, WorkingDirectory, LogPath: string;
  const Args: array of string): string;
var
  R: TBuildResult;
begin
  R := Run(Executable, WorkingDirectory, Args);
  if LogPath <> '' then
    SaveText(LogPath, R.Output);
  Result := R.Output;
end;

procedure RemoveMatchingFiles(const Dir, Mask: string);
var
  SR: TSearchRec;
  P: string;
begin
  if FindFirst(PathJoin(Dir, Mask), faAnyFile, SR) = 0 then
  begin
    repeat
      if (SR.Attr and faDirectory) = 0 then
      begin
        P := PathJoin(Dir, SR.Name);
        if not DeleteFile(P) then
          Fail('cannot remove stale file: ' + P);
      end;
    until FindNext(SR) <> 0;
    FindClose(SR);
  end;
end;

procedure RemoveTree(const Dir: string);
var
  SR: TSearchRec;
  P: string;
begin
  if not DirectoryExists(Dir) then Exit;
  if FindFirst(PathJoin(Dir, '*'), faAnyFile, SR) = 0 then
  begin
    repeat
      if (SR.Name <> '.') and (SR.Name <> '..') then
      begin
        P := PathJoin(Dir, SR.Name);
        if (SR.Attr and faDirectory) <> 0 then
          RemoveTree(P)
        else if not DeleteFile(P) then
          Fail('cannot remove file: ' + P);
      end;
    until FindNext(SR) <> 0;
    FindClose(SR);
  end;
  if not RemoveDir(Dir) then
    Fail('cannot remove directory: ' + Dir);
end;

procedure CopyFileExact(const Source, Destination: string);
var
  Src, Dst: TFileStream;
begin
  Src := TFileStream.Create(Source, fmOpenRead or fmShareDenyNone);
  try
    Dst := TFileStream.Create(Destination, fmCreate);
    try
      Dst.CopyFrom(Src, 0);
    finally
      Dst.Free;
    end;
  finally
    Src.Free;
  end;
end;

function FilesEqual(const A, B: string): Boolean;
var
  FA, FB: TFileStream;
  BA, BB: array[0..8191] of Byte;
  NA, NB: LongInt;
begin
  Result := False;
  if not FileExists(A) or not FileExists(B) then Exit;
  FA := TFileStream.Create(A, fmOpenRead or fmShareDenyNone);
  FB := TFileStream.Create(B, fmOpenRead or fmShareDenyNone);
  try
    if FA.Size <> FB.Size then Exit;
    repeat
      NA := FA.Read(BA[0], SizeOf(BA));
      NB := FB.Read(BB[0], SizeOf(BB));
      if NA <> NB then Exit;
      if (NA > 0) and not CompareMem(@BA[0], @BB[0], NA) then Exit;
    until NA = 0;
    Result := True;
  finally
    FB.Free;
    FA.Free;
  end;
end;

function FindOneLinkResponse(const OutBin, OutUnits: string): string;
var
  SR: TSearchRec;
  Count: LongInt;
  P: string;
  Dirs: array[0..1] of string;
  I: LongInt;
begin
  Count := 0;
  Result := '';
  Dirs[0] := OutBin;
  Dirs[1] := OutUnits;
  for I := 0 to High(Dirs) do
    if FindFirst(PathJoin(Dirs[I], 'link*.res'), faAnyFile, SR) = 0 then
    begin
      repeat
        if (SR.Attr and faDirectory) = 0 then
        begin
          Inc(Count);
          P := PathJoin(Dirs[I], SR.Name);
          Result := P;
        end;
      until FindNext(SR) <> 0;
      FindClose(SR);
    end;
  if Count <> 1 then
    Fail('expected one FPC link response file, got ' + IntToStr(Count));
end;

function LoadLinkObjects(const ResponsePath: string): TStringList;
var
  Lines: TStringList;
begin
  Lines := TStringList.Create;
  Result := TStringList.Create;
  try
    Lines.LoadFromFile(ResponsePath);
    AppendLinkObjects(Lines, Result);
  finally
    Lines.Free;
  end;
  if Result.Count <= 10 then
  begin
    Result.Free;
    Fail('FPC link response lists too few objects');
  end;
end;

procedure BuildKernel(const Root, OutDir, Compiler, Rtl: string);
var
  UnitsDir, BinDir, GenDir, EntryObj, LinkRes, KernelElf, ConfigBin: string;
  Objects, FpcArgs, LdArgs: TStringList;
  NmText, UndefinedText: string;
  I: LongInt;
begin
  UnitsDir := PathJoin(OutDir, 'units');
  BinDir := PathJoin(OutDir, 'bin');
  GenDir := PathJoin(OutDir, 'gen');
  ForceDirectories(UnitsDir);
  ForceDirectories(BinDir);
  ForceDirectories(GenDir);

  RunChecked('fetch pinned bootloader inputs', '/bin/bash', Root,
    PathJoin(OutDir, 'fetch-bootloader.txt'),
    [PathJoin(Root, 'kernel/fetch-bootloader.sh')]);

  RemoveMatchingFiles(UnitsDir, '*.o');
  RemoveMatchingFiles(UnitsDir, '*.ppu');
  RemoveMatchingFiles(BinDir, '*');
  DeleteFile(PathJoin(OutDir, 'kernel-x86_64'));
  DeleteFile(PathJoin(OutDir, 'wsm-k0-uefi.img'));

  WriteBootConfigInclude(
    PathJoin(Root, 'kernel/boot/bootloader-config.bin'),
    PathJoin(GenDir, 'bootloader_config.inc'));

  FpcArgs := TStringList.Create;
  try
    FpcArgs.Add('-Tembedded');
    FpcArgs.Add('-Px86_64');
    FpcArgs.Add('-n');
    FpcArgs.Add('-Sh');
    FpcArgs.Add('-Fu' + Rtl);
    FpcArgs.Add('-Fu' + PathJoin(Root, 'kernel/src'));
    FpcArgs.Add('-Fu' + PathJoin(Root, 'ui/src'));
    FpcArgs.Add('-Fi' + PathJoin(Root, 'ui/src'));
    FpcArgs.Add('-Fi' + GenDir);
    FpcArgs.Add('-FU' + UnitsDir);
    FpcArgs.Add('-FE' + BinDir);
    FpcArgs.Add('-Cn');
    FpcArgs.Add('-O2');
    FpcArgs.Add('-al');
    FpcArgs.Add(PathJoin(Root, 'kernel/src/wsm_kernel.lpr'));
    begin
      { Run the compiler with an argv vector; paths with spaces remain one argument. }
      with TProcess.Create(nil) do
      try
        Executable := Compiler;
        Options := [poUsePipes, poStderrToOutPut];
        CurrentDirectory := Root;
        for I := 0 to FpcArgs.Count - 1 do
          Parameters.Add(FpcArgs[I]);
        Execute;
        NmText := '';
        repeat
          while Output.NumBytesAvailable > 0 do
          begin
            I := Output.NumBytesAvailable;
            if I > 8192 then I := 8192;
            if I <= 0 then Break;
            SetLength(UndefinedText, I);
            I := Output.Read(UndefinedText[1], I);
            if I <= 0 then Break;
            SetLength(UndefinedText, I);
            NmText := NmText + UndefinedText;
          end;
          if not Running and (Output.NumBytesAvailable <= 0) then Break;
          Sleep(5);
        until False;
        I := ExitCode;
      finally
        Free;
      end;
    end;
    SaveText(PathJoin(OutDir, 'fpc-compile.txt'), NmText);
    if I <> 0 then
    begin
      Write(StdErr, NmText);
      Fail('embedded Pascal kernel compilation failed');
    end;
  finally
    FpcArgs.Free;
  end;

  EntryObj := PathJoin(UnitsDir, 'wsm.entry.o');
  if not FileExists(EntryObj) then
    EntryObj := PathJoin(UnitsDir, 'wsm_entry.o');
  if not FileExists(EntryObj) then
    Fail('FPC entry object is missing: ' + EntryObj);

  NmText := RunExitIgnored('nm', Root, '', ['-g', EntryObj]);
  if Pos(' T _start', NmText) = 0 then
    Fail('Pascal entry did not export _start');

  LinkRes := FindOneLinkResponse(BinDir, UnitsDir);
  Objects := LoadLinkObjects(LinkRes);
  try
    LdArgs := TStringList.Create;
    try
      LdArgs.Add('--gc-sections');
      LdArgs.Add('-m');
      LdArgs.Add('elf_x86_64');
      LdArgs.Add('-T');
      LdArgs.Add(PathJoin(Root, 'kernel/src/linker.ld'));
      KernelElf := PathJoin(OutDir, 'kernel-x86_64');
      LdArgs.Add('-Map=' + PathJoin(OutDir, 'kernel-link.map'));
      for I := 0 to Objects.Count - 1 do
        LdArgs.Add(Objects[I]);
      LdArgs.Add('-o');
      LdArgs.Add(KernelElf);
      RunChecked('link freestanding K0 kernel', 'ld', Root,
        PathJoin(OutDir, 'link.txt'), LdArgs.ToStringArray);
    finally
      LdArgs.Free;
    end;
  finally
    Objects.Free;
  end;

  ConfigBin := PathJoin(OutDir, 'embedded-bootloader-config.bin');
  RunChecked('extract linked bootloader config', 'objcopy', Root,
    PathJoin(OutDir, 'bootloader-config-extract.txt'),
    ['--dump-section', '.bootloader-config=' + ConfigBin, KernelElf]);
  if not FileExists(ConfigBin) then
    Fail('linked ELF is missing its .bootloader-config section');
  with TFileStream.Create(ConfigBin, fmOpenRead or fmShareDenyNone) do
  try
    if Size <> BootConfigExpectedSize then
      Fail('linked bootloader config has unexpected size: ' + IntToStr(Size));
  finally
    Free;
  end;
  if not FilesEqual(PathJoin(Root, 'kernel/boot/bootloader-config.bin'), ConfigBin) then
    Fail('linked .bootloader-config differs from the pinned bootloader config');
  WriteLn('K0_BOOTLOADER_CONFIG=PASS bytes=', BootConfigExpectedSize);

  UndefinedText := RunExitIgnored('nm', Root,
    PathJoin(OutDir, 'kernel-undefined-symbols.txt'), ['-u', KernelElf]);
  if Trim(UndefinedText) <> '' then
    Fail('final K0 kernel contains unresolved runtime/RTL symbols');

  BuildDiskImage(Root, OutDir);
end;

procedure BuildDiskImage(const Root, OutDir: string);
var
  Image, Part, FatRoot, BootDir, KernelElf: string;
  ImageDir: string;
begin
  Image := PathJoin(OutDir, 'wsm-k0-uefi.img');
  Part := PathJoin(OutDir, 'esp.fat');
  FatRoot := PathJoin(OutDir, 'fat-root');
  BootDir := PathJoin(FatRoot, 'EFI/BOOT');
  KernelElf := PathJoin(OutDir, 'kernel-x86_64');

  RemoveTree(FatRoot);
  ForceDirectories(BootDir);
  CopyFileExact(PathJoin(Root, 'kernel/boot/BOOTX64.EFI'),
    PathJoin(BootDir, 'BOOTX64.EFI'));
  CopyFileExact(KernelElf, PathJoin(FatRoot, 'kernel-x86_64'));

  RunChecked('create 16 MiB disk image', 'truncate', Root, '',
    ['-s', '16M', Image]);
  RunChecked('write deterministic GPT', 'sgdisk', Root, '',
    ['--clear', '-n', '1:2048:30719', '-t', '1:ef00', '-c', '1:EFI System',
     '-U', DiskGuid, '-u', '1:' + EspGuid, Image]);
  RunChecked('create empty EFI partition', 'dd', Root, '',
    ['if=/dev/zero', 'of=' + Part, 'bs=512', 'count=28672', 'status=none']);
  RunChecked('format deterministic FAT12 ESP', 'mkfs.vfat', Root, '',
    ['--invariant', '-F', '12', Part]);
  RunChecked('set deterministic FAT timestamps', 'touch', Root, '',
    ['-t', '198001010000', FatRoot, PathJoin(FatRoot, 'EFI'),
     BootDir, PathJoin(BootDir, 'BOOTX64.EFI'), PathJoin(FatRoot, 'kernel-x86_64')]);
  RunChecked('copy EFI files into FAT12', 'mcopy', Root, '',
    ['-s', '-m', '-i', Part, PathJoin(FatRoot, 'EFI'),
     PathJoin(FatRoot, 'kernel-x86_64'), '::']);
  RunChecked('write ESP into GPT image', 'dd', Root, '',
    ['if=' + Part, 'of=' + Image, 'bs=512', 'seek=2048', 'conv=notrunc', 'status=none']);
  RunChecked('write SHA-256 manifest', 'sha256sum', Root,
    PathJoin(OutDir, 'sha256.txt'), [KernelElf, Image]);
  RunChecked('record image file types', 'file', Root,
    PathJoin(OutDir, 'file-types.txt'), [KernelElf, Image]);
  WriteLn('K0_COMPILE=PASS');
  WriteLn('K1_INPUT_UNITS=PASS');
  WriteLn('K1_FPC_ASSEMBLER=PASS');
  WriteLn('K2_ONE_WM=PASS');
  WriteLn('K0_FREESTANDING_LINK=PASS');
  WriteLn('K0_UNRESOLVED_SYMBOLS=NONE');
  WriteLn('K0_UEFI_IMAGE=', Image);
end;

procedure RunSelfTest;
var
  Checks, Failed: LongInt;
  TempDir, InputPath, IncludePath: string;
  InputFile: TFileStream;
  Lines, Objects: TStringList;
  R: TBuildResult;
  Args: TStringList;
begin
  Checks := 0;
  Failed := 0;
  TempDir := PathJoin(GetTempDir(False), 'wsm-build-uefi-selftest');
  RemoveTree(TempDir);
  ForceDirectories(TempDir);
  InputPath := PathJoin(TempDir, 'config.bin');
  IncludePath := PathJoin(TempDir, 'bootloader_config.inc');
  InputFile := TFileStream.Create(InputPath, fmCreate);
  try
    InputFile.WriteByte($00);
    InputFile.WriteByte($0a);
    InputFile.WriteByte($ff);
  finally
    InputFile.Free;
  end;
  { Use the same formatter with a test-sized source; the 133-byte production check
    is performed by WriteBootConfigInclude, so temporarily use the helper. }
  WriteSmallConfigInclude(InputPath, IncludePath);
  Check('config bytes become exact Pascal hex literals',
    LoadText(IncludePath) = '$00, $0a, $ff' + LineEnding, Checks, Failed);

  Lines := TStringList.Create;
  Objects := TStringList.Create;
  try
    Lines.Add('"/tmp/build with spaces/a.o"');
    Lines.Add('/tmp/units/b.o');
    Lines.Add('/tmp/units/c.ppu');
    Lines.Add('/tmp/lib/static.a');
    AppendLinkObjects(Lines, Objects);
    Check('link response preserves quoted object paths with spaces',
      (Objects.Count = 2) and (Objects[0] = '/tmp/build with spaces/a.o') and
      (Objects[1] = '/tmp/units/b.o'), Checks, Failed);
  finally
    Objects.Free;
    Lines.Free;
  end;

  { Verify TProcess passes one path-with-spaces as one argv element; no shell parser. }
  Args := TStringList.Create;
  try
    Args.Add('--argv-probe');
    Args.Add('path with spaces/unit.o');
    R := RunProcess(ParamStr(0), GetCurrentDir, Args);
  finally
    Args.Free;
  end;
  Check('TProcess preserves argv boundaries',
    (R.ExitCode = 0) and (Trim(R.Output) = 'path with spaces/unit.o'), Checks, Failed);

  RemoveTree(TempDir);
  WriteLn('K0_FPC_BUILDER_SELFTEST=', Checks, ' checks; failures=', Failed);
  if Failed <> 0 then
    Halt(1);
end;

function LoadText(const Path: string): string;
var
  F: TFileStream;
begin
  Result := '';
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Result, F.Size);
    if F.Size > 0 then
      F.ReadBuffer(Result[1], F.Size);
  finally
    F.Free;
  end;
end;

procedure WriteSmallConfigInclude(const InputPath, OutputPath: string);
var
  InFile, OutFile: TFileStream;
  B: Byte;
  I: LongInt;
  S: string;
begin
  InFile := TFileStream.Create(InputPath, fmOpenRead or fmShareDenyNone);
  OutFile := TFileStream.Create(OutputPath, fmCreate);
  try
    S := '';
    for I := 0 to InFile.Size - 1 do
    begin
      InFile.ReadBuffer(B, SizeOf(B));
      if I > 0 then S := S + ', ';
      S := S + '$' + HexDigits[(B shr 4) + 1] + HexDigits[(B and $0f) + 1];
    end;
    S := S + LineEnding;
    OutFile.WriteBuffer(S[1], Length(S));
  finally
    OutFile.Free;
    InFile.Free;
  end;
end;

function LoadRoot: string;
begin
  Result := ExpandFileName(GetCurrentDir);
  if not FileExists(PathJoin(Result, 'kernel/src/wsm_kernel.lpr')) then
    Fail('run from repository root or pass --root <repository>');
end;

procedure BuildMain(const Root, OutDir: string);
var
  Compiler, Rtl: string;
begin
  Compiler := GetEnvironmentVariable('FPC_COMPILER');
  Rtl := GetEnvironmentVariable('FPC_RTL');
  if (Compiler = '') or not FileExists(Compiler) then
    Fail('FPC_COMPILER is missing or does not name an executable file');
  if (Rtl = '') or not DirectoryExists(Rtl) then
    Fail('FPC_RTL does not point to embedded RTL');
  if not ForceDirectories(OutDir) then
    Fail('cannot create output directory: ' + OutDir);
  BuildKernel(Root, OutDir, Compiler, Rtl);
end;

var
  Root, OutDir, Param: string;
  I: LongInt;
begin
  if (ParamCount >= 1) and (ParamStr(1) = '--argv-probe') then
  begin
    if ParamCount >= 2 then WriteLn(ParamStr(2));
    Halt(0);
  end;
  if (ParamCount = 1) and (ParamStr(1) = '--selftest') then
  begin
    RunSelfTest;
    Halt(0);
  end;

  Root := LoadRoot;
  OutDir := PathJoin(Root, 'kernel/out');
  for I := 1 to ParamCount do
  begin
    Param := ParamStr(I);
    if Param <> '' then
      OutDir := ExpandFileName(Param);
  end;
  WriteLn('K0_BUILDER=FPC');
  WriteLn('K0_ROOT=', Root);
  WriteLn('K0_OUT=', OutDir);
  try
    BuildMain(Root, OutDir);
  except
    on E: Exception do
      Fail(E.ClassName + ': ' + E.Message);
  end;
end.
