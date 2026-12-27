{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Вибір і виконання локальної збірки FPC для Bazar.

  Назви -Cp/-Op/-Cf не вгадуються: вони перевіряються за фактичними
  списками fpc -ic та fpc -if. Cache key включає source SHA-256, версію,
  SHA-256 кінцевого executable компілятора, defines і профіль цілі.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}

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

{ Обмежений CSV Pascal conditional symbols; без shell options. }
function BuildDefinesValid(const DefinesCsv: string): Boolean;
function BuildDefinesCount(const DefinesCsv: string): LongInt;
function BuildDefineAt(const DefinesCsv: string; Index: LongInt): string;

function SelectFpcBuildProfile(const CpuOptions, FpuOptions: string;
  HardwareLevel: Byte; var Profile: TFpcBuildProfile;
  var ErrorText: string): Boolean;

function FpcBuildCacheKey(const PackageStem, SourceHash, FpcVersion,
  TargetCPU, TargetOS: string; const Profile: TFpcBuildProfile;
  var Key: string; var ErrorText: string): Boolean;
function FpcBuildCacheKeyWithDefines(const PackageStem, SourceHash,
  FpcVersion, TargetCPU, TargetOS: string; const Profile: TFpcBuildProfile;
  const DefinesCsv: string; var Key: string; var ErrorText: string): Boolean;
{ Новий ключ враховує SHA-256 точного виконуваного файла компілятора. }
function FpcBuildCacheKeyWithCompilerAndDefines(const PackageStem, SourceHash,
  FpcVersion, CompilerPath, CompilerSha256, BackendPath, BackendSha256,
  TargetCPU, TargetOS: string; const Profile: TFpcBuildProfile;
  const DefinesCsv: string; var Key: string; var ErrorText: string): Boolean;

{ Fingerprint кінцевого executable: безпечне розв'язання ланцюга symlink,
  після чого обов'язково звичайний виконуваний файл. Цикл/зламане посилання
  або не-звичайна ціль відхиляються. }
function FpcCompilerFingerprint(const CompilerPath: string;
  var ResolvedPath, Digest, ErrorText: string): Boolean;
{ Знімає саме default backend, який вибирає FPC driver через -PB. }
function FpcBackendFingerprint(const CompilerPath: string;
  var BackendPath, Digest, ErrorText: string): Boolean;

{ Запитує саме вказаний FPC: -ic, -if та -iW. }
function ProbeFpc(const CompilerPath: string; var CpuOptions, FpuOptions,
  FpcVersion, TargetCPU, TargetOS, ErrorText: string): Boolean;

{ Компілює один кореневий проєкт у виділені теки output/units без shell. }
function CompileFpcProject(const CompilerPath, SourceDir, ProjectFile,
  OutputDir, UnitDir, OutputName: string; const Profile: TFpcBuildProfile;
  KeepAssembler: Boolean; var CompilerLog, ErrorText: string): Boolean;
function CompileFpcProjectWithDefines(const CompilerPath, SourceDir,
  ProjectFile, OutputDir, UnitDir, OutputName: string;
  const Profile: TFpcBuildProfile; const DefinesCsv: string;
  KeepAssembler: Boolean; var CompilerLog, ErrorText: string): Boolean;

{ Запустити програму з аргументами (без shell) і зібрати її вивід: stdout і
  stderr разом, код виходу в ExitCode. Спільне для FPC і Кісточки. }
function RunCapture(const ExePath, WorkingDir: string;
  const Parameters: array of string; var OutputText: string;
  var ExitCode: LongInt; var ErrorText: string): Boolean;

implementation

uses
  bazar_hex, bazar_sha256, bazar_nar
{$IFDEF UNIX}
  , BaseUnix
{$ENDIF}
{$IFNDEF WSM_WASI}
  , Process
{$ENDIF}
  ;

function BuildDefinesValid(const DefinesCsv: string): Boolean;
var
  StartAt, StopAt, I, J, Count: LongInt;
  Symbol: string;
  Seen: array[0..15] of string;
begin
  BuildDefinesValid := False;
  if DefinesCsv = '' then
    Exit(True);
  if Length(DefinesCsv) > 1024 then
    Exit;
  StartAt := 1;
  Count := 0;
  while StartAt <= Length(DefinesCsv) do
  begin
    StopAt := StartAt;
    while (StopAt <= Length(DefinesCsv)) and (DefinesCsv[StopAt] <> ',') do
      Inc(StopAt);
    Symbol := Copy(DefinesCsv, StartAt, StopAt - StartAt);
    if (Symbol = '') or (Length(Symbol) > 63) or (Count >= 16) then
      Exit;
    { CPU/ABI/OS evidence belongs to the validated compiler target, never -d. }
    if (Length(Symbol) < 5) or
       (UpperCase(Copy(Symbol, 1, 4)) <> 'WSM_') then
      Exit;
    { Власний namespace не дає підробляти target evidence підпрефіксами. }
    if (UpperCase(Copy(Symbol, 1, 8)) = 'WSM_CPU_') or
       (UpperCase(Copy(Symbol, 1, 11)) = 'WSM_TARGET_') or
       (UpperCase(Copy(Symbol, 1, 8)) = 'WSM_ABI_') or
       (UpperCase(Copy(Symbol, 1, 11)) = 'WSM_ENDIAN_') or
       (UpperCase(Copy(Symbol, 1, 7)) = 'WSM_OS_') or
       (UpperCase(Copy(Symbol, 1, 9)) = 'WSM_ARCH_') then
      Exit;
    if not (Symbol[1] in ['A'..'Z', 'a'..'z', '_']) then
      Exit;
    for I := 2 to Length(Symbol) do
      if not (Symbol[I] in ['A'..'Z', 'a'..'z', '0'..'9', '_']) then
        Exit;
    for J := 0 to Count - 1 do
      if SameText(Seen[J], Symbol) then
        Exit;
    Seen[Count] := Symbol;
    Inc(Count);
    if StopAt > Length(DefinesCsv) then
      Break;
    if StopAt = Length(DefinesCsv) then
      Exit;
    StartAt := StopAt + 1;
  end;
  BuildDefinesValid := Count > 0;
end;

function BuildDefinesCount(const DefinesCsv: string): LongInt;
var
  I: LongInt;
begin
  BuildDefinesCount := 0;
  if DefinesCsv = '' then
    Exit;
  BuildDefinesCount := 1;
  for I := 1 to Length(DefinesCsv) do
    if DefinesCsv[I] = ',' then
      Inc(BuildDefinesCount);
end;

function BuildDefineAt(const DefinesCsv: string; Index: LongInt): string;
var
  StartAt, StopAt, Current: LongInt;
begin
  BuildDefineAt := '';
  if (Index < 0) or (Index >= BuildDefinesCount(DefinesCsv)) then
    Exit;
  StartAt := 1;
  Current := 0;
  while StartAt <= Length(DefinesCsv) do
  begin
    StopAt := StartAt;
    while (StopAt <= Length(DefinesCsv)) and (DefinesCsv[StopAt] <> ',') do
      Inc(StopAt);
    if Current = Index then
    begin
      BuildDefineAt := Copy(DefinesCsv, StartAt, StopAt - StartAt);
      Exit;
    end;
    Inc(Current);
    StartAt := StopAt + 1;
  end;
end;

function IsTokenChar(C: Char): Boolean;
begin
  IsTokenChar := (C in ['A'..'Z', 'a'..'z', '0'..'9', '-', '_']);
end;

function TokenIsOption(const Token, Wanted: string): Boolean;
var
  T: string;
begin
  T := UpperCase(Token);
  if (Copy(T, 1, 3) = '-CP') or (Copy(T, 1, 3) = '-CF') or
     (Copy(T, 1, 3) = '-OP') then
    Delete(T, 1, 3);
  TokenIsOption := T = UpperCase(Wanted);
end;

function OptionListed(const Output, Wanted: string): Boolean;
var
  I: LongInt;
  Token: string;
begin
  OptionListed := False;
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
  var Profile: TFpcBuildProfile): Boolean;
begin
  ProfileTargets := OptionListed(CpuOptions, CpuName) and
            OptionListed(FpuOptions, FpuName);
  if not ProfileTargets then
    Exit;
  Profile.HardwareLevel := HardwareLevel;
  Profile.CpuTarget := CpuName;
  Profile.OptimizationTarget := CpuName;
  Profile.FpuTarget := FpuName;
end;

function SelectFpcBuildProfile(const CpuOptions, FpuOptions: string;
  HardwareLevel: Byte; var Profile: TFpcBuildProfile;
  var ErrorText: string): Boolean;
var
  StandardName, LegacyCpu, LegacyFpu: string;
begin
  FillChar(Profile, SizeOf(Profile), 0);
  ErrorText := '';
  SelectFpcBuildProfile := False;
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
  I: LongInt;
begin
  IsSafeStem := (S <> '') and (Length(S) <= 127) and (S[1] <> '.');
  if not IsSafeStem then
    Exit;
  for I := 1 to Length(S) do
    if not (S[I] in ['a'..'z', 'A'..'Z', '0'..'9', '.', '_', '+', '-']) then
      Exit(False);
end;

function IsHexDigest(const S: string): Boolean;
begin
  { Обидва регістри, рівно 64 символи - як було. }
  IsHexDigest := IsHexLen(S, HexDigestLen, True);
end;

function IsSafeAtom(const S: string): Boolean;
var
  I: LongInt;
begin
  IsSafeAtom := (S <> '') and (Length(S) <= 32);
  if not IsSafeAtom then
    Exit;
  for I := 1 to Length(S) do
    if not (S[I] in ['a'..'z', 'A'..'Z', '0'..'9', '-', '_']) then
      Exit(False);
end;

function IsSafeVersion(const S: string): Boolean;
var
  I: LongInt;
begin
  { FPC -iW returns a descriptive identity, for example
    "3.2.2+dfsg-32 [2024/01/05] for x86_64". It is hashed into the key,
    not used as a path; reject only empty, oversized or control-bearing data. }
  IsSafeVersion := (S <> '') and (Length(S) <= 128);
  if not IsSafeVersion then
    Exit;
  for I := 1 to Length(S) do
    if (Ord(S[I]) < 32) or (Ord(S[I]) = 127) then
      Exit(False);
end;

function IsSafeExecutablePath(const S: string; AllowEmpty: Boolean): Boolean;
var
  I: LongInt;
begin
  IsSafeExecutablePath := AllowEmpty and (S = '');
  if IsSafeExecutablePath then
    Exit;
  if (S = '') or (Length(S) > 4096) then
    Exit(False);
  for I := 1 to Length(S) do
    if (Ord(S[I]) < 32) or (Ord(S[I]) = 127) then
      Exit(False);
  IsSafeExecutablePath := True;
end;

function FpcBuildCacheKeyWithDefines(const PackageStem, SourceHash,
  FpcVersion, TargetCPU, TargetOS: string; const Profile: TFpcBuildProfile;
  const DefinesCsv: string; var Key: string; var ErrorText: string): Boolean;
var
  Material: string;
begin
  Key := '';
  ErrorText := '';
  FpcBuildCacheKeyWithDefines := False;
  if not IsSafeStem(PackageStem) then
  begin
    ErrorText := 'недопустиме ім''я пакета для cache key';
    Exit;
  end;
  if not IsHexDigest(SourceHash) then
  begin
    ErrorText := 'source SHA-256 має містити рівно 64 hex-літери';
    Exit;
  end;
  if not IsSafeVersion(FpcVersion) then
  begin
    ErrorText := 'недопустима версія FPC для cache key';
    Exit;
  end;
  if not IsSafeAtom(TargetCPU) or not IsSafeAtom(TargetOS) then
  begin
    ErrorText := 'недопустима цільова платформа FPC для cache key';
    Exit;
  end;
  if (Profile.HardwareLevel < 1) or (Profile.HardwareLevel > 4) then
  begin
    ErrorText := 'недопустимий апаратний рівень у build profile';
    Exit;
  end;
  if not IsSafeAtom(Profile.CpuTarget) or
     not IsSafeAtom(Profile.OptimizationTarget) or
     not IsSafeAtom(Profile.FpuTarget) then
  begin
    ErrorText := 'недопустима ціль компілятора у build profile';
    Exit;
  end;
  if not BuildDefinesValid(DefinesCsv) then
  begin
    ErrorText := 'недопустимий список Pascal compile defines';
    Exit;
  end;

  if DefinesCsv = '' then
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
    '-Mfpc -Sh -O2'
  else
    Material := 'bazar-fpc-build-v2' + #10 +
      PackageStem + #10 +
      LowerCase(SourceHash) + #10 +
      FpcVersion + #10 +
      TargetCPU + #10 +
      TargetOS + #10 +
      'v' + IntToStr(Profile.HardwareLevel) + #10 +
      Profile.CpuTarget + #10 +
      Profile.OptimizationTarget + #10 +
      Profile.FpuTarget + #10 +
      'defines=' + DefinesCsv + #10 +
      '-Mfpc -Sh -O2';
  Key := 'v' + IntToStr(Profile.HardwareLevel) + '-' + Sha256String(Material);
  FpcBuildCacheKeyWithDefines := True;
end;

function FpcBuildCacheKeyWithCompilerAndDefines(const PackageStem,
  SourceHash, FpcVersion, CompilerPath, CompilerSha256, BackendPath,
  BackendSha256, TargetCPU, TargetOS: string;
  const Profile: TFpcBuildProfile; const DefinesCsv: string;
  var Key: string; var ErrorText: string): Boolean;
var
  Material: string;
begin
  Key := '';
  ErrorText := '';
  FpcBuildCacheKeyWithCompilerAndDefines := False;
  if not IsSafeStem(PackageStem) then
  begin
    ErrorText := 'недопустиме ім''я пакета для cache key';
    Exit;
  end;
  if not IsHexDigest(SourceHash) then
  begin
    ErrorText := 'source SHA-256 має містити рівно 64 hex-літери';
    Exit;
  end;
  if not IsSafeVersion(FpcVersion) then
  begin
    ErrorText := 'недопустима версія FPC для cache key';
    Exit;
  end;
  if not IsSafeExecutablePath(CompilerPath, False) or
     not IsHexDigest(CompilerSha256) then
  begin
    ErrorText := 'compiler path або SHA-256 недопустимий';
    Exit;
  end;
  if not IsSafeExecutablePath(BackendPath, True) then
  begin
    ErrorText := 'backend path має недопустимі символи або довжину';
    Exit;
  end;
  if (BackendPath = '') <> (BackendSha256 = '') then
  begin
    ErrorText := 'backend path і SHA-256 мають задаватися разом';
    Exit;
  end;
  if (BackendPath <> '') and not IsHexDigest(BackendSha256) then
  begin
    ErrorText := 'backend SHA-256 має містити рівно 64 hex-літери';
    Exit;
  end;
  if not IsSafeAtom(TargetCPU) or not IsSafeAtom(TargetOS) then
  begin
    ErrorText := 'недопустима цільова платформа FPC для cache key';
    Exit;
  end;
  if (Profile.HardwareLevel < 1) or (Profile.HardwareLevel > 4) then
  begin
    ErrorText := 'недопустимий апаратний рівень у build profile';
    Exit;
  end;
  if not IsSafeAtom(Profile.CpuTarget) or
     not IsSafeAtom(Profile.OptimizationTarget) or
     not IsSafeAtom(Profile.FpuTarget) then
  begin
    ErrorText := 'недопустима ціль компілятора у build profile';
    Exit;
  end;
  if not BuildDefinesValid(DefinesCsv) then
  begin
    ErrorText := 'недопустимий список Pascal compile defines';
    Exit;
  end;

  Material := 'bazar-fpc-build-v4' + #10 +
    PackageStem + #10 +
    LowerCase(SourceHash) + #10 +
    FpcVersion + #10 +
    'compiler-path=' + CompilerPath + #10 +
    'compiler-sha256=' + LowerCase(CompilerSha256) + #10 +
    'backend-path=' + BackendPath + #10 +
    'backend-sha256=' + LowerCase(BackendSha256) + #10 +
    TargetCPU + #10 +
    TargetOS + #10 +
    'v' + IntToStr(Profile.HardwareLevel) + #10 +
    Profile.CpuTarget + #10 +
    Profile.OptimizationTarget + #10 +
    Profile.FpuTarget + #10 +
    'defines=' + DefinesCsv + #10 +
    '-Mfpc -Sh -O2';
  Key := 'v' + IntToStr(Profile.HardwareLevel) + '-' + Sha256String(Material);
  FpcBuildCacheKeyWithCompilerAndDefines := True;
end;

function FpcBuildCacheKey(const PackageStem, SourceHash, FpcVersion,
  TargetCPU, TargetOS: string; const Profile: TFpcBuildProfile;
  var Key: string; var ErrorText: string): Boolean;
begin
  FpcBuildCacheKey := FpcBuildCacheKeyWithDefines(PackageStem, SourceHash,
    FpcVersion, TargetCPU, TargetOS, Profile, '', Key, ErrorText);
end;

{$IFNDEF WSM_WASI}
{ Повний шлях до виконуваного файла: голе ім'я шукаємо в PATH. }
function ResolveExe(const Name: string): string;
begin
  if Name = '' then
    Exit('');
  if Pos(PathDelim, Name) > 0 then
  begin
    if FileExists(Name) then
      ResolveExe := Name
    else
      ResolveExe := '';
    Exit;
  end;
  ResolveExe := FileSearch(Name, GetEnvironmentVariable('PATH'));
end;

function FpcCompilerFingerprint(const CompilerPath: string;
  var ResolvedPath, Digest, ErrorText: string): Boolean;
{$IFDEF UNIX}
var
  F: TFileStream;
  Buffer: array[0..4095] of Char;
  LinkTarget, NextPath: string;
  LinkLength, I: LongInt;
begin
  ResolvedPath := '';
  Digest := '';
  ErrorText := '';
  FpcCompilerFingerprint := False;
  ResolvedPath := ResolveExe(CompilerPath);
  if ResolvedPath = '' then
  begin
    ErrorText := 'не знайдено виконуваний файл компілятора: ' + CompilerPath;
    Exit;
  end;
  ResolvedPath := ExpandFileName(ResolvedPath);

  { /usr/bin/fpc зазвичай є посиланням на пакетний executable. Хешувати
    треба саме кінцевий файл, тому розв'язуємо кожне посилання явно. }
  for I := 1 to 16 do
  begin
    if not IsLink(ResolvedPath) then
      Break;
    FillChar(Buffer, SizeOf(Buffer), 0);
    LinkLength := fpReadLink(PChar(ResolvedPath), @Buffer[0],
      SizeOf(Buffer) - 1);
    if LinkLength <= 0 then
    begin
      ErrorText := 'не вдалося прочитати symlink компілятора: ' + ResolvedPath;
      Exit;
    end;
    SetString(LinkTarget, PChar(@Buffer[0]), LinkLength);
    if LinkTarget = '' then
    begin
      ErrorText := 'symlink компілятора має порожню ціль: ' + ResolvedPath;
      Exit;
    end;
    if LinkTarget[1] = PathDelim then
      NextPath := LinkTarget
    else
      NextPath := ExtractFileDir(ResolvedPath) + PathDelim + LinkTarget;
    NextPath := ExpandFileName(NextPath);
    if NextPath = ResolvedPath then
    begin
      ErrorText := 'цикл symlink у шляху компілятора: ' + ResolvedPath;
      Exit;
    end;
    ResolvedPath := NextPath;
  end;
  if IsLink(ResolvedPath) then
  begin
    ErrorText := 'ланцюг symlink компілятора перевищує 16 переходів';
    Exit;
  end;
  if not IsRegularFile(ResolvedPath) then
  begin
    ErrorText := 'компілятор має бути звичайним файлом: ' + ResolvedPath;
    Exit;
  end;
  if not IsExec(ResolvedPath) then
  begin
    ErrorText := 'файл компілятора не має права виконання: ' + ResolvedPath;
    Exit;
  end;
  F := TFileStream.Create(ResolvedPath, fmOpenRead or fmShareDenyWrite);
  Digest := LowerCase(Sha256Stream(F));
  F.Free;
  if not IsHexDigest(Digest) then
  begin
    Digest := '';
    ErrorText := 'не вдалося обчислити SHA-256 файла компілятора';
    Exit;
  end;
  FpcCompilerFingerprint := True;
end;
{$ELSE}
var
  F: TFileStream;
begin
  ResolvedPath := '';
  Digest := '';
  ErrorText := '';
  FpcCompilerFingerprint := False;
  ResolvedPath := ResolveExe(CompilerPath);
  if ResolvedPath = '' then
  begin
    ErrorText := 'не знайдено виконуваний файл компілятора: ' + CompilerPath;
    Exit;
  end;
  ResolvedPath := ExpandFileName(ResolvedPath);
  if not IsRegularFile(ResolvedPath) then
  begin
    ErrorText := 'компілятор має бути звичайним файлом: ' + ResolvedPath;
    Exit;
  end;
  F := TFileStream.Create(ResolvedPath, fmOpenRead or fmShareDenyWrite);
  Digest := LowerCase(Sha256Stream(F));
  F.Free;
  if not IsHexDigest(Digest) then
  begin
    Digest := '';
    ErrorText := 'не вдалося обчислити SHA-256 файла компілятора';
    Exit;
  end;
  FpcCompilerFingerprint := True;
end;
{$ENDIF}

function FpcBackendFingerprint(const CompilerPath: string;
  var BackendPath, Digest, ErrorText: string): Boolean;
var
  BackendName, HelpText, Candidate, Line, NameFromProbe,
    NameFromHelp, OutputText: string;
  Lines: TStringList;
  I, P, ExitCode: LongInt;
begin
  BackendPath := '';
  Digest := '';
  ErrorText := '';
  FpcBackendFingerprint := False;

  { -PB є канонічним запитом FPC driver щодо вибраного target backend. }
  if not RunCapture(CompilerPath, '', ['-PB'], OutputText, ExitCode,
    ErrorText) then
  begin
    ErrorText := 'fpc -PB не визначив target backend: ' + ErrorText;
    Exit;
  end;
  Lines := TStringList.Create;
  Lines.Text := OutputText;
  BackendName := '';
  for I := 0 to Lines.Count - 1 do
    if Trim(Lines[I]) <> '' then
    begin
      if BackendName <> '' then
      begin
        ErrorText := 'fpc -PB повернув більше одного рядка';
        Lines.Free;
        Exit;
      end;
      BackendName := Trim(Lines[I]);
    end;
  Lines.Free;
  if BackendName = '' then
  begin
    ErrorText := 'fpc -PB повернув порожню назву backend';
    Exit;
  end;

  { -h показує саме шлях до binary у рядку "[options]"; basename мусить
    збігатися з -PB, щоб не fingerprint-ити випадковий файл із PATH. }
  if not RunCapture(CompilerPath, '', ['-h'], HelpText, ExitCode,
    ErrorText) then
  begin
    ErrorText := 'fpc -h не дозволив визначити шлях target backend: ' + ErrorText;
    Exit;
  end;
  Lines := TStringList.Create;
  Lines.Text := HelpText;
  Candidate := '';
  for I := 0 to Lines.Count - 1 do
  begin
    Line := Trim(Lines[I]);
    P := Pos(' [options]', Line);
    if P > 1 then
    begin
      Candidate := Trim(Copy(Line, 1, P - 1));
      Break;
    end;
  end;
  Lines.Free;

  if Candidate = '' then
  begin
    { Деякі збірки -PB повертають повний шлях, тож це допустимий fallback. }
    if (Pos(PathDelim, BackendName) > 0) or FileExists(BackendName) then
      Candidate := BackendName
    else
    begin
      ErrorText := 'fpc -h не повернув шлях до target backend';
      Exit;
    end;
  end;

  NameFromProbe := LowerCase(ChangeFileExt(ExtractFileName(BackendName), ''));
  NameFromHelp := LowerCase(ChangeFileExt(ExtractFileName(Candidate), ''));
  if (NameFromProbe <> '') and (NameFromHelp <> NameFromProbe) then
  begin
    ErrorText := 'fpc -PB та fpc -h указують на різні target backend';
    Exit;
  end;

  if not FpcCompilerFingerprint(Candidate, BackendPath, Digest, ErrorText) then
  begin
    ErrorText := 'fingerprint target backend: ' + ErrorText;
    Exit;
  end;
  FpcBackendFingerprint := True;
end;

{ TProcess.RunCommandLoop drains stdout and stderr while the child runs.
  Waiting first can deadlock when the bounded OS pipe buffer fills. }
function RunProcessAndCapture(P: TProcess; var OutputText: string;
  var ExitCode: LongInt; var ErrorText: string): Boolean;
var
  StandardOutput, StandardError: string;
  LoopResult: LongInt;
begin
  OutputText := '';
  ErrorText := '';
  ExitCode := -1;
  P.RunCommandSleepTime := 2;
  LoopResult := P.RunCommandLoop(StandardOutput, StandardError, ExitCode);
  OutputText := StandardOutput;
  if StandardError <> '' then
  begin
    if OutputText <> '' then
      OutputText := OutputText + LineEnding;
    OutputText := OutputText + StandardError;
  end;
  RunProcessAndCapture := (LoopResult = 0) and (ExitCode = 0);
  if not RunProcessAndCapture then
  begin
    if LoopResult <> 0 then
      ErrorText := 'TProcess.RunCommandLoop не зміг зібрати вивід процесу'
    else if Trim(OutputText) <> '' then
      ErrorText := Trim(OutputText)
    else
      ErrorText := 'процес завершився з кодом ' + IntToStr(ExitCode);
  end;
end;

function RunFpc(const CompilerPath, WorkingDir, Query: string;
  const Parameters: array of string; var OutputText: string;
  var ExitCode: LongInt; var ErrorText: string): Boolean;
var
  P: TProcess;
  I: LongInt;
begin
  RunFpc := False;
  OutputText := '';
  ErrorText := '';
  ExitCode := -1;
  if CompilerPath = '' then
  begin
    ErrorText := 'не задано шлях до FPC';
    Exit;
  end;
  if ResolveExe(CompilerPath) = '' then
  begin
    ErrorText := 'не знайдено виконуваного файла компілятора';
    ErrorText := ErrorText + ': ' + CompilerPath;
    Exit;
  end;
  P := TProcess.Create(nil);
  P.Executable := ResolveExe(CompilerPath);
  if WorkingDir <> '' then
    P.CurrentDirectory := WorkingDir;
  if Query <> '' then
    P.Parameters.Add(Query);
  for I := Low(Parameters) to High(Parameters) do
    P.Parameters.Add(Parameters[I]);
  P.Options := [poUsePipes];
  RunFpc := RunProcessAndCapture(P, OutputText, ExitCode, ErrorText);
  P.Free;
end;

function ProbeFpc(const CompilerPath: string; var CpuOptions, FpuOptions,
  FpcVersion, TargetCPU, TargetOS, ErrorText: string): Boolean;
var
  ExitCode: LongInt;
  OutputText: string;
begin
  CpuOptions := '';
  FpuOptions := '';
  FpcVersion := '';
  TargetCPU := '';
  TargetOS := '';
  ErrorText := '';
  ProbeFpc := False;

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
  ProbeFpc := True;
end;

function SafeBuildFileName(const S: string): Boolean;
var
  I: LongInt;
begin
  SafeBuildFileName := (S <> '') and (Length(S) <= 127) and
    (S <> '.') and (S <> '..') and (ExtractFileName(S) = S);
  if not SafeBuildFileName then
    Exit;
  for I := 1 to Length(S) do
    if not (S[I] in ['a'..'z', 'A'..'Z', '0'..'9', '.', '_', '+', '-']) then
      Exit(False);
end;

function CompileFpcProjectWithDefines(const CompilerPath, SourceDir,
  ProjectFile, OutputDir, UnitDir, OutputName: string;
  const Profile: TFpcBuildProfile; const DefinesCsv: string;
  KeepAssembler: Boolean; var CompilerLog, ErrorText: string): Boolean;
var
  P: TProcess;
  SourcePath, FullSourceDir, FullOutputDir, FullUnitDir, BuiltFile: string;
  ExitCode, I: LongInt;
begin
  CompileFpcProjectWithDefines := False;
  CompilerLog := '';
  ErrorText := '';
  if (Profile.HardwareLevel < 1) or (Profile.HardwareLevel > 4) or
     (Profile.CpuTarget = '') or (Profile.OptimizationTarget = '') or
     (Profile.FpuTarget = '') then
  begin
    ErrorText := 'неповний профіль компіляції';
    Exit;
  end;
  if not BuildDefinesValid(DefinesCsv) then
  begin
    ErrorText := 'недопустимий список Pascal compile defines';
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

  if ResolveExe(CompilerPath) = '' then
  begin
    ErrorText := 'не знайдено виконуваного файла компілятора';
    ErrorText := ErrorText + ': ' + CompilerPath;
    Exit;
  end;
  P := TProcess.Create(nil);
  P.Executable := CompilerPath;
  P.CurrentDirectory := FullSourceDir;
  P.Parameters.Add('-B');
  P.Parameters.Add('-Mfpc');
  P.Parameters.Add('-Sh');
  P.Parameters.Add('-O2');
  P.Parameters.Add('-vewn');
  P.Parameters.Add('-Cp' + Profile.CpuTarget);
  P.Parameters.Add('-Op' + Profile.OptimizationTarget);
  P.Parameters.Add('-Cf' + Profile.FpuTarget);
  for I := 0 to BuildDefinesCount(DefinesCsv) - 1 do
    P.Parameters.Add('-d' + BuildDefineAt(DefinesCsv, I));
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
  P.Options := [poUsePipes];
  if not RunProcessAndCapture(P, CompilerLog, ExitCode, ErrorText) then
  begin
    if ErrorText = '' then
      ErrorText := Trim(CompilerLog);
    P.Free;
    Exit;
  end;
  P.Free;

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
  CompileFpcProjectWithDefines := True;
end;

function CompileFpcProject(const CompilerPath, SourceDir, ProjectFile,
  OutputDir, UnitDir, OutputName: string; const Profile: TFpcBuildProfile;
  KeepAssembler: Boolean; var CompilerLog, ErrorText: string): Boolean;
begin
  CompileFpcProject := CompileFpcProjectWithDefines(CompilerPath, SourceDir,
    ProjectFile, OutputDir, UnitDir, OutputName, Profile, '', KeepAssembler,
    CompilerLog, ErrorText);
end;

function RunCapture(const ExePath, WorkingDir: string;
  const Parameters: array of string; var OutputText: string;
  var ExitCode: LongInt; var ErrorText: string): Boolean;
var
  P: TProcess;
  I: LongInt;
begin
  RunCapture := False;
  OutputText := '';
  ErrorText := '';
  ExitCode := -1;
  if ExePath = '' then
  begin
    ErrorText := 'не задано шлях до програми';
    Exit;
  end;
  P := TProcess.Create(nil);
  P.Executable := ExePath;
  if WorkingDir <> '' then
    P.CurrentDirectory := WorkingDir;
  for I := 0 to Length(Parameters) - 1 do
    P.Parameters.Add(Parameters[I]);
  P.Options := [poUsePipes];
  RunCapture := RunProcessAndCapture(P, OutputText, ExitCode, ErrorText);
  P.Free;
end;

{$ELSE}
function FpcCompilerFingerprint(const CompilerPath: string;
  var ResolvedPath, Digest, ErrorText: string): Boolean;
begin
  ResolvedPath := '';
  Digest := '';
  ErrorText := 'fingerprint компілятора недоступний у WASI-оточенні';
  FpcCompilerFingerprint := False;
end;

function RunCapture(const ExePath, WorkingDir: string;
  const Parameters: array of string; var OutputText: string;
  var ExitCode: LongInt; var ErrorText: string): Boolean;
begin
  OutputText := '';
  ExitCode := -1;
  ErrorText := 'локальна компіляція недоступна у WASI-оточенні';
  RunCapture := False;
end;

function ProbeFpc(const CompilerPath: string; var CpuOptions, FpuOptions,
  FpcVersion, TargetCPU, TargetOS, ErrorText: string): Boolean;
begin
  CpuOptions := '';
  FpuOptions := '';
  FpcVersion := '';
  TargetCPU := '';
  TargetOS := '';
  ErrorText := 'локальна компіляція недоступна у WASI-оточенні';
  ProbeFpc := False;
end;

function CompileFpcProjectWithDefines(const CompilerPath, SourceDir,
  ProjectFile, OutputDir, UnitDir, OutputName: string;
  const Profile: TFpcBuildProfile; const DefinesCsv: string;
  KeepAssembler: Boolean; var CompilerLog, ErrorText: string): Boolean;
begin
  CompilerLog := '';
  ErrorText := 'локальна компіляція недоступна у WASI-оточенні';
  CompileFpcProjectWithDefines := False;
end;

function CompileFpcProject(const CompilerPath, SourceDir, ProjectFile,
  OutputDir, UnitDir, OutputName: string; const Profile: TFpcBuildProfile;
  KeepAssembler: Boolean; var CompilerLog, ErrorText: string): Boolean;
begin
  CompileFpcProject := CompileFpcProjectWithDefines(CompilerPath, SourceDir,
    ProjectFile, OutputDir, UnitDir, OutputName, Profile, '', KeepAssembler,
    CompilerLog, ErrorText);
end;
{$ENDIF}

end.
