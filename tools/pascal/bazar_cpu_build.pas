{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Вибір і виконання локальної збірки FPC для Bazar.

  Назви -Cp/-Op/-Cf не вгадуються: вони перевіряються за фактичними
  списками fpc -ic та fpc -if. Cache key включає source SHA-256, версію
  компілятора та точний вибраний профіль.
}
{$mode objfpc}{$H+}

unit bazar_cpu_build;

interface

uses
  SysUtils, Classes;

type
  TFpcBuildProfile = record
    HardwareLevel: Byte;
    CpuTarget: string;          { -Cp }
    OptimizationTarget: string; { -Op }
    FpuTarget: string;          { -Cf }
  end;

function SelectFpcBuildProfile(const CpuOptions, FpuOptions: string;
  HardwareLevel: Byte; out Profile: TFpcBuildProfile;
  out ErrorText: string): Boolean;

function FpcBuildCacheKey(const PackageStem, SourceHash, FpcVersion,
  TargetCPU, TargetOS: string; const Profile: TFpcBuildProfile): string;

{ Запитує саме вказаний FPC: -ic, -if та -iW. }
function ProbeFpc(const CompilerPath: string; out CpuOptions, FpuOptions,
  FpcVersion, TargetCPU, TargetOS, ErrorText: string): Boolean;

{ Компілює один кореневий проєкт у виділені теки output/units без shell. }
function CompileFpcProject(const CompilerPath, SourceDir, ProjectFile,
  OutputDir, UnitDir, OutputName: string; const Profile: TFpcBuildProfile;
  KeepAssembler: Boolean; out CompilerLog, ErrorText: string): Boolean;

implementation

uses
  bazar_sha256, bazar_nar
{$IFNDEF WSM_WASI}
  , Process
{$ENDIF}
  ;

function IsTokenChar(C: Char): Boolean;
begin
  Result := (C in ['A'..'Z', 'a'..'z', '0'..'9', '-', '_']);
end;

function TokenIsOption(const Token, Wanted: string): Boolean;
var
  T: string;
begin
  T := UpperCase(Token);
  if (Copy(T, 1, 3) = '-CP') or (Copy(T, 1, 3) = '-CF') or
     (Copy(T, 1, 3) = '-OP') then
    Delete(T, 1, 3);
  Result := T = UpperCase(Wanted);
end;

function OptionListed(const Output, Wanted: string): Boolean;
var
  I: Integer;
  Token: string;
begin
  Result := False;
  Token := '';
  for I := 1 to Length(Output) + 1 do
  begin
    if (I <= Length(Output)) and IsTokenChar(Output[I]) then
      Token := Token + Output[I]
    else if Token <> '' then
    begin
      if TokenIsOption(Token, Wanted) then
        Exit(True);
      Token := '';
    end;
  end;
end;

function ProfileTargets(const CpuOptions, FpuOptions: string;
  HardwareLevel: Byte; const CpuName, FpuName: string;
  out Profile: TFpcBuildProfile): Boolean;
begin
  Result := OptionListed(CpuOptions, CpuName) and
            OptionListed(FpuOptions, FpuName);
  if not Result then
    Exit;
  Profile.HardwareLevel := HardwareLevel;
  Profile.CpuTarget := CpuName;
  Profile.OptimizationTarget := CpuName;
  Profile.FpuTarget := FpuName;
end;

function SelectFpcBuildProfile(const CpuOptions, FpuOptions: string;
  HardwareLevel: Byte; out Profile: TFpcBuildProfile;
  out ErrorText: string): Boolean;
var
  StandardName, LegacyCpu, LegacyFpu: string;
begin
  FillChar(Profile, SizeOf(Profile), 0);
  ErrorText := '';
  Result := False;
  if (HardwareLevel < 1) or (HardwareLevel > 4) then
  begin
    ErrorText := 'апаратний рівень має бути v1..v4';
    Exit;
  end;

  StandardName := 'X86-64-V' + IntToStr(HardwareLevel);
  if ProfileTargets(CpuOptions, FpuOptions, HardwareLevel,
    StandardName, StandardName, Profile) then
    Exit(True);

  { FPC 3.2.x x86_64 legacy targets. Presence is checked against -ic/-if. }
  case HardwareLevel of
    1:
      begin
        LegacyCpu := 'ATHLON64';
        LegacyFpu := 'SSE64';
      end;
    2:
      begin
        LegacyCpu := 'COREI';
        LegacyFpu := 'SSE42';
      end;
    3:
      begin
        LegacyCpu := 'COREAVX2';
        LegacyFpu := 'AVX2';
      end;
  else
    begin
      ErrorText := 'цей FPC не надає підтверджену x86-64-v4 ціль; ' +
        'потрібна пара X86-64-V4 у fpc -ic та fpc -if';
      Exit;
    end;
  end;

  if ProfileTargets(CpuOptions, FpuOptions, HardwareLevel,
    LegacyCpu, LegacyFpu, Profile) then
    Exit(True);

  ErrorText := 'FPC не має підтвердженої пари -Cp/-Op/-Cf для v' +
    IntToStr(HardwareLevel) + '; перевірте fpc -ic та fpc -if';
end;

function IsSafeStem(const S: string): Boolean;
var
  I: Integer;
begin
  Result := (S <> '') and (Length(S) <= 127) and (S[1] <> '.');
  if not Result then
    Exit;
  for I := 1 to Length(S) do
    if not (S[I] in ['a'..'z', 'A'..'Z', '0'..'9', '.', '_', '+', '-']) then
      Exit(False);
end;

function IsHexDigest(const S: string): Boolean;
var
  I: Integer;
begin
  Result := Length(S) = 64;
  if not Result then
    Exit;
  for I := 1 to Length(S) do
    if not (UpCase(S[I]) in ['0'..'9', 'A'..'F']) then
      Exit(False);
end;

function IsSafeAtom(const S: string): Boolean;
var
  I: Integer;
begin
  Result := (S <> '') and (Length(S) <= 32);
  if not Result then
    Exit;
  for I := 1 to Length(S) do
    if not (S[I] in ['a'..'z', 'A'..'Z', '0'..'9', '-', '_']) then
      Exit(False);
end;

function IsSafeVersion(const S: string): Boolean;
var
  I: Integer;
begin
  { FPC -iW returns a descriptive identity, for example
    "3.2.2+dfsg-32 [2024/01/05] for x86_64". It is hashed into the key,
    not used as a path; reject only empty, oversized or control-bearing data. }
  Result := (S <> '') and (Length(S) <= 128);
  if not Result then
    Exit;
  for I := 1 to Length(S) do
    if (Ord(S[I]) < 32) or (Ord(S[I]) = 127) then
      Exit(False);
end;

function FpcBuildCacheKey(const PackageStem, SourceHash, FpcVersion,
  TargetCPU, TargetOS: string; const Profile: TFpcBuildProfile): string;
var
  Material: string;
begin
  if not IsSafeStem(PackageStem) then
    raise Exception.Create('недопустиме ім''я пакета для cache key');
  if not IsHexDigest(SourceHash) then
    raise Exception.Create('source SHA-256 має містити рівно 64 hex-літери');
  if not IsSafeVersion(FpcVersion) then
    raise Exception.Create('недопустима версія FPC для cache key');
  if not IsSafeAtom(TargetCPU) or not IsSafeAtom(TargetOS) then
    raise Exception.Create('недопустима цільова платформа FPC для cache key');
  if (Profile.HardwareLevel < 1) or (Profile.HardwareLevel > 4) then
    raise Exception.Create('недопустимий апаратний рівень у build profile');
  if not IsSafeAtom(Profile.CpuTarget) or
     not IsSafeAtom(Profile.OptimizationTarget) or
     not IsSafeAtom(Profile.FpuTarget) then
    raise Exception.Create('недопустима ціль компілятора у build profile');

  Material := 'bazar-fpc-build-v1' + #10 +
    PackageStem + #10 +
    LowerCase(SourceHash) + #10 +
    FpcVersion + #10 +
    TargetCPU + #10 +
    TargetOS + #10 +
    'v' + IntToStr(Profile.HardwareLevel) + #10 +
    Profile.CpuTarget + #10 +
    Profile.OptimizationTarget + #10 +
    Profile.FpuTarget + #10 +
    '-Mobjfpc -Sh -O2';
  Result := 'v' + IntToStr(Profile.HardwareLevel) + '-' +
    Sha256String(Material);
end;

{$IFNDEF WSM_WASI}
{ Drain the child's pipe while it is running. Waiting first can deadlock:
  the child fills the bounded OS pipe and cannot exit while the parent waits. }
procedure CaptureProcessOutput(P: TProcess; out OutputText: string;
  out ExitCode: Integer);
var
  Captured: TMemoryStream;
  Lines: TStringList;
  Buffer: array[0..8191] of Byte;
  Available: DWord;
  Chunk: LongInt;
begin
  OutputText := '';
  ExitCode := -1;
  Captured := TMemoryStream.Create;
  Lines := TStringList.Create;
  try
    repeat
      Available := P.Output.NumBytesAvailable;
      if Available > 0 then
      begin
        if Available > SizeOf(Buffer) then
          Chunk := SizeOf(Buffer)
        else
          Chunk := LongInt(Available);
        Chunk := P.Output.Read(Buffer, Chunk);
        if Chunk > 0 then
          Captured.WriteBuffer(Buffer, Chunk);
      end
      else if P.Running then
        Sleep(2);
    until (Available = 0) and not P.Running;

    ExitCode := P.ExitStatus;
    Captured.Position := 0;
    Lines.LoadFromStream(Captured);
    OutputText := Lines.Text;
  finally
    Lines.Free;
    Captured.Free;
  end;
end;

function RunFpc(const CompilerPath, WorkingDir, Query: string;
  const Parameters: array of string; out OutputText: string;
  out ExitCode: Integer; out ErrorText: string): Boolean;
var
  P: TProcess;
  I: Integer;
begin
  Result := False;
  OutputText := '';
  ErrorText := '';
  ExitCode := -1;
  if CompilerPath = '' then
  begin
    ErrorText := 'не задано шлях до FPC';
    Exit;
  end;
  P := TProcess.Create(nil);
  try
    P.Executable := CompilerPath;
    if WorkingDir <> '' then
      P.CurrentDirectory := WorkingDir;
    if Query <> '' then
      P.Parameters.Add(Query);
    for I := Low(Parameters) to High(Parameters) do
      P.Parameters.Add(Parameters[I]);
    P.Options := [poUsePipes, poStderrToOutPut];
    try
      P.Execute;
      CaptureProcessOutput(P, OutputText, ExitCode);
      Result := ExitCode = 0;
      if not Result then
        ErrorText := Trim(OutputText);
    except
      on E: Exception do
      begin
        ErrorText := E.Message;
        ExitCode := -1;
      end;
    end;
  finally
    P.Free;
  end;
end;

function ProbeFpc(const CompilerPath: string; out CpuOptions, FpuOptions,
  FpcVersion, TargetCPU, TargetOS, ErrorText: string): Boolean;
var
  ExitCode: Integer;
  OutputText: string;
begin
  CpuOptions := '';
  FpuOptions := '';
  FpcVersion := '';
  TargetCPU := '';
  TargetOS := '';
  ErrorText := '';
  Result := False;

  if not RunFpc(CompilerPath, '', '-ic', [], OutputText, ExitCode, ErrorText) then
  begin
    ErrorText := 'fpc -ic не виконався: ' + ErrorText;
    Exit;
  end;
  CpuOptions := OutputText;

  if not RunFpc(CompilerPath, '', '-if', [], OutputText, ExitCode, ErrorText) then
  begin
    ErrorText := 'fpc -if не виконався: ' + ErrorText;
    Exit;
  end;
  FpuOptions := OutputText;

  if not RunFpc(CompilerPath, '', '-iW', [], OutputText, ExitCode, ErrorText) then
  begin
    ErrorText := 'fpc -iW не виконався: ' + ErrorText;
    Exit;
  end;
  FpcVersion := Trim(OutputText);
  if FpcVersion = '' then
  begin
    ErrorText := 'fpc -iW повернув порожню версію';
    Exit;
  end;

  if not RunFpc(CompilerPath, '', '-iTP', [], OutputText, ExitCode, ErrorText) then
  begin
    ErrorText := 'fpc -iTP не виконався: ' + ErrorText;
    Exit;
  end;
  TargetCPU := LowerCase(Trim(OutputText));
  if not IsSafeAtom(TargetCPU) then
  begin
    ErrorText := 'fpc -iTP повернув недопустимий target CPU';
    Exit;
  end;

  if not RunFpc(CompilerPath, '', '-iTO', [], OutputText, ExitCode, ErrorText) then
  begin
    ErrorText := 'fpc -iTO не виконався: ' + ErrorText;
    Exit;
  end;
  TargetOS := LowerCase(Trim(OutputText));
  if not IsSafeAtom(TargetOS) then
  begin
    ErrorText := 'fpc -iTO повернув недопустиму target OS';
    Exit;
  end;
  Result := True;
end;

function SafeBuildFileName(const S: string): Boolean;
var
  I: Integer;
begin
  Result := (S <> '') and (Length(S) <= 127) and
    (S <> '.') and (S <> '..') and (ExtractFileName(S) = S);
  if not Result then
    Exit;
  for I := 1 to Length(S) do
    if not (S[I] in ['a'..'z', 'A'..'Z', '0'..'9', '.', '_', '+', '-']) then
      Exit(False);
end;

function CompileFpcProject(const CompilerPath, SourceDir, ProjectFile,
  OutputDir, UnitDir, OutputName: string; const Profile: TFpcBuildProfile;
  KeepAssembler: Boolean; out CompilerLog, ErrorText: string): Boolean;
var
  P: TProcess;
  SourcePath, FullSourceDir, FullOutputDir, FullUnitDir, BuiltFile: string;
  ExitCode: Integer;
begin
  Result := False;
  CompilerLog := '';
  ErrorText := '';
  if (Profile.HardwareLevel < 1) or (Profile.HardwareLevel > 4) or
     (Profile.CpuTarget = '') or (Profile.OptimizationTarget = '') or
     (Profile.FpuTarget = '') then
  begin
    ErrorText := 'неповний профіль компіляції';
    Exit;
  end;
  if not SafeBuildFileName(ProjectFile) then
  begin
    ErrorText := 'проєкт має бути файлом у корені пакета, без шляху';
    Exit;
  end;
  if not SafeBuildFileName(OutputName) then
  begin
    ErrorText := 'ім''я вихідної програми має бути одним ім''ям файла';
    Exit;
  end;
  FullSourceDir := ExpandFileName(SourceDir);
  SourcePath := IncludeTrailingPathDelimiter(FullSourceDir) + ProjectFile;
  if IsLink(FullSourceDir) or not DirectoryExists(FullSourceDir) then
  begin
    ErrorText := 'каталог джерел не знайдено або це символьне посилання';
    Exit;
  end;
  if IsLink(SourcePath) or not IsRegularFile(SourcePath) then
  begin
    ErrorText := 'файл проєкту не знайдено або це не звичайний файл: ' + ProjectFile;
    Exit;
  end;
  if not ((LowerCase(ExtractFileExt(ProjectFile)) = '.pas') or
          (LowerCase(ExtractFileExt(ProjectFile)) = '.pp') or
          (LowerCase(ExtractFileExt(ProjectFile)) = '.lpr')) then
  begin
    ErrorText := 'проєкт має бути .pas, .pp або .lpr';
    Exit;
  end;

  FullOutputDir := ExpandFileName(OutputDir);
  FullUnitDir := ExpandFileName(UnitDir);
  if (FullOutputDir = '') or (FullUnitDir = '') or
     (FullOutputDir = FullSourceDir) or (FullUnitDir = FullSourceDir) then
  begin
    ErrorText := 'потрібні окремі теки для результату та unit-файлів';
    Exit;
  end;
  if IsLink(FullOutputDir) or IsLink(FullUnitDir) then
  begin
    ErrorText := 'теки результату не можуть бути символьними посиланнями';
    Exit;
  end;
  if not ForceDirectories(FullOutputDir) or not ForceDirectories(FullUnitDir) then
  begin
    ErrorText := 'не вдалося створити теки для результату компіляції';
    Exit;
  end;
  BuiltFile := IncludeTrailingPathDelimiter(FullOutputDir) + OutputName;
  if FileExists(BuiltFile) or DirectoryExists(BuiltFile) or IsLink(BuiltFile) then
  begin
    ErrorText := 'вихідний файл уже існує, не перезаписую: ' + BuiltFile;
    Exit;
  end;

  P := TProcess.Create(nil);
  try
    P.Executable := CompilerPath;
    P.CurrentDirectory := FullSourceDir;
    P.Parameters.Add('-B');
    P.Parameters.Add('-Mobjfpc');
    P.Parameters.Add('-Sh');
    P.Parameters.Add('-O2');
    P.Parameters.Add('-vewn');
    P.Parameters.Add('-Cp' + Profile.CpuTarget);
    P.Parameters.Add('-Op' + Profile.OptimizationTarget);
    P.Parameters.Add('-Cf' + Profile.FpuTarget);
    P.Parameters.Add('-FE' + FullOutputDir);
    P.Parameters.Add('-FU' + FullUnitDir);
    P.Parameters.Add('-Fu' + FullSourceDir);
    if KeepAssembler then
    begin
      P.Parameters.Add('-a');
      P.Parameters.Add('-al');
    end;
    P.Parameters.Add('-o' + OutputName);
    P.Parameters.Add(ProjectFile);
    P.Options := [poUsePipes, poStderrToOutPut];
    try
      P.Execute;
      CaptureProcessOutput(P, CompilerLog, ExitCode);
    except
      on E: Exception do
      begin
        ErrorText := E.Message;
        Exit;
      end;
    end;
  finally
    P.Free;
  end;

  if ExitCode <> 0 then
  begin
    ErrorText := Trim(CompilerLog);
    if ErrorText = '' then
      ErrorText := 'FPC завершився з кодом ' + IntToStr(ExitCode);
    Exit;
  end;
  if not IsRegularFile(BuiltFile) then
  begin
    ErrorText := 'FPC повідомив про успіх, але не створив звичайний файл: ' + BuiltFile;
    Exit;
  end;
  Result := True;
end;
{$ELSE}
function ProbeFpc(const CompilerPath: string; out CpuOptions, FpuOptions,
  FpcVersion, TargetCPU, TargetOS, ErrorText: string): Boolean;
begin
  CpuOptions := '';
  FpuOptions := '';
  FpcVersion := '';
  TargetCPU := '';
  TargetOS := '';
  ErrorText := 'локальна компіляція недоступна у WASI-оточенні';
  Result := False;
end;

function CompileFpcProject(const CompilerPath, SourceDir, ProjectFile,
  OutputDir, UnitDir, OutputName: string; const Profile: TFpcBuildProfile;
  KeepAssembler: Boolean; out CompilerLog, ErrorText: string): Boolean;
begin
  CompilerLog := '';
  ErrorText := 'локальна компіляція недоступна у WASI-оточенні';
  Result := False;
end;
{$ENDIF}

end.
