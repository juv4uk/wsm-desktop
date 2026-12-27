{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Локальна збірка пакета з джерел: вибір готового варіанта під процесор, а коли
  такого нема - компіляція FPC, кеш результату й установлення.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
unit bazar_build;

interface

procedure WriteFile(const Path, Text: string);
{ Спільний підтверджений ISA-рівень x86-64 цього хоста; якщо не підтверджено, 1. }
function HostCpuLevel(var Confirmed: Boolean; var Note: string): Byte;
{ CpuLevel = 0 бере ціль із package.card; CpuCeiling = 0 не обмежує.
  Відмова це False + ErrorText, без винятків. }
function BuildPackage(const SourceDir, ProjectFile, Root: string;
  CpuLevel, CpuCeiling: Byte; const RequestedFpc, ExpectedPackageStem: string;
  var BuiltLevel: Byte; var ErrorText: string): Boolean;
function BuildPackageWithDefines(const SourceDir, ProjectFile, Root: string;
  CpuLevel, CpuCeiling: Byte; const RequestedFpc, ExpectedPackageStem,
  DefinesCsv: string; var BuiltLevel: Byte; var ErrorText: string): Boolean;
function BuildPackageWithDefinesForTarget(const SourceDir, ProjectFile,
  Root: string; CpuLevel, CpuCeiling: Byte;
  const RequestedFpc, ExpectedPackageStem, DefinesCsv, CodeTarget: string;
  var BuiltLevel: Byte; var ErrorText: string): Boolean;
function InstallVariantOrBuild(const VariantsDir, PackageStem,
  SourceDir, ProjectFile, Root, WantHash, TrustedKeysDir: string;
  RequireSignature: Boolean; CpuLevel: Byte; const RequestedFpc: string;
  var Dest, SignerKeyName: string; var SelectedLevel: Byte;
  var BuiltLocally: Boolean; var ErrorText: string): Boolean;

implementation

uses
  SysUtils, Classes{$IFDEF UNIX}, BaseUnix{$ENDIF}, bazar_nar, bazar_cpu_build,
  bazar_kistochka_build, bazar_cpu_isa, bazar_manager, vy_card;

const
  HashChars = bazar_manager.HashChars;

procedure WriteFile(const Path, Text: string);
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmCreate);
  if Length(Text) > 0 then
    F.WriteBuffer(Text[1], Length(Text));
  F.Free;
end;

{ Рівень x86-64, який bazar може заявити сам, коли --cpu-level не задано:
  спільний підтверджений ISA усіх CPU цього хоста (bazar_cpu_isa, /proc/cpuinfo).
  Якщо підтвердити не вдалося, лишається v1: базова x86-64, нічого вище не
  вгадується. Явний --cpu-level (знімок wsm.cpu цілі) цим не змінюється. }
function HostCpuLevel(var Confirmed: Boolean; var Note: string): Byte;
var
  Level: Byte;
  Err: string;
begin
  Confirmed := DetectCpuIsaLevel('/proc/cpuinfo', Level, Err);
  if Confirmed then
  begin
    Note := '';
    HostCpuLevel := Level;
  end
  else
  begin
    Note := 'спільний ISA-рівень CPU не підтверджений (' + Err + '); беру v1';
    HostCpuLevel := 1;
  end;
end;

function CopyBuildResult(const SourcePath, DestPath: string;
  var ErrorText: string): Boolean;
var
  Src, Dst: TFileStream;
begin
  CopyBuildResult := False;
  if not IsRegularFile(SourcePath) then
  begin
    ErrorText := 'результат FPC не є звичайним файлом: ' + SourcePath;
    Exit;
  end;
  if IsLink(DestPath) or FileExists(DestPath) or DirectoryExists(DestPath) then
  begin
    ErrorText := 'файл призначення вже існує, не перезаписую: ' + DestPath;
    Exit;
  end;
  Src := TFileStream.Create(SourcePath, fmOpenRead or fmShareDenyWrite);
  Dst := TFileStream.Create(DestPath, fmCreate);
  Dst.CopyFrom(Src, 0);
  Dst.Free;
  Src.Free;
{$IFDEF UNIX}
  if fpChmod(PChar(DestPath), &755) <> 0 then
  begin
    DeleteFile(DestPath);
    ErrorText := 'не вдалося встановити executable mode: ' + DestPath;
    Exit;
  end;
{$ENDIF}
  CopyBuildResult := True;
end;

function BuildMetadata(const SourceHash, FpcVersion, CompilerPath,
  CompilerSha256, BackendPath, BackendSha256, TargetCPU, TargetOS: string;
  const Profile: TFpcBuildProfile; const DefinesCsv, CacheKey: string): string;
begin
  BuildMetadata := 'format=bazar-fpc-build/4' + #10 +
    'source-sha256=' + LowerCase(SourceHash) + #10 +
    'fpc-version=' + FpcVersion + #10 +
    'compiler-path=' + CompilerPath + #10 +
    'compiler-sha256=' + LowerCase(CompilerSha256) + #10;
  if BackendPath <> '' then
    BuildMetadata := BuildMetadata +
      'backend-path=' + BackendPath + #10 +
      'backend-sha256=' + LowerCase(BackendSha256) + #10;
  BuildMetadata := BuildMetadata +
    'target-cpu=' + TargetCPU + #10 +
    'target-os=' + TargetOS + #10 +
    'hw=v' + IntToStr(Profile.HardwareLevel) + #10 +
    'cpu=' + Profile.CpuTarget + #10 +
    'op=' + Profile.OptimizationTarget + #10 +
    'fpu=' + Profile.FpuTarget + #10 +
    'defines=' + DefinesCsv + #10 +
    'cache-key=' + CacheKey + #10;
end;

function ValidateBuildCacheFile(const CacheFile, ExpectedMeta,
  PackageStem: string; CpuLevel: Byte; var ErrorText: string): Boolean;
var
  Card: TCard;
  HasCard: Boolean;
  Hash, Stage, Payload, MetaText, Heading, NarErr, Err: string;
  F: TFileStream;
begin
  ValidateBuildCacheFile := False;
  ErrorText := '';
  if IsLink(CacheFile) or not IsRegularFile(CacheFile) then
  begin
    ErrorText := 'build cache має бути звичайним NAR-файлом: ' + CacheFile;
    Exit;
  end;
  if not InspectNarCandidate(CacheFile, Card, HasCard, Hash, ErrorText) then
    Exit;
  if not HasCard then
  begin
    ErrorText := 'build cache NAR не має package.card: ' + CacheFile;
    Exit;
  end;
  if Card.Id + '-' + Card.Version <> PackageStem then
  begin
    ErrorText := 'build cache містить інший пакет: ' +
      Card.Id + '-' + Card.Version;
    Exit;
  end;
  if Card.HardwareLevel <> CpuLevel then
  begin
    ErrorText := 'build cache має інший hw-рівень';
    Exit;
  end;
  if Card.Run = '' then
  begin
    ErrorText := 'build cache package.card не має run';
    Exit;
  end;

  Stage := CreateStageDir(GetTempDir, '.bazar-build-verify-', Err);
  if Err <> '' then
  begin
    ErrorText := Err;
    Exit;
  end;
  Payload := IncludeTrailingPathDelimiter(Stage) + 'payload';
  F := TFileStream.Create(CacheFile, fmOpenRead or fmShareDenyWrite);
  if not NarUnpack(F, Payload, NarErr) then
  begin
    F.Free;
    RemoveTree(Stage);
    ErrorText := NarErr;
    Exit;
  end;
  F.Free;
  if not CheckCard(Payload, Heading, Err) then
  begin
    RemoveTree(Stage);
    if Err <> '' then
      ErrorText := Err
    else
      ErrorText := 'build cache пакет утратив package.card';
    Exit;
  end;
  if not ReadWhole(IncludeTrailingPathDelimiter(Payload) +
    'bazar-build.meta', MetaText, Err) then
  begin
    RemoveTree(Stage);
    if Err <> '' then
      ErrorText := Err
    else
      ErrorText := 'build cache не має bazar-build.meta';
    Exit;
  end;
  if MetaText <> ExpectedMeta then
  begin
    RemoveTree(Stage);
    ErrorText := 'build cache метадані не відповідають точному профілю збірки';
    Exit;
  end;
  RemoveTree(Stage);
  ValidateBuildCacheFile := True;
end;

function BuildPackageWithDefinesForTarget(const SourceDir, ProjectFile,
  Root: string; CpuLevel, CpuCeiling: Byte;
  const RequestedFpc, ExpectedPackageStem, DefinesCsv, CodeTarget: string;
  var BuiltLevel: Byte; var ErrorText: string): Boolean;
var
  FullSourceDir, CardText, IconText, Err, CpuOptions, FpuOptions: string;
  FpcPath, ResolvedCompilerPath, CompilerSha256, BackendPath,
    BackendSha256, FpcVersion, TargetCPU, TargetOS, SourceHash,
    PackageStem, CacheKey, CacheDir: string;
  CacheFile, ExpectedMeta, Stage, OutputDir, UnitDir, BuiltFile, LogText: string;
  Card: TCard;
  Icon: TCardIcon;
  Profile: TFpcBuildProfile;
  HasCache, BinaryAdded, MetaAdded, UseKistochka: Boolean;
  Dest, SignerKeyName: string;
  DetectedCpuLevel: Byte;
  Confirmed: Boolean;
  HostNote: string;
begin
  BuildPackageWithDefinesForTarget := False;
  ErrorText := '';
  BuiltLevel := 0;
  if (CodeTarget <> 'linux') and (CodeTarget <> 'uefi') then
  begin
    ErrorText := 'ціль компіляції має бути linux або uefi';
    Exit;
  end;
  if not BuildDefinesValid(DefinesCsv) then
  begin
    ErrorText := 'недопустимий список Pascal compile defines';
    Exit;
  end;
  DetectedCpuLevel := HostCpuLevel(Confirmed, HostNote);
  if not Confirmed then
    WriteLn(HostNote);
  FullSourceDir := ExcludeTrailingPathDelimiter(ExpandFileName(SourceDir));
  if (FullSourceDir = '') or IsLink(FullSourceDir) or
     not DirectoryExists(FullSourceDir) then
  begin
    ErrorText := 'теку вихідних кодів не знайдено або це symlink: ' + SourceDir;
    Exit;
  end;
  if not ReadWhole(IncludeTrailingPathDelimiter(FullSourceDir) +
    'package.card', CardText, Err) then
  begin
    if Err <> '' then
      ErrorText := Err
    else
      ErrorText := 'локальна збірка потребує package.card';
    Exit;
  end;
  if not CardParse(CardText, Card, Err) then
  begin
    ErrorText := 'package.card: ' + Err;
    Exit;
  end;
  if Card.FormatVersion <> 2 then
  begin
    ErrorText := 'локальна збірка потребує package.card формату card=2';
    Exit;
  end;
  { With no explicit --cpu-level, build exactly the target declared by
    package.card, but never above the live common CPU capability. }
  if CpuLevel = 0 then
    CpuLevel := Card.HardwareLevel;
  if (CpuLevel < 1) or (CpuLevel > 4) then
  begin
    ErrorText := 'вибраний апаратний рівень має бути v1..v4';
    Exit;
  end;
  if CpuLevel > DetectedCpuLevel then
  begin
    ErrorText := 'package.card/--cpu-level v' + IntToStr(CpuLevel) +
      ' перевищує підтверджений спільний ISA-рівень v' +
      IntToStr(DetectedCpuLevel);
    Exit;
  end;
  if (CpuCeiling <> 0) and (CpuLevel > CpuCeiling) then
  begin
    ErrorText := 'package.card hw=' + CardHardwareLevelName(CpuLevel) +
      ' перевищує обмеження вибору ' + CardHardwareLevelName(CpuCeiling);
    Exit;
  end;
  BuiltLevel := CpuLevel;
  WriteLn('спільний CPU ISA хоста: v', DetectedCpuLevel,
    '; ціль збірки: v', CpuLevel);
  if Card.HardwareLevel <> CpuLevel then
  begin
    ErrorText := 'package.card hw=' + CardHardwareLevelName(Card.HardwareLevel) +
      ' не збігається з вибраною ціллю ' + CardHardwareLevelName(CpuLevel);
    Exit;
  end;
  if Card.Run = '' then
  begin
    ErrorText := 'package.card має оголосити run=ІМ''Я_ВИКОНУВАНОГО_ФАЙЛА';
    Exit;
  end;
  if not ReadWhole(IncludeTrailingPathDelimiter(FullSourceDir) + Card.Icon,
    IconText, Err) then
  begin
    if Err <> '' then
      ErrorText := Err
    else
      ErrorText := 'package.card: немає файла значка ' + Card.Icon;
    Exit;
  end;
  if not CardIconParse(IconText, Icon, Err) then
  begin
    ErrorText := Card.Icon + ': ' + Err;
    Exit;
  end;
  if IsLink(IncludeTrailingPathDelimiter(FullSourceDir) + ProjectFile) or
     not IsRegularFile(IncludeTrailingPathDelimiter(FullSourceDir) + ProjectFile) then
  begin
    ErrorText := 'файл проєкту має бути звичайним файлом у корені джерел';
    Exit;
  end;
  if IsLink(IncludeTrailingPathDelimiter(FullSourceDir) + Card.Run) or
     FileExists(IncludeTrailingPathDelimiter(FullSourceDir) + Card.Run) or
     DirectoryExists(IncludeTrailingPathDelimiter(FullSourceDir) + Card.Run) then
  begin
    ErrorText := 'run-файл уже існує у джерелах; build не перезаписує файли';
    Exit;
  end;
  if IsLink(IncludeTrailingPathDelimiter(FullSourceDir) + 'bazar-build.meta') or
     FileExists(IncludeTrailingPathDelimiter(FullSourceDir) + 'bazar-build.meta') or
     DirectoryExists(IncludeTrailingPathDelimiter(FullSourceDir) + 'bazar-build.meta') then
  begin
    ErrorText := 'bazar-build.meta уже існує у джерелах';
    Exit;
  end;

  FpcPath := RequestedFpc;
  if FpcPath = '' then
    FpcPath := GetEnvironmentVariable('FPC');
  if FpcPath = '' then
    FpcPath := 'fpc';
  { Кісточка (tools/pascal/kistochka) - власний компілятор FPC-підмножини:
    Linux дає ELF, UEFI - PE32+. Профілю FPC у неї немає, тож CPU лишається
    базовим x86-64 (v1); ціль коду задається окремо через CodeTarget.
    Пакування, кеш і сховище лишаються тими самими. }
  UseKistochka := IsKistochkaCompiler(FpcPath);
  if (not UseKistochka) and (CodeTarget <> 'linux') then
  begin
    ErrorText := 'FPC recipe поки підтримує лише linux target';
    Exit;
  end;
  if UseKistochka then
  begin
    if CpuLevel <> 1 then
    begin
      ErrorText := 'Кісточка збирає лише базовий x86-64 (v1), а ціль v' +
        IntToStr(CpuLevel);
      Exit;
    end;
    FpcVersion := 'kistochka';
    TargetCPU := 'x86_64';
    TargetOS := CodeTarget;
    FillChar(Profile, SizeOf(Profile), 0);
    Profile.HardwareLevel := 1;
    Profile.CpuTarget := 'kistochka';
    Profile.OptimizationTarget := 'kistochka';
    Profile.FpuTarget := 'kistochka';
    WriteLn('компілятор: Кісточка (базова x86-64, v1)');
  end
  else if not ProbeFpc(FpcPath, CpuOptions, FpuOptions, FpcVersion,
    TargetCPU, TargetOS, Err) then
  begin
    ErrorText := 'не вдалося опитати FPC: ' + Err;
    Exit;
  end
  else if not SelectFpcBuildProfile(CpuOptions, FpuOptions, CpuLevel,
    Profile, Err) then
  begin
    ErrorText := 'FPC не підтримує потрібний апаратний профіль: ' + Err;
    Exit;
  end;

  if not FpcCompilerFingerprint(FpcPath, ResolvedCompilerPath,
    CompilerSha256, Err) then
  begin
    ErrorText := 'не вдалося визначити fingerprint компілятора: ' + Err;
    Exit;
  end;
  { Подальша збірка використовує той самий driver, який було хешовано. }
  FpcPath := ResolvedCompilerPath;
  BackendPath := '';
  BackendSha256 := '';
  if not UseKistochka then
    if not FpcBackendFingerprint(FpcPath, BackendPath, BackendSha256, Err) then
    begin
      ErrorText := 'не вдалося визначити fingerprint FPC backend: ' + Err;
      Exit;
    end;

  SourceHash := NarHash(FullSourceDir, Err);
  if Err <> '' then
  begin
    ErrorText := Err;
    Exit;
  end;
  PackageStem := Card.Id + '-' + Card.Version;
  if (ExpectedPackageStem <> '') and (PackageStem <> ExpectedPackageStem) then
  begin
    ErrorText := 'джерела належать ' + PackageStem +
      ', очікувався ' + ExpectedPackageStem;
    Exit;
  end;
  if not FpcBuildCacheKeyWithCompilerAndDefines(PackageStem, SourceHash,
    FpcVersion, ResolvedCompilerPath, CompilerSha256, BackendPath,
    BackendSha256, TargetCPU, TargetOS, Profile, DefinesCsv, CacheKey, Err) then
  begin
    ErrorText := Err;
    Exit;
  end;
  ExpectedMeta := BuildMetadata(SourceHash, FpcVersion,
    ResolvedCompilerPath, CompilerSha256, BackendPath, BackendSha256,
    TargetCPU, TargetOS, Profile, DefinesCsv, CacheKey);
  CacheDir := IncludeTrailingPathDelimiter(ExpandFileName(Root)) + '.build-cache';
  if IsLink(CacheDir) or
     ((FileExists(CacheDir)) and not DirectoryExists(CacheDir)) then
  begin
    ErrorText := 'build cache path має бути звичайним каталогом: ' + CacheDir;
    Exit;
  end;
  if not ForceDirectories(CacheDir) then
  begin
    ErrorText := 'не вдалося створити build cache: ' + CacheDir;
    Exit;
  end;
  CacheFile := IncludeTrailingPathDelimiter(CacheDir) + CacheKey + '.nar';
  HasCache := IsLink(CacheFile) or FileExists(CacheFile) or DirectoryExists(CacheFile);
  if HasCache then
  begin
    if not ValidateBuildCacheFile(CacheFile, ExpectedMeta, PackageStem, CpuLevel,
      ErrorText) then
      Exit;
    WriteLn('кеш: ', CacheKey);
    if InstallNarWithHardware(CacheFile, Root, '', Dest, '', '', False,
      SignerKeyName, CpuLevel, PackageStem, Err) then
      WriteLn('встановлено з кешу: ', Dest)
    else if Err <> '' then
    begin
      ErrorText := Err;
      Exit;
    end
    else
      WriteLn('вже встановлено: ', Dest);
    BuildPackageWithDefinesForTarget := True;
    Exit;
  end;

  Stage := CreateStageDir(GetTempDir, '.bazar-build-', Err);
  if Err <> '' then
  begin
    ErrorText := Err;
    Exit;
  end;
  OutputDir := IncludeTrailingPathDelimiter(Stage) + 'bin';
  UnitDir := IncludeTrailingPathDelimiter(Stage) + 'units';
  BuiltFile := IncludeTrailingPathDelimiter(OutputDir) + Card.Run;
  BinaryAdded := False;
  MetaAdded := False;
  if UseKistochka then
  begin
    if not CompileKistochkaProjectWithDefinesForTarget(FpcPath,
      FullSourceDir, ProjectFile, OutputDir, Card.Run, DefinesCsv, CodeTarget,
      LogText, Err) then
    begin
      RemoveTree(Stage);
      ErrorText := 'збірка Кісточкою завершилася помилкою: ' + Err;
      Exit;
    end;
  end
  else if not CompileFpcProjectWithDefines(FpcPath, FullSourceDir,
    ProjectFile, OutputDir, UnitDir, Card.Run, Profile, DefinesCsv, False,
    LogText, Err) then
  begin
    RemoveTree(Stage);
    ErrorText := 'FPC build завершився помилкою: ' + Err;
    Exit;
  end;
  if LogText <> '' then
    Write(LogText);
  if not CopyBuildResult(BuiltFile,
    IncludeTrailingPathDelimiter(FullSourceDir) + Card.Run, ErrorText) then
  begin
    RemoveTree(Stage);
    Exit;
  end;
  BinaryAdded := True;
  WriteFile(IncludeTrailingPathDelimiter(FullSourceDir) +
    'bazar-build.meta', ExpectedMeta);
  MetaAdded := True;
  if not PackNarSafely(FullSourceDir, CacheFile, Err) then
  begin
    DeleteFile(IncludeTrailingPathDelimiter(FullSourceDir) + 'bazar-build.meta');
    DeleteFile(IncludeTrailingPathDelimiter(FullSourceDir) + Card.Run);
    RemoveTree(Stage);
    ErrorText := Err;
    Exit;
  end;
  if MetaAdded then
    DeleteFile(IncludeTrailingPathDelimiter(FullSourceDir) + 'bazar-build.meta');
  if BinaryAdded then
    DeleteFile(IncludeTrailingPathDelimiter(FullSourceDir) + Card.Run);
  RemoveTree(Stage);

  if not ValidateBuildCacheFile(CacheFile, ExpectedMeta, PackageStem, CpuLevel,
    ErrorText) then
    Exit;
  WriteLn('зібрано: ', PackageStem, ' для ',
    CardHardwareLevelName(CpuLevel));
  WriteLn('FPC: ', FpcVersion, ' [', TargetOS, '/', TargetCPU, '] (-Cp',
    Profile.CpuTarget, ' -Op', Profile.OptimizationTarget, ' -Cf',
    Profile.FpuTarget, ')');
  WriteLn('source SHA-256: ', SourceHash);
  WriteLn('cache key: ', CacheKey);
  if InstallNarWithHardware(CacheFile, Root, '', Dest, '', '', False,
    SignerKeyName, CpuLevel, PackageStem, Err) then
    WriteLn('встановлено: ', Dest)
  else if Err <> '' then
  begin
    ErrorText := Err;
    Exit;
  end
  else
    WriteLn('вже встановлено: ', Dest);
  BuildPackageWithDefinesForTarget := True;
end;

function BuildPackageWithDefines(const SourceDir, ProjectFile, Root: string;
  CpuLevel, CpuCeiling: Byte; const RequestedFpc, ExpectedPackageStem,
  DefinesCsv: string; var BuiltLevel: Byte; var ErrorText: string): Boolean;
begin
  BuildPackageWithDefines := BuildPackageWithDefinesForTarget(SourceDir,
    ProjectFile, Root, CpuLevel, CpuCeiling, RequestedFpc, ExpectedPackageStem,
    DefinesCsv, 'linux', BuiltLevel, ErrorText);
end;

function BuildPackage(const SourceDir, ProjectFile, Root: string;
  CpuLevel, CpuCeiling: Byte; const RequestedFpc, ExpectedPackageStem: string;
  var BuiltLevel: Byte; var ErrorText: string): Boolean;
begin
  BuildPackage := BuildPackageWithDefines(SourceDir, ProjectFile, Root,
    CpuLevel, CpuCeiling, RequestedFpc, ExpectedPackageStem, '', BuiltLevel,
    ErrorText);
end;

function InstallVariantOrBuild(const VariantsDir, PackageStem,
  SourceDir, ProjectFile, Root, WantHash, TrustedKeysDir: string;
  RequireSignature: Boolean; CpuLevel: Byte; const RequestedFpc: string;
  var Dest, SignerKeyName: string; var SelectedLevel: Byte;
  var BuiltLocally: Boolean; var ErrorText: string): Boolean;
var
  SelectedFile, SelectedHash, SelectedNarInfo, Reason, Err: string;
  BuiltLevel: Byte;
  HasVariantDirectory, HasVariant: Boolean;
begin
  InstallVariantOrBuild := False;
  ErrorText := '';
  Dest := '';
  SignerKeyName := '';
  SelectedLevel := 0;
  BuiltLocally := False;
  if not ValidPackageName(PackageStem) then
  begin
    ErrorText := 'недопустиме ім''я пакета: ' + PackageStem;
    Exit;
  end;
  if (CpuLevel < 1) or (CpuLevel > 4) then
  begin
    ErrorText := '--cpu-level має бути v1..v4';
    Exit;
  end;
  if (SourceDir = '') <> (ProjectFile = '') then
  begin
    ErrorText := '--source і --project потрібно вказати разом';
    Exit;
  end;
  if IsLink(VariantsDir) then
  begin
    ErrorText := 'тека варіантів не може бути символьним посиланням: ' + VariantsDir;
    Exit;
  end;
  HasVariantDirectory := DirectoryExists(VariantsDir);
  HasVariant := False;
  Reason := 'теки готових варіантів немає';
  if HasVariantDirectory then
  begin
    HasVariant := SelectBestVariant(VariantsDir, PackageStem, CpuLevel,
      SelectedFile, SelectedHash, SelectedLevel, Reason, Err);
    if Err <> '' then
    begin
      ErrorText := Err;
      Exit;
    end;
  end;

  if not HasVariant then
  begin
    if SourceDir = '' then
    begin
      ErrorText := Reason;
      Exit;
    end;
    if RequireSignature then
    begin
      ErrorText := 'локально зібраний NAR не має підпису довіреного видавця; ' +
        'відмова через --require-signature';
      Exit;
    end;
    if WantHash <> '' then
    begin
      ErrorText := '--hash застосовується лише до готового NAR; локальний результат матиме інший хеш';
      Exit;
    end;
    WriteLn('немає сумісного готового варіанта: ', Reason);
    WriteLn('локальна збірка з джерел для ', PackageStem);
    { Клас локальної збірки визначає package.card. Передаємо 0, щоб
      BuildPackage узяв саме декларацію пакета й окремо перевірив її проти CPU. }
    if not BuildPackage(SourceDir, ProjectFile, Root, 0, CpuLevel, RequestedFpc,
      PackageStem, BuiltLevel, ErrorText) then
      Exit;
    SelectedLevel := BuiltLevel;
    BuiltLocally := True;
    InstallVariantOrBuild := True;
    Exit;
  end;

  SelectedNarInfo := ChangeFileExt(SelectedFile, '.narinfo');
  if not FileExists(SelectedNarInfo) then
    SelectedNarInfo := '';
  if (WantHash <> '') and
     ((Length(WantHash) < HashChars) or not IsHex(LowerCase(WantHash))) then
  begin
    ErrorText := '--hash має бути щонайменше 7 hex-літер';
    Exit;
  end;
  if (WantHash <> '') and
     (Copy(SelectedHash, 1, Length(WantHash)) <> LowerCase(WantHash)) then
  begin
    ErrorText := 'вибраний варіант не відповідає --hash';
    Exit;
  end;
  if InstallNarWithHardware(SelectedFile, Root, SelectedHash, Dest,
    SelectedNarInfo, TrustedKeysDir, RequireSignature, SignerKeyName,
    CpuLevel, PackageStem, Err) then
    WriteLn('встановлено: ', Dest)
  else if Err <> '' then
  begin
    ErrorText := Err;
    Exit;
  end
  else
    WriteLn('вже встановлено: ', Dest);
  WriteLn('варіант: ', CardHardwareLevelName(SelectedLevel), ' - ',
    ExtractFileName(SelectedFile));
  InstallVariantOrBuild := True;
end;

end.
