{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  H3 hardware acceptance harness.
  - Probes the exact FPC executable instead of guessing its -Cp/-Op/-Cf options.
  - Builds an SSE2 baseline and AVX2 v3 inline-asm hot loop with FPC -al.
  - Verifies emitted machine code with objdump before executing either binary.
  - Executes v3 only when the common kernel-exposed ISA level is >= v3.
  - Reports raw samples, median, MAD and the observed ratio; no speedup claim is
    made for applications beyond this one deliberately narrow integer kernel.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}

program wsm_cpu_bench;

uses
  SysUtils, Classes, bazar_cpu_isa, bazar_cpu_build, bazar_nar
{$IFNDEF WSM_WASI}
  , Process, BaseUnix
{$ENDIF}, cwstring;

const
  DefaultIterations = 100000000;
  DefaultSamples = 9;
  MinimumSamples = 5;
  MaximumSamples = 31;
  NoiseThreshold = 0.05;
  ExpectedOwnerCpu = 'i5-6400';

type
  TDoubleArray = array of Double;
  TUInt64Array = array of QWord;

  TBenchStats = record
    Median: Double;
    MAD: Double;
    Minimum: Double;
    Maximum: Double;
    Noisy: Boolean;
  end;

  TBenchArtifact = record
    BinaryPath: string;
    ListingPath: string;
    DisassemblyPath: string;
    Disassembly: string;
  end;

procedure Fail(const MessageText: string);
begin
  WriteLn(StdErr, 'помилка: ', MessageText);
  Halt(1);
end;

{$IFNDEF WSM_WASI}
function RunProcess(const Executable, WorkingDir: string; Parameters: TStrings;
  var OutputText, ErrorText: string; var ExitCode: LongInt): Boolean;
var
  P: TProcess;
  StdOutText, StdErrText: string;
  LoopResult, I: LongInt;
begin
  RunProcess := False;
  OutputText := '';
  ErrorText := '';
  ExitCode := -1;
  P := TProcess.Create(nil);
  P.Executable := Executable;
  if WorkingDir <> '' then
    P.CurrentDirectory := WorkingDir;
  for I := 0 to Parameters.Count - 1 do
    P.Parameters.Add(Parameters[I]);
  P.Options := [poUsePipes];
  P.RunCommandSleepTime := 2;
  LoopResult := P.RunCommandLoop(StdOutText, StdErrText, ExitCode);
  OutputText := StdOutText;
  if StdErrText <> '' then
  begin
    if OutputText <> '' then OutputText := OutputText + LineEnding;
    OutputText := OutputText + StdErrText;
  end;
  RunProcess := (LoopResult = 0) and (ExitCode = 0);
  if not RunProcess then
  begin
    if LoopResult <> 0 then ErrorText := 'TProcess не зміг зібрати вивід дочірнього процесу'
    else if Trim(OutputText) <> '' then ErrorText := Trim(OutputText)
    else ErrorText := 'процес завершився з кодом ' + IntToStr(ExitCode);
  end;
  P.Free;
end;

function ProcessId: LongInt;
begin
  ProcessId := fpGetPid;
end;
{$ELSE}
function RunProcess(const Executable, WorkingDir: string; Parameters: TStrings;
  var OutputText, ErrorText: string; var ExitCode: LongInt): Boolean;
begin
  OutputText := '';
  ErrorText := 'запуск дочірніх процесів недоступний у WASI';
  ExitCode := -1;
  RunProcess := False;
end;

function ProcessId: LongInt;
begin
  ProcessId := 1;
end;
{$ENDIF}

function FindSourceDir: string;
var
  Candidates: array[0..2] of string;
  I: LongInt;
begin
  Candidates[0] := GetCurrentDir;
  Candidates[1] := ExpandFileName('tools/pascal');
  Candidates[2] := ExpandFileName(ExtractFileDir(ParamStr(0)) +
    PathDelim + '..' + PathDelim + '..' + PathDelim + 'tools' + PathDelim + 'pascal');
  FindSourceDir := '';
  for I := Low(Candidates) to High(Candidates) do
    if FileExists(IncludeTrailingPathDelimiter(Candidates[I]) +
      'wsm_cpu_bench_child.pas') then
      begin FindSourceDir := ExpandFileName(Candidates[I]); Exit; end;
end;

function ReadCpuModel(var Model: string; var ErrorText: string): Boolean;
var
  Lines: TStringList;
  I, ColonAt: LongInt;
  Key, Value: string;
begin
  ReadCpuModel := False;
  Model := '';
  ErrorText := '';
  if not FileExists('/proc/cpuinfo') then
  begin
    ErrorText := '/proc/cpuinfo недоступний';
    Exit;
  end;
  Lines := TStringList.Create;
  Lines.LoadFromFile('/proc/cpuinfo');
  for I := 0 to Lines.Count - 1 do
  begin
    ColonAt := Pos(':', Lines[I]);
    if ColonAt <= 0 then
      Continue;
    Key := LowerCase(Trim(Copy(Lines[I], 1, ColonAt - 1)));
    if (Key = 'model name') or (Key = 'hardware') then
    begin
      Value := Trim(Copy(Lines[I], ColonAt + 1, MaxInt));
      if Value <> '' then
      begin
        Model := Value;
        Lines.Free;
        ReadCpuModel := True;
        Exit;
      end;
    end;
  end;
  Lines.Free;
  ErrorText := 'у /proc/cpuinfo немає model name або Hardware';
end;

function FindAssemblerListing(const OutputDir, UnitDir,
  SourceDir: string): string;
const
  Suffixes: array[0..2] of string = ('.s', '.asm', '.as');
var
  Directories: array[0..2] of string;
  I, J: LongInt;
  Candidate: string;
begin
  FindAssemblerListing := '';
  Directories[0] := OutputDir;
  Directories[1] := UnitDir;
  Directories[2] := SourceDir;
  for I := Low(Directories) to High(Directories) do
    for J := Low(Suffixes) to High(Suffixes) do
    begin
      Candidate := IncludeTrailingPathDelimiter(Directories[I]) +
        'wsm_cpu_bench_child' + Suffixes[J];
      if FileExists(Candidate) then
        begin FindAssemblerListing := Candidate; Exit; end;
    end;
end;

function DirectoryEntries(const Directory: string): string;
var
  SR: TSearchRec;
  Count: LongInt;
begin
  DirectoryEntries := '';
  Count := 0;
  if FindFirst(IncludeTrailingPathDelimiter(Directory) + '*',
    faAnyFile, SR) <> 0 then
    begin DirectoryEntries := '(unavailable)'; Exit; end;
  repeat
    if (SR.Name <> '.') and (SR.Name <> '..') then
    begin
      if Count < 30 then
      begin
        if DirectoryEntries <> '' then DirectoryEntries := DirectoryEntries + ', ';
        DirectoryEntries := DirectoryEntries + SR.Name;
      end;
      Inc(Count);
    end;
  until FindNext(SR) <> 0;
  FindClose(SR);
  if Count > 30 then DirectoryEntries := DirectoryEntries + ', ...';
  if DirectoryEntries = '' then DirectoryEntries := '(empty)';
end;

function CopyAssemblerListing(const SourcePath, DestPath: string): Boolean;
var
  SourceStream, DestStream: TFileStream;
begin
  CopyAssemblerListing := False;
  if not FileExists(SourcePath) then
    Exit;
  SourceStream := TFileStream.Create(SourcePath,
    fmOpenRead or fmShareDenyWrite);
  DestStream := TFileStream.Create(DestPath, fmCreate);
  DestStream.CopyFrom(SourceStream, 0);
  DestStream.Free;
  SourceStream.Free;
  CopyAssemblerListing := True;
end;

procedure SaveText(const Path, Contents: string);
var
  Lines: TStringList;
begin
  Lines := TStringList.Create;
  Lines.Text := Contents;
  Lines.SaveToFile(Path);
  Lines.Free;
end;

function CompileVariant(const CompilerPath, SourceDir, OutputDir,
  VariantName: string; const Profile: TFpcBuildProfile; IsV3: Boolean;
  var Artifact: TBenchArtifact; var ErrorText: string): Boolean;
var
  Parameters: TStringList;
  UnitDir, SourcePath, OutputText, ProcessError, BinaryName: string;
  FoundListing, ListingExt: string;
  ExitCode: LongInt;
begin
  CompileVariant := False;
  ErrorText := '';
  Artifact.BinaryPath := '';
  Artifact.ListingPath := '';
  Artifact.DisassemblyPath := '';
  Artifact.Disassembly := '';

  if (VariantName <> 'baseline') and (VariantName <> 'v3') then
  begin
    ErrorText := 'недопустиме ім''я варіанта';
    Exit;
  end;
  if not ForceDirectories(OutputDir) then
  begin
    ErrorText := 'не вдалося створити каталог ' + OutputDir;
    Exit;
  end;
  UnitDir := IncludeTrailingPathDelimiter(OutputDir) + 'units';
  if not ForceDirectories(UnitDir) then
  begin
    ErrorText := 'не вдалося створити каталог unit-файлів';
    Exit;
  end;
  SourcePath := IncludeTrailingPathDelimiter(SourceDir) + 'wsm_cpu_bench_child.pas';
  if not FileExists(SourcePath) then
  begin
    ErrorText := 'немає джерела wsm_cpu_bench_child.pas';
    Exit;
  end;
  BinaryName := 'wsm-cpu-bench-' + VariantName;
  Artifact.BinaryPath := IncludeTrailingPathDelimiter(OutputDir) + BinaryName;

  Parameters := TStringList.Create;
  Parameters.Add('-B');
    Parameters.Add('-Mobjfpc');
    Parameters.Add('-Sh');
    Parameters.Add('-O2');
    Parameters.Add('-vewn');
    Parameters.Add('-Rintel');
    Parameters.Add('-Cp' + Profile.CpuTarget);
    Parameters.Add('-Op' + Profile.OptimizationTarget);
    Parameters.Add('-Cf' + Profile.FpuTarget);
    Parameters.Add('-FE' + OutputDir);
    Parameters.Add('-FU' + UnitDir);
    Parameters.Add('-Fu' + SourceDir);
    Parameters.Add('-Aas');
    Parameters.Add('-a');
    Parameters.Add('-al');
    Parameters.Add('-o' + BinaryName);
    if IsV3 then
      Parameters.Add('-dWSM_CPU_BENCH_V3');
    Parameters.Add(SourcePath);

  if not RunProcess(CompilerPath, OutputDir, Parameters, OutputText,
    ProcessError, ExitCode) then
  begin
    ErrorText := 'компіляція ' + VariantName + ' не пройшла: ' + ProcessError;
    SaveText(IncludeTrailingPathDelimiter(OutputDir) + 'compile.log', OutputText);
    Parameters.Free;
    Exit;
  end;
  SaveText(IncludeTrailingPathDelimiter(OutputDir) + 'compile.log', OutputText);
  Parameters.Free;

  if not FileExists(Artifact.BinaryPath) then
  begin
    ErrorText := 'FPC не створив виконуваний файл ' + Artifact.BinaryPath;
    Exit;
  end;
  FoundListing := FindAssemblerListing(OutputDir, UnitDir, SourceDir);
  if FoundListing = '' then
  begin
    ErrorText := 'FPC -al не залишив wsm_cpu_bench_child.s/.asm/.as; ' +
      'output=[' + DirectoryEntries(OutputDir) + ']; units=[' +
      DirectoryEntries(UnitDir) + ']; source=[' + DirectoryEntries(SourceDir) + ']';
    Exit;
  end;
  ListingExt := ExtractFileExt(FoundListing);
  Artifact.ListingPath := IncludeTrailingPathDelimiter(OutputDir) +
    VariantName + '.assembler' + ListingExt;
  if not CopyAssemblerListing(FoundListing, Artifact.ListingPath) then
  begin
    ErrorText := 'не вдалося зберегти assembler listing: джерела немає: ' + FoundListing;
    Exit;
  end;
  CompileVariant := True;
end;

function Disassemble(const Artifact: TBenchArtifact; var Dump, ErrorText: string): Boolean;
var
  Parameters: TStringList;
  ExitCode: LongInt;
begin
  Parameters := TStringList.Create;
  Parameters.Add('-d');
  Parameters.Add('--no-show-raw-insn');
  Parameters.Add(Artifact.BinaryPath);
  Disassemble := RunProcess('objdump', ExtractFileDir(Artifact.BinaryPath),
    Parameters, Dump, ErrorText, ExitCode);
  Parameters.Free;
end;

function VerifyDisassembly(const Dump, VariantName: string;
  var ErrorText: string): Boolean;
var
  LowerDump: string;
begin
  LowerDump := LowerCase(Dump);
  ErrorText := '';
  if VariantName = 'baseline' then
  begin
    VerifyDisassembly := (Pos('psubd', LowerDump) > 0) and
      (Pos('vpsubd', LowerDump) = 0) and
      (Pos('vzeroupper', LowerDump) = 0);
    if not VerifyDisassembly then
      ErrorText := 'baseline дизасемблер не довів SSE2 psubd без AVX2';
  end
  else if VariantName = 'v3' then
  begin
    VerifyDisassembly := (Pos('vpsubd', LowerDump) > 0) and
      (Pos('vzeroupper', LowerDump) > 0);
    if not VerifyDisassembly then
      ErrorText := 'v3 дизасемблер не довів AVX2 vpsubd та vzeroupper';
  end
  else
  begin
    VerifyDisassembly := False;
    ErrorText := 'невідомий варіант дизасемблера';
  end;
end;

function RunChildSample(const BinaryPath, VariantName: string;
  Iterations: LongWord; var ElapsedMs: QWord; var ErrorText: string): Boolean;
var
  Parameters, Fields: TStringList;
  OutputText, ProcessError, Line: string;
  ExitCode, ParseCode: LongInt;
  Parsed: Int64;
  ExpectedLanes: LongInt;
begin
  RunChildSample := False;
  ElapsedMs := 0;
  ErrorText := '';
  Parameters := TStringList.Create;
  Fields := TStringList.Create;
  Parameters.Add('--sample');
  Parameters.Add(IntToStr(Iterations));
  if not RunProcess(BinaryPath, ExtractFileDir(BinaryPath), Parameters,
    OutputText, ProcessError, ExitCode) then
  begin
    ErrorText := VariantName + ' не виконався: ' + ProcessError;
      Fields.Free;
      Parameters.Free;
      Exit;
  end;

  Line := Trim(OutputText);
  Fields.Delimiter := '|';
  Fields.StrictDelimiter := True;
  Fields.DelimitedText := Line;
  if Fields.Count <> 6 then
  begin
    ErrorText := 'дочірній процес повернув неочікуваний формат: ' + Line;
      Fields.Free;
      Parameters.Free;
      Exit;
  end;
  if Fields[0] <> 'WSM_CPU_BENCH_RESULT' then
  begin
    ErrorText := 'дочірній процес не повернув WSM_CPU_BENCH_RESULT';
      Fields.Free;
      Parameters.Free;
      Exit;
  end;
  if Fields[1] <> VariantName then
  begin
    ErrorText := 'дочірній процес повернув інший варіант: ' + Fields[1];
      Fields.Free;
      Parameters.Free;
      Exit;
  end;
  ExpectedLanes := 4;
  if VariantName = 'v3' then
    ExpectedLanes := 8;
  if (Fields[2] <> IntToStr(ExpectedLanes)) or
     (Fields[3] <> IntToStr(Iterations)) then
  begin
    ErrorText := 'дочірній процес повернув неправильний обсяг роботи';
      Fields.Free;
      Parameters.Free;
      Exit;
  end;

  Val(Fields[4], Parsed, ParseCode);
  if (ParseCode <> 0) or (Parsed < 0) then
  begin
    ErrorText := 'дочірній процес повернув неправильний час';
      Fields.Free;
      Parameters.Free;
      Exit;
  end;
  ElapsedMs := QWord(Parsed);
  Val(Fields[5], Parsed, ParseCode);
  if (ParseCode <> 0) or (Parsed <> Iterations) then
  begin
    ErrorText := 'дочірній процес повернув неправильну контрольну суму';
      Fields.Free;
      Parameters.Free;
      Exit;
  end;
  RunChildSample := True;
  Fields.Free;
  Parameters.Free;
end;

procedure SortDoubles(var Values: TDoubleArray);
var
  I, J: LongInt;
  Current: Double;
begin
  for I := 1 to High(Values) do
  begin
    Current := Values[I];
    J := I - 1;
    while (J >= 0) and (Values[J] > Current) do
    begin
      Values[J + 1] := Values[J];
      Dec(J);
    end;
    Values[J + 1] := Current;
  end;
end;

function Median(const Values: TDoubleArray; var ErrorText: string): Double;
var
  Sorted: TDoubleArray;
  I, N: LongInt;
begin
  Median := 0;
  ErrorText := '';
  N := Length(Values);
  if N = 0 then
  begin
    ErrorText := 'median без зразків';
    Exit;
  end;
  SetLength(Sorted, N);
  for I := 0 to N - 1 do
    Sorted[I] := Values[I];
  SortDoubles(Sorted);
  if (N mod 2) = 1 then
    Median := Sorted[N div 2]
  else
    Median := (Sorted[(N div 2) - 1] + Sorted[N div 2]) / 2.0;
end;

function Summarize(const Elapsed: TUInt64Array; Iterations: LongWord;
  LaneCount: LongInt; var ErrorText: string): TBenchStats;
var
  Rates, Deviations: TDoubleArray;
  I: LongInt;
  Center, Difference: Double;
begin
  Summarize.Median := 0;
  Summarize.MAD := 0;
  Summarize.Minimum := 0;
  Summarize.Maximum := 0;
  Summarize.Noisy := False;
  ErrorText := '';
  if Length(Elapsed) = 0 then
  begin
    ErrorText := 'немає зразків для підсумку';
    Exit;
  end;
  SetLength(Rates, Length(Elapsed));
  for I := 0 to High(Elapsed) do
  begin
    if Elapsed[I] = 0 then
    begin
      ErrorText := 'час зразка менший за роздільність таймера';
      Exit;
    end;
    Rates[I] := (Double(Iterations) * 4.0 * LaneCount * 1000.0) /
      Double(Elapsed[I]);
  end;
  Summarize.Minimum := Rates[0];
  Summarize.Maximum := Rates[0];
  for I := 1 to High(Rates) do
  begin
    if Rates[I] < Summarize.Minimum then Summarize.Minimum := Rates[I];
    if Rates[I] > Summarize.Maximum then Summarize.Maximum := Rates[I];
  end;
  Center := Median(Rates, ErrorText);
  SetLength(Deviations, Length(Rates));
  for I := 0 to High(Rates) do
  begin
    Difference := Rates[I] - Center;
    if Difference < 0 then Difference := -Difference;
    Deviations[I] := Difference;
  end;
  Summarize.Median := Center;
  Summarize.MAD := Median(Deviations, ErrorText);
  Summarize.Noisy := (Summarize.Median <= 0) or
    ((Summarize.MAD / Summarize.Median) > NoiseThreshold);
end;

function NumberText(Value: Double): string;
var
  Settings: TFormatSettings;
begin
  Settings := DefaultFormatSettings;
  Settings.DecimalSeparator := '.';
  NumberText := FloatToStrF(Value, ffFixed, 18, 2, Settings);
end;

procedure WriteAcceptanceReport(const ReportPath, CpuModel, FpcVersion,
  TargetCPU, TargetOS: string; CpuLevel: Byte;
  const BaselineProfile, V3Profile: TFpcBuildProfile;
  Iterations: LongWord; const BaselineTimes, V3Times: TUInt64Array;
  const BaselineStats, V3Stats: TBenchStats);
var
  Lines: TStringList;
  I: LongInt;
  Ratio: Double;
begin
  Ratio := V3Stats.Median / BaselineStats.Median;
  Lines := TStringList.Create;
  Lines.Add('# WSM CPU hot-loop acceptance');
    Lines.Add('');
    Lines.Add('- Timestamp: ' + DateTimeToStr(Now));
    Lines.Add('- CPU model: ' + CpuModel);
    Lines.Add('- Common kernel-exposed ISA ceiling: x86-64-v' + IntToStr(CpuLevel));
    Lines.Add('- FPC: ' + FpcVersion);
    Lines.Add('- FPC target: ' + TargetOS + '/' + TargetCPU);
    Lines.Add('- Iterations per sample: ' + IntToStr(Iterations));
    Lines.Add('- Samples per variant: ' + IntToStr(Length(BaselineTimes)));
    Lines.Add('');
    Lines.Add('## Compiler profiles');
    Lines.Add('');
    Lines.Add('- baseline: "-Cp' + BaselineProfile.CpuTarget +
      ' -Op' + BaselineProfile.OptimizationTarget + ' -Cf' +
      BaselineProfile.FpuTarget + '"');
    Lines.Add('- v3: "-Cp' + V3Profile.CpuTarget +
      ' -Op' + V3Profile.OptimizationTarget + ' -Cf' +
      V3Profile.FpuTarget + '"');
    Lines.Add('');
    Lines.Add('## Kernel contract');
    Lines.Add('');
    Lines.Add('- baseline: four independent 128-bit SSE2 psubd chains (4 x 32-bit lanes each).');
    Lines.Add('- v3: four 256-bit AVX2 vpsubd chains (8 x 32-bit lanes each), followed by vzeroupper.');
    Lines.Add('- Reported work: 4 vector instructions x lane count x loop iterations.');
    Lines.Add('- This is one integer SIMD hot-loop microbenchmark, not a whole-application benchmark.');
    Lines.Add('');
    Lines.Add('## Results');
    Lines.Add('');
    Lines.Add('| Variant | Median lane-ops/s | MAD | Minimum | Maximum | Noise > 5% MAD/median |');
    Lines.Add('| --- | ---: | ---: | ---: | ---: | --- |');
    Lines.Add('| baseline SSE2 | ' + NumberText(BaselineStats.Median) + ' | ' +
      NumberText(BaselineStats.MAD) + ' | ' + NumberText(BaselineStats.Minimum) +
      ' | ' + NumberText(BaselineStats.Maximum) + ' | ' +
      BoolToStr(BaselineStats.Noisy, True) + ' |');
    Lines.Add('| v3 AVX2 | ' + NumberText(V3Stats.Median) + ' | ' +
      NumberText(V3Stats.MAD) + ' | ' + NumberText(V3Stats.Minimum) +
      ' | ' + NumberText(V3Stats.Maximum) + ' | ' +
      BoolToStr(V3Stats.Noisy, True) + ' |');
    Lines.Add('');
    Lines.Add('- Observed v3/baseline ratio: **' + NumberText(Ratio) + 'x**.');
    if BaselineStats.Noisy or V3Stats.Noisy then
      Lines.Add('- Measurement status: **NOISY**; repeat under controlled load before interpreting the ratio.')
    else
      Lines.Add('- Measurement status: within the 5% median-absolute-deviation threshold for both variants.');
    Lines.Add('');
    Lines.Add('## Raw elapsed samples (milliseconds)');
    Lines.Add('');
    Lines.Add('| Sample | Baseline | v3 |');
    Lines.Add('| ---: | ---: | ---: |');
    for I := 0 to High(BaselineTimes) do
      Lines.Add('| ' + IntToStr(I + 1) + ' | ' +
        IntToStr(BaselineTimes[I]) + ' | ' + IntToStr(V3Times[I]) + ' |');
    Lines.Add('');
    Lines.Add('## Machine-code evidence');
    Lines.Add('');
    Lines.Add('- baseline/baseline.disassembly.txt: verified SSE2 psubd, no AVX vpsubd.');
    Lines.Add('- v3/v3.disassembly.txt: verified AVX2 vpsubd and vzeroupper.');
    Lines.Add('- FPC -al assembler listings and exact compile logs are retained beside each binary.');
    Lines.Add('');
    Lines.Add('## Limits');
    Lines.Add('');
    Lines.Add('The test isolates integer SIMD arithmetic and does not predict speedup for Bazar, the desktop, or arbitrary packages.');
    Lines.Add('CPU frequency, affinity and thermal conditions are not pinned by this tool. Keep the machine otherwise idle and repeat if the result is noisy.');
    Lines.Add('No performance improvement is claimed from this single microbenchmark.');
  Lines.SaveToFile(ReportPath);
  Lines.Free;
end;

procedure PrepareArtifacts(const CompilerPath, SourceDir, OutputDir: string;
  var FpcVersion, TargetCPU, TargetOS: string;
  var CpuLevel: Byte; var CpuModel: string;
  var BaselineProfile, V3Profile: TFpcBuildProfile;
  var Baseline, V3: TBenchArtifact);
var
  CpuOptions, FpuOptions, ErrorText, Dump, ProcessError: string;
  ExitCode: LongInt;
begin
  if not ProbeFpc(CompilerPath, CpuOptions, FpuOptions,
    FpcVersion, TargetCPU, TargetOS, ErrorText) then
    Fail('не вдалося опитати FPC: ' + ErrorText);
  if (TargetCPU <> 'x86_64') or (TargetOS <> 'linux') then
    Fail('acceptance harness наразі підтримує лише FPC target x86_64-linux');

  if not SelectFpcBuildProfile(CpuOptions, FpuOptions, 1,
    BaselineProfile, ErrorText) then
    Fail('FPC не підтвердив baseline profile: ' + ErrorText);
  if not SelectFpcBuildProfile(CpuOptions, FpuOptions, 3,
    V3Profile, ErrorText) then
    Fail('FPC не підтвердив v3 profile: ' + ErrorText);

  if not ReadCpuModel(CpuModel, ErrorText) then
    Fail('не вдалося визначити модель CPU: ' + ErrorText);
  if not DetectCpuIsaLevel('/proc/cpuinfo', CpuLevel, ErrorText) then
    Fail('спільний ISA-рівень CPU невідомий: ' + ErrorText);

  if not CompileVariant(CompilerPath, SourceDir,
    IncludeTrailingPathDelimiter(OutputDir) + 'baseline',
    'baseline', BaselineProfile, False, Baseline, ErrorText) then
    Fail(ErrorText);
  if not CompileVariant(CompilerPath, SourceDir,
    IncludeTrailingPathDelimiter(OutputDir) + 'v3',
    'v3', V3Profile, True, V3, ErrorText) then
    Fail(ErrorText);

  if not Disassemble(Baseline, Dump, ProcessError) then
    Fail('objdump baseline: ' + ProcessError);
  if not VerifyDisassembly(Dump, 'baseline', ErrorText) then
    Fail(ErrorText);
  Baseline.Disassembly := Dump;
  Baseline.DisassemblyPath := IncludeTrailingPathDelimiter(
    ExtractFileDir(Baseline.BinaryPath)) + 'baseline.disassembly.txt';
  SaveText(Baseline.DisassemblyPath, Dump);

  if not Disassemble(V3, Dump, ProcessError) then
    Fail('objdump v3: ' + ProcessError);
  if not VerifyDisassembly(Dump, 'v3', ErrorText) then
    Fail(ErrorText);
  V3.Disassembly := Dump;
  V3.DisassemblyPath := IncludeTrailingPathDelimiter(
    ExtractFileDir(V3.BinaryPath)) + 'v3.disassembly.txt';
  SaveText(V3.DisassemblyPath, Dump);
end;

{ Чисті функції: статистика й вердикти дизасемблера. Без компілятора й без запуску. }
procedure RunPureSelfTest(var Passed, Total: LongInt);
var
  Stats: TBenchStats;
  Odd, Even, Empty: TDoubleArray;
  Flat, Spread, Zero, Empty2Elapsed: TUInt64Array;
  Err: string;

  procedure Expect(Ok: Boolean; const What: string);
  begin
    Inc(Total);
    if Ok then
    begin
      Inc(Passed);
      WriteLn('PASS: ', What);
    end
    else
      WriteLn('FAIL: ', What);
  end;

begin
  SetLength(Odd, 5);
  Odd[0] := 9; Odd[1] := 1; Odd[2] := 5; Odd[3] := 3; Odd[4] := 7;
  Expect(Median(Odd, Err) = 5.0, 'median непарної вибірки не залежить від порядку');
  SetLength(Even, 4);
  Even[0] := 4; Even[1] := 1; Even[2] := 3; Even[3] := 2;
  Expect(Median(Even, Err) = 2.5, 'median парної вибірки це середнє двох центральних');
  SetLength(Empty, 0);
  Median(Empty, Err);
  Expect(Err <> '', 'median порожньої вибірки відхиляється');

  SetLength(Flat, 5);
  Flat[0] := 100; Flat[1] := 100; Flat[2] := 100; Flat[3] := 100; Flat[4] := 100;
  Stats := Summarize(Flat, 1000000, 4, Err);
  { 1e6 ітерацій * 4 інструкції * 4 доріжки за 0.1 с = 1.6e8 доріжко-операцій/с. }
  Expect(Abs(Stats.Median - 160000000.0) < 1.0, 'Summarize: швидкість = ітерації*4*доріжки/час');
  Expect((Stats.MAD = 0) and (not Stats.Noisy), 'Summarize: однакові зразки без шуму');
  Expect((Stats.Minimum = Stats.Maximum), 'Summarize: мін = макс для однакових зразків');
  Stats := Summarize(Flat, 1000000, 8, Err);
  Expect(Abs(Stats.Median - 320000000.0) < 1.0, 'Summarize: 8 доріжок удвічі швидше за 4 за того ж часу');

  SetLength(Spread, 5);
  Spread[0] := 150; Spread[1] := 100; Spread[2] := 300; Spread[3] := 100; Spread[4] := 200;
  Stats := Summarize(Spread, 1000000, 4, Err);
  Expect(Stats.Noisy, 'Summarize: великий розкид позначається як шумний');
  Expect(Stats.Minimum < Stats.Median, 'Summarize: мінімум менший за median');
  Expect(Stats.Maximum > Stats.Median, 'Summarize: максимум більший за median');

  SetLength(Zero, 3);
  Zero[0] := 100; Zero[1] := 0; Zero[2] := 100;
  Summarize(Zero, 1000000, 4, Err);
  Expect(Err <> '', 'Summarize: нульовий час (нижче роздільності таймера) відхиляється');
  SetLength(Empty2Elapsed, 0);
  Summarize(Empty2Elapsed, 1000000, 4, Err);
  Expect(Err <> '', 'Summarize: порожній набір відхиляється');

  Expect(NumberText(1234.5) = '1234.50', 'NumberText: крапка й два знаки');
  Expect(Pos(',', NumberText(0.07)) = 0, 'NumberText: без десяткової коми');

  Expect(VerifyDisassembly('  psubd %xmm1,%xmm0', 'baseline', Err),
    'дизасемблер: baseline з psubd приймається');
  Expect(not VerifyDisassembly('  psubd xmm1  vpsubd ymm0', 'baseline', Err),
    'дизасемблер: baseline з vpsubd відхиляється');
  Expect(not VerifyDisassembly('  psubd xmm1  vzeroupper', 'baseline', Err),
    'дизасемблер: baseline з vzeroupper відхиляється');
  Expect(not VerifyDisassembly('  paddd xmm1', 'baseline', Err),
    'дизасемблер: baseline без psubd відхиляється');
  Expect(VerifyDisassembly('  vpsubd ymm0  vzeroupper', 'v3', Err),
    'дизасемблер: v3 з vpsubd і vzeroupper приймається');
  Expect(not VerifyDisassembly('  vpsubd ymm0', 'v3', Err),
    'дизасемблер: v3 без vzeroupper відхиляється');
  Expect(not VerifyDisassembly('  psubd xmm0  vzeroupper', 'v3', Err),
    'дизасемблер: v3 без vpsubd відхиляється');
  Expect(VerifyDisassembly('VPSUBD YMM0 VZEROUPPER', 'v3', Err),
    'дизасемблер: регістр літер не важливий');
  Expect((not VerifyDisassembly('psubd', 'v4', Err)) and (Err <> ''),
    'дизасемблер: невідомий варіант відхиляється з причиною');
end;

procedure RunSelfTest(const CompilerPath, SourceDir: string);
var
  Root, FpcVersion, TargetCPU, TargetOS, CpuModel, ErrorText: string;
  CpuLevel: Byte;
  BaselineProfile, V3Profile: TFpcBuildProfile;
  Baseline, V3: TBenchArtifact;
  Elapsed: QWord;
  Passed, Total: LongInt;
  CpuError: string;
begin
  Passed := 0;
  Total := 0;
  RunPureSelfTest(Passed, Total);
  Root := IncludeTrailingPathDelimiter(GetTempDir) +
    'wsm-cpu-bench-selftest-' + IntToStr(ProcessId);
  if DirectoryExists(Root) or FileExists(Root) then
    Fail('selftest temp path вже існує: ' + Root);
  if not ForceDirectories(Root) then
    Fail('не вдалося створити selftest temp path');

  PrepareArtifacts(CompilerPath, SourceDir, Root, FpcVersion,
    TargetCPU, TargetOS, CpuLevel, CpuModel, BaselineProfile,
    V3Profile, Baseline, V3);

  Inc(Total);
  Inc(Passed);
  WriteLn('PASS: FPC profiles v1/v3 compile and produce -al listings');
  Inc(Total);
  Inc(Passed);
  WriteLn('PASS: objdump proves SSE2 psubd baseline and AVX2 vpsubd v3');

  if DetectCpuIsaLevel('/proc/cpuinfo', CpuLevel, CpuError) and (CpuLevel >= 1) then
  begin
    Inc(Total);
    if RunChildSample(Baseline.BinaryPath, 'baseline', 2000000,
      Elapsed, ErrorText) then
    begin
      Inc(Passed);
      WriteLn('PASS: baseline SSE2 child executes and checksum matches');
    end
    else
      WriteLn('FAIL: baseline SSE2 child: ', ErrorText);
  end
  else
    WriteLn('SKIP: runtime baseline - CPU ISA evidence unavailable');

  if DetectCpuIsaLevel('/proc/cpuinfo', CpuLevel, CpuError) and (CpuLevel >= 3) then
  begin
    Inc(Total);
    if RunChildSample(V3.BinaryPath, 'v3', 2000000,
      Elapsed, ErrorText) then
    begin
      Inc(Passed);
      WriteLn('PASS: AVX2 v3 child executes only on a v3-capable host');
    end
    else
      WriteLn('FAIL: AVX2 v3 child: ', ErrorText);
  end
  else
    WriteLn('SKIP: runtime v3 - common CPU ISA level is below v3 or unknown');

  Inc(Total);
  if (BaselineProfile.HardwareLevel = 1) and
     (V3Profile.HardwareLevel = 3) and
     (BaselineProfile.CpuTarget <> V3Profile.CpuTarget) and
     (BaselineProfile.FpuTarget <> V3Profile.FpuTarget) then
  begin
    Inc(Passed);
    WriteLn('PASS: compiler profiles are distinct and match v1/v3');
  end
  else
    WriteLn('FAIL: baseline and v3 compiler profiles were not distinct');

  { Каталог створено цим процесом (перевірено вище): прибираємо. }
  RemoveTree(Root);
  WriteLn('Перевірок: ', Total, ', провалів: ', Total - Passed);
  if Passed <> Total then
    Halt(1);
  WriteLn('WSM_CPU_BENCH_SELFTEST_OK');
end;

procedure RunAcceptance(const CompilerPath, SourceDir, OutputDir: string;
  Samples: LongInt; Iterations: LongWord);
var
  FpcVersion, TargetCPU, TargetOS, CpuModel, ErrorText: string;
  CpuLevel: Byte;
  BaselineProfile, V3Profile: TFpcBuildProfile;
  Baseline, V3: TBenchArtifact;
  BaselineTimes, V3Times: TUInt64Array;
  BaselineStats, V3Stats: TBenchStats;
  Elapsed: QWord;
  I: LongInt;
  ReportPath: string;
begin
  if not ReadCpuModel(CpuModel, ErrorText) then
    Fail('не вдалося визначити модель CPU: ' + ErrorText);
  if Pos(ExpectedOwnerCpu, LowerCase(CpuModel)) = 0 then
    Fail('acceptance призначений для Skylake i5-6400; виявлено: ' + CpuModel);
  if not DetectCpuIsaLevel('/proc/cpuinfo', CpuLevel, ErrorText) then
    Fail('ISA-рівень CPU не підтверджено: ' + ErrorText);
  if CpuLevel <> 3 then
    Fail('для Skylake acceptance очікується спільний x86-64-v3 без AVX-512; виявлено v' +
      IntToStr(CpuLevel));

  if DirectoryExists(OutputDir) or FileExists(OutputDir) then
    Fail('каталог результатів уже існує, не перезаписую: ' + OutputDir);
  if not ForceDirectories(OutputDir) then
    Fail('не вдалося створити каталог результатів: ' + OutputDir);

  PrepareArtifacts(CompilerPath, SourceDir, OutputDir, FpcVersion,
    TargetCPU, TargetOS, CpuLevel, CpuModel, BaselineProfile,
    V3Profile, Baseline, V3);

  if not RunChildSample(Baseline.BinaryPath, 'baseline', 2000000,
    Elapsed, ErrorText) then
    Fail('baseline warm-up: ' + ErrorText);
  if not RunChildSample(V3.BinaryPath, 'v3', 2000000,
    Elapsed, ErrorText) then
    Fail('v3 warm-up: ' + ErrorText);

  SetLength(BaselineTimes, Samples);
  SetLength(V3Times, Samples);
  for I := 0 to Samples - 1 do
  begin
    if (I mod 2) = 0 then
    begin
      if not RunChildSample(Baseline.BinaryPath, 'baseline',
        Iterations, BaselineTimes[I], ErrorText) then
        Fail('baseline sample ' + IntToStr(I + 1) + ': ' + ErrorText);
      if not RunChildSample(V3.BinaryPath, 'v3',
        Iterations, V3Times[I], ErrorText) then
        Fail('v3 sample ' + IntToStr(I + 1) + ': ' + ErrorText);
    end
    else
    begin
      if not RunChildSample(V3.BinaryPath, 'v3',
        Iterations, V3Times[I], ErrorText) then
        Fail('v3 sample ' + IntToStr(I + 1) + ': ' + ErrorText);
      if not RunChildSample(Baseline.BinaryPath, 'baseline',
        Iterations, BaselineTimes[I], ErrorText) then
        Fail('baseline sample ' + IntToStr(I + 1) + ': ' + ErrorText);
    end;
  end;

  BaselineStats := Summarize(BaselineTimes, Iterations, 4, ErrorText);
  if ErrorText <> '' then
    Fail('baseline: ' + ErrorText);
  V3Stats := Summarize(V3Times, Iterations, 8, ErrorText);
  if ErrorText <> '' then
    Fail('v3: ' + ErrorText);
  ReportPath := IncludeTrailingPathDelimiter(OutputDir) + 'report.md';
  WriteAcceptanceReport(ReportPath, CpuModel, FpcVersion, TargetCPU,
    TargetOS, CpuLevel, BaselineProfile, V3Profile, Iterations,
    BaselineTimes, V3Times, BaselineStats, V3Stats);

  WriteLn('Звіт: ', ReportPath);
  WriteLn('baseline median lane-ops/s: ', NumberText(BaselineStats.Median));
  WriteLn('v3 median lane-ops/s: ', NumberText(V3Stats.Median));
  WriteLn('спостережене відношення v3/baseline: ',
    NumberText(V3Stats.Median / BaselineStats.Median), 'x');
  if BaselineStats.Noisy or V3Stats.Noisy then
    WriteLn('УВАГА: розкид перевищує 5%; повторіть вимірювання під контрольованим навантаженням.');
  WriteLn('Дизасемблерні докази: ', Baseline.DisassemblyPath, ' ; ',
    V3.DisassemblyPath);
end;

procedure Usage;
begin
  WriteLn('WSM CPU hot-loop evidence harness');
  WriteLn('  wsm-cpu-bench --selftest [--fpc PATH]');
  WriteLn('  wsm-cpu-bench --acceptance [--fpc PATH] [--output DIR] [--samples N] [--iterations N]');
  WriteLn('');
  WriteLn('--acceptance runs only on the owner Skylake i5-6400 with common ISA v3.');
  WriteLn('--selftest compiles/disassembles both variants and runs v3 only when CPU evidence permits.');
end;

var
  Mode, CompilerPath, SourceDir, OutputDir: string;
  Samples: LongInt;
  Iterations: Int64;
  ParseError, I: LongInt;
begin
  if ParamCount < 1 then
  begin
    Usage;
    Halt(2);
  end;
  Mode := ParamStr(1);
  CompilerPath := 'fpc';
  OutputDir := '';
  Samples := DefaultSamples;
  Iterations := DefaultIterations;
  I := 2;
  while I <= ParamCount do
  begin
    if I = ParamCount then
      Fail('після ' + ParamStr(I) + ' немає значення');
    if ParamStr(I) = '--fpc' then
      CompilerPath := ParamStr(I + 1)
    else if ParamStr(I) = '--output' then
      OutputDir := ParamStr(I + 1)
    else if ParamStr(I) = '--samples' then
    begin
      Val(ParamStr(I + 1), Samples, ParseError);
      if (ParseError <> 0) or (Samples < MinimumSamples) or
         (Samples > MaximumSamples) then
        Fail('--samples має бути в межах 5..31');
    end
    else if ParamStr(I) = '--iterations' then
    begin
      Val(ParamStr(I + 1), Iterations, ParseError);
      if (ParseError <> 0) or (Iterations < 1) or
         (Iterations > 1000000000) then
        Fail('--iterations має бути в межах 1..1000000000');
    end
    else
      Fail('невідомий аргумент: ' + ParamStr(I));
    Inc(I, 2);
  end;

  SourceDir := FindSourceDir;
  if SourceDir = '' then
    Fail('не знайдено tools/pascal/wsm_cpu_bench_child.pas');
  if Mode = '--selftest' then
    RunSelfTest(CompilerPath, SourceDir)
  else if Mode = '--acceptance' then
  begin
    if OutputDir = '' then
      OutputDir := ExpandFileName('build/wsm-cpu-bench-' + IntToStr(ProcessId));
    RunAcceptance(CompilerPath, SourceDir, ExpandFileName(OutputDir),
      Samples, LongWord(Iterations));
  end
  else
    Usage;
end.
