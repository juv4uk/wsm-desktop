{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Локальна збірка пакета з джерел: вибір готового варіанта під процесор, а коли
  такого нема - компіляція FPC, кеш результату й установлення.
}
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
unit bazar_build;

interface

procedure WriteFile(const Path, Text: string);
{ Спільний підтверджений ISA-рівень x86-64 цього хоста; якщо не підтверджено, 1. }
function HostCpuLevel(out Confirmed: Boolean; out Note: string): Byte;
{ CpuLevel = 0 бере ціль із package.card; CpuCeiling = 0 не обмежує. }
procedure BuildPackage(const SourceDir, ProjectFile, Root: string;
  CpuLevel, CpuCeiling: Byte; const RequestedFpc, ExpectedPackageStem: string;
  out BuiltLevel: Byte);
procedure InstallVariantOrBuild(const VariantsDir, PackageStem,
  SourceDir, ProjectFile, Root, WantHash, TrustedKeysDir: string;
  RequireSignature: Boolean; CpuLevel: Byte; const RequestedFpc: string;
  out Dest, SignerKeyName: string; out SelectedLevel: Byte;
  out BuiltLocally: Boolean);

implementation

uses
  SysUtils, Classes{$IFDEF UNIX}, BaseUnix{$ENDIF}, bazar_nar, bazar_cpu_build,
  bazar_cpu_isa, bazar_manager, vy_card;

{ bazar_manager тепер повертає Boolean + Err і не кидає винятків. Ці тонкі
  обгортки лишають виклики в цьому файлі такими самими: відмова знову стає
  ENar з тим самим текстом. }

procedure InspectNarCandidateOrRaise(const NarFile: string; out Card: TCard;
  out HasCard: Boolean; out ArchiveHash: string);
var
  Err: string;
begin
  if not InspectNarCandidate(NarFile, Card, HasCard, ArchiveHash, Err) then
    raise ENar.Create(Err);
end;

function CreateStageDirOrRaise(const Parent, Prefix: string): string;
var
  Err: string;
begin
  CreateStageDirOrRaise := CreateStageDir(Parent, Prefix, Err);
  if Err <> '' then
    raise ENar.Create(Err);
end;

function CheckCardOrRaise(const Dir: string; out Title: string): Boolean;
var
  Err: string;
begin
  CheckCardOrRaise := CheckCard(Dir, Title, Err);
  if Err <> '' then
    raise ENar.Create(Err);
end;

function ReadWholeOrRaise(const Path: string; out Text: string): Boolean;
var
  Err: string;
begin
  ReadWholeOrRaise := ReadWhole(Path, Text, Err);
  if Err <> '' then
    raise ENar.Create(Err);
end;

procedure PackNarSafelyOrRaise(const SourceDir, ArchivePath: string);
var
  Err: string;
begin
  if not PackNarSafely(SourceDir, ArchivePath, Err) then
    raise ENar.Create(Err);
end;

function InstallNarWithHardwareOrRaise(const NarFile, Root, WantHash: string;
  out Dest: string; const NarInfoPath, TrustedKeysDir: string;
  RequireSignature: Boolean; out SignerKeyName: string; CpuLevel: Byte;
  const PackageStemOverride: string): Boolean;
var
  Err: string;
begin
  InstallNarWithHardwareOrRaise := InstallNarWithHardware(NarFile, Root,
    WantHash, Dest, NarInfoPath, TrustedKeysDir, RequireSignature,
    SignerKeyName, CpuLevel, PackageStemOverride, Err);
  if Err <> '' then
    raise ENar.Create(Err);
end;

function SelectBestVariantOrRaise(const VariantsDir, PackageStem: string;
  CpuLevel: Byte; out SelectedFile, SelectedHash: string;
  out SelectedLevel: Byte; out Reason: string): Boolean;
var
  Err: string;
begin
  SelectBestVariantOrRaise := SelectBestVariant(VariantsDir, PackageStem,
    CpuLevel, SelectedFile, SelectedHash, SelectedLevel, Reason, Err);
  if Err <> '' then
    raise ENar.Create(Err);
end;

const
  HashChars = bazar_manager.HashChars;

procedure WriteFile(const Path, Text: string);
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmCreate);
  try
    if Length(Text) > 0 then
      F.WriteBuffer(Text[1], Length(Text));
  finally
    F.Free;
  end;
end;

{ Рівень x86-64, який bazar може заявити сам, коли --cpu-level не задано:
  спільний підтверджений ISA усіх CPU цього хоста (bazar_cpu_isa, /proc/cpuinfo).
  Якщо підтвердити не вдалося, лишається v1: базова x86-64, нічого вище не
  вгадується. Явний --cpu-level (знімок wsm.cpu цілі) цим не змінюється. }
function HostCpuLevel(out Confirmed: Boolean; out Note: string): Byte;
var
  Level: Byte;
  Err: string;
begin
  Confirmed := DetectCpuIsaLevel('/proc/cpuinfo', Level, Err);
  if Confirmed then
  begin
    Note := '';
    Result := Level;
  end
  else
  begin
    Note := 'спільний ISA-рівень CPU не підтверджений (' + Err + '); беру v1';
    Result := 1;
  end;
end;

procedure CopyBuildResult(const SourcePath, DestPath: string);
var
  Src, Dst: TFileStream;
begin
  if not IsRegularFile(SourcePath) then
    raise ENar.Create('результат FPC не є звичайним файлом: ' + SourcePath);
  if IsLink(DestPath) or FileExists(DestPath) or DirectoryExists(DestPath) then
    raise ENar.Create('файл призначення вже існує, не перезаписую: ' + DestPath);
  Src := TFileStream.Create(SourcePath, fmOpenRead or fmShareDenyWrite);
  try
    Dst := TFileStream.Create(DestPath, fmCreate);
    try
      Dst.CopyFrom(Src, 0);
    finally
      Dst.Free;
    end;
  finally
    Src.Free;
  end;
{$IFDEF UNIX}
  if fpChmod(PChar(DestPath), &755) <> 0 then
  begin
    DeleteFile(DestPath);
    raise ENar.Create('не вдалося встановити executable mode: ' + DestPath);
  end;
{$ENDIF}
end;

function BuildMetadata(const SourceHash, FpcVersion, TargetCPU,
  TargetOS: string; const Profile: TFpcBuildProfile;
  const CacheKey: string): string;
begin
  Result := 'format=bazar-fpc-build/1' + #10 +
    'source-sha256=' + LowerCase(SourceHash) + #10 +
    'fpc-version=' + FpcVersion + #10 +
    'target-cpu=' + TargetCPU + #10 +
    'target-os=' + TargetOS + #10 +
    'hw=v' + IntToStr(Profile.HardwareLevel) + #10 +
    'cpu=' + Profile.CpuTarget + #10 +
    'op=' + Profile.OptimizationTarget + #10 +
    'fpu=' + Profile.FpuTarget + #10 +
    'cache-key=' + CacheKey + #10;
end;

procedure ValidateBuildCacheFile(const CacheFile, ExpectedMeta,
  PackageStem: string; CpuLevel: Byte);
var
  Card: TCard;
  HasCard: Boolean;
  Hash, Stage, Payload, MetaText, Heading, NarErr: string;
  F: TFileStream;
begin
  if IsLink(CacheFile) or not IsRegularFile(CacheFile) then
    raise ENar.Create('build cache має бути звичайним NAR-файлом: ' + CacheFile);
  InspectNarCandidateOrRaise(CacheFile, Card, HasCard, Hash);
  if not HasCard then
    raise ENar.Create('build cache NAR не має package.card: ' + CacheFile);
  if Card.Id + '-' + Card.Version <> PackageStem then
    raise ENar.Create('build cache містить інший пакет: ' +
      Card.Id + '-' + Card.Version);
  if Card.HardwareLevel <> CpuLevel then
    raise ENar.Create('build cache має інший hw-рівень');
  if Card.Run = '' then
    raise ENar.Create('build cache package.card не має run');

  Stage := CreateStageDirOrRaise(GetTempDir, '.bazar-build-verify-');
  Payload := IncludeTrailingPathDelimiter(Stage) + 'payload';
  try
    F := TFileStream.Create(CacheFile, fmOpenRead or fmShareDenyWrite);
    try
      if not NarUnpack(F, Payload, NarErr) then
        raise ENar.Create(NarErr);
    finally
      F.Free;
    end;
    if not CheckCardOrRaise(Payload, Heading) then
      raise ENar.Create('build cache пакет утратив package.card');
    if not ReadWholeOrRaise(IncludeTrailingPathDelimiter(Payload) +
      'bazar-build.meta', MetaText) then
      raise ENar.Create('build cache не має bazar-build.meta');
    if MetaText <> ExpectedMeta then
      raise ENar.Create('build cache метадані не відповідають точному профілю збірки');
  finally
    RemoveTree(Stage);
  end;
end;

procedure BuildPackage(const SourceDir, ProjectFile, Root: string;
  CpuLevel, CpuCeiling: Byte; const RequestedFpc, ExpectedPackageStem: string;
  out BuiltLevel: Byte);
var
  FullSourceDir, CardText, IconText, Err, CpuOptions, FpuOptions: string;
  FpcPath, FpcVersion, TargetCPU, TargetOS, SourceHash, PackageStem,
    CacheKey, CacheDir: string;
  CacheFile, ExpectedMeta, Stage, OutputDir, UnitDir, BuiltFile, LogText: string;
  Card: TCard;
  Icon: TCardIcon;
  Profile: TFpcBuildProfile;
  HasCache, BinaryAdded, MetaAdded, Installed: Boolean;
  Dest, SignerKeyName: string;
  DetectedCpuLevel: Byte;
  Confirmed: Boolean;
  HostNote: string;
begin
  BuiltLevel := 0;
  DetectedCpuLevel := HostCpuLevel(Confirmed, HostNote);
  if not Confirmed then
    WriteLn(HostNote);
  FullSourceDir := ExcludeTrailingPathDelimiter(ExpandFileName(SourceDir));
  if (FullSourceDir = '') or IsLink(FullSourceDir) or
     not DirectoryExists(FullSourceDir) then
    raise ENar.Create('теку вихідних кодів не знайдено або це symlink: ' + SourceDir);
  if not ReadWholeOrRaise(IncludeTrailingPathDelimiter(FullSourceDir) +
    'package.card', CardText) then
    raise ENar.Create('локальна збірка потребує package.card');
  if not CardParse(CardText, Card, Err) then
    raise ENar.Create('package.card: ' + Err);
  if Card.FormatVersion <> 2 then
    raise ENar.Create('локальна збірка потребує package.card формату card=2');
  { With no explicit --cpu-level, build exactly the target declared by
    package.card, but never above the live common CPU capability. }
  if CpuLevel = 0 then
    CpuLevel := Card.HardwareLevel;
  if (CpuLevel < 1) or (CpuLevel > 4) then
    raise ENar.Create('вибраний апаратний рівень має бути v1..v4');
  if CpuLevel > DetectedCpuLevel then
    raise ENar.Create('package.card/--cpu-level v' + IntToStr(CpuLevel) +
      ' перевищує підтверджений спільний ISA-рівень v' +
      IntToStr(DetectedCpuLevel));
  if (CpuCeiling <> 0) and (CpuLevel > CpuCeiling) then
    raise ENar.Create('package.card hw=' + CardHardwareLevelName(CpuLevel) +
      ' перевищує обмеження вибору ' + CardHardwareLevelName(CpuCeiling));
  BuiltLevel := CpuLevel;
  WriteLn('спільний CPU ISA хоста: v', DetectedCpuLevel,
    '; ціль збірки: v', CpuLevel);
  if Card.HardwareLevel <> CpuLevel then
    raise ENar.Create('package.card hw=' + CardHardwareLevelName(Card.HardwareLevel) +
      ' не збігається з вибраною ціллю ' + CardHardwareLevelName(CpuLevel));
  if Card.Run = '' then
    raise ENar.Create('package.card має оголосити run=ІМ''Я_ВИКОНУВАНОГО_ФАЙЛА');
  if not ReadWholeOrRaise(IncludeTrailingPathDelimiter(FullSourceDir) + Card.Icon,
    IconText) then
    raise ENar.Create('package.card: немає файла значка ' + Card.Icon);
  if not CardIconParse(IconText, Icon, Err) then
    raise ENar.Create(Card.Icon + ': ' + Err);
  if IsLink(IncludeTrailingPathDelimiter(FullSourceDir) + ProjectFile) or
     not IsRegularFile(IncludeTrailingPathDelimiter(FullSourceDir) + ProjectFile) then
    raise ENar.Create('файл проєкту має бути звичайним файлом у корені джерел');
  if IsLink(IncludeTrailingPathDelimiter(FullSourceDir) + Card.Run) or
     FileExists(IncludeTrailingPathDelimiter(FullSourceDir) + Card.Run) or
     DirectoryExists(IncludeTrailingPathDelimiter(FullSourceDir) + Card.Run) then
    raise ENar.Create('run-файл уже існує у джерелах; build не перезаписує файли');
  if IsLink(IncludeTrailingPathDelimiter(FullSourceDir) + 'bazar-build.meta') or
     FileExists(IncludeTrailingPathDelimiter(FullSourceDir) + 'bazar-build.meta') or
     DirectoryExists(IncludeTrailingPathDelimiter(FullSourceDir) + 'bazar-build.meta') then
    raise ENar.Create('bazar-build.meta уже існує у джерелах');

  FpcPath := RequestedFpc;
  if FpcPath = '' then
    FpcPath := GetEnvironmentVariable('FPC');
  if FpcPath = '' then
    FpcPath := 'fpc';
  if not ProbeFpc(FpcPath, CpuOptions, FpuOptions, FpcVersion,
    TargetCPU, TargetOS, Err) then
    raise ENar.Create('не вдалося опитати FPC: ' + Err);
  if not SelectFpcBuildProfile(CpuOptions, FpuOptions, CpuLevel,
    Profile, Err) then
    raise ENar.Create('FPC не підтримує потрібний апаратний профіль: ' + Err);

  SourceHash := NarHash(FullSourceDir, Err);
  if Err <> '' then
    raise ENar.Create(Err);
  PackageStem := Card.Id + '-' + Card.Version;
  if (ExpectedPackageStem <> '') and (PackageStem <> ExpectedPackageStem) then
    raise ENar.Create('джерела належать ' + PackageStem +
      ', очікувався ' + ExpectedPackageStem);
  if not FpcBuildCacheKey(PackageStem, SourceHash, FpcVersion,
    TargetCPU, TargetOS, Profile, CacheKey, Err) then
    raise ENar.Create(Err);
  ExpectedMeta := BuildMetadata(SourceHash, FpcVersion, TargetCPU,
    TargetOS, Profile, CacheKey);
  CacheDir := IncludeTrailingPathDelimiter(ExpandFileName(Root)) + '.build-cache';
  if IsLink(CacheDir) or
     ((FileExists(CacheDir)) and not DirectoryExists(CacheDir)) then
    raise ENar.Create('build cache path має бути звичайним каталогом: ' + CacheDir);
  if not ForceDirectories(CacheDir) then
    raise ENar.Create('не вдалося створити build cache: ' + CacheDir);
  CacheFile := IncludeTrailingPathDelimiter(CacheDir) + CacheKey + '.nar';
  HasCache := IsLink(CacheFile) or FileExists(CacheFile) or DirectoryExists(CacheFile);
  if HasCache then
  begin
    ValidateBuildCacheFile(CacheFile, ExpectedMeta, PackageStem, CpuLevel);
    WriteLn('кеш: ', CacheKey);
    Installed := InstallNarWithHardwareOrRaise(CacheFile, Root, '', Dest, '', '', False,
      SignerKeyName, CpuLevel, PackageStem);
    if Installed then
      WriteLn('встановлено з кешу: ', Dest)
    else
      WriteLn('вже встановлено: ', Dest);
    Exit;
  end;

  Stage := CreateStageDirOrRaise(GetTempDir, '.bazar-build-');
  OutputDir := IncludeTrailingPathDelimiter(Stage) + 'bin';
  UnitDir := IncludeTrailingPathDelimiter(Stage) + 'units';
  BuiltFile := IncludeTrailingPathDelimiter(OutputDir) + Card.Run;
  BinaryAdded := False;
  MetaAdded := False;
  try
    if not CompileFpcProject(FpcPath, FullSourceDir, ProjectFile,
      OutputDir, UnitDir, Card.Run, Profile, False, LogText, Err) then
      raise ENar.Create('FPC build завершився помилкою: ' + Err);
    if LogText <> '' then
      Write(LogText);
    CopyBuildResult(BuiltFile,
      IncludeTrailingPathDelimiter(FullSourceDir) + Card.Run);
    BinaryAdded := True;
    WriteFile(IncludeTrailingPathDelimiter(FullSourceDir) +
      'bazar-build.meta', ExpectedMeta);
    MetaAdded := True;
    PackNarSafelyOrRaise(FullSourceDir, CacheFile);
  finally
    if MetaAdded then
      DeleteFile(IncludeTrailingPathDelimiter(FullSourceDir) + 'bazar-build.meta');
    if BinaryAdded then
      DeleteFile(IncludeTrailingPathDelimiter(FullSourceDir) + Card.Run);
    RemoveTree(Stage);
  end;

  ValidateBuildCacheFile(CacheFile, ExpectedMeta, PackageStem, CpuLevel);
  WriteLn('зібрано: ', PackageStem, ' для ',
    CardHardwareLevelName(CpuLevel));
  WriteLn('FPC: ', FpcVersion, ' [', TargetOS, '/', TargetCPU, '] (-Cp',
    Profile.CpuTarget, ' -Op', Profile.OptimizationTarget, ' -Cf',
    Profile.FpuTarget, ')');
  WriteLn('source SHA-256: ', SourceHash);
  WriteLn('cache key: ', CacheKey);
  Installed := InstallNarWithHardwareOrRaise(CacheFile, Root, '', Dest, '', '', False,
    SignerKeyName, CpuLevel, PackageStem);
  if Installed then
    WriteLn('встановлено: ', Dest)
  else
    WriteLn('вже встановлено: ', Dest);
end;

procedure InstallVariantOrBuild(const VariantsDir, PackageStem,
  SourceDir, ProjectFile, Root, WantHash, TrustedKeysDir: string;
  RequireSignature: Boolean; CpuLevel: Byte; const RequestedFpc: string;
  out Dest, SignerKeyName: string; out SelectedLevel: Byte;
  out BuiltLocally: Boolean);
var
  SelectedFile, SelectedHash, SelectedNarInfo, Reason: string;
  BuiltLevel: Byte;
  HasVariantDirectory, HasVariant: Boolean;
begin
  Dest := '';
  SignerKeyName := '';
  SelectedLevel := 0;
  BuiltLocally := False;
  if not ValidPackageName(PackageStem) then
    raise ENar.Create('недопустиме ім''я пакета: ' + PackageStem);
  if (CpuLevel < 1) or (CpuLevel > 4) then
    raise ENar.Create('--cpu-level має бути v1..v4');
  if (SourceDir = '') <> (ProjectFile = '') then
    raise ENar.Create('--source і --project потрібно вказати разом');
  if IsLink(VariantsDir) then
    raise ENar.Create('тека варіантів не може бути символьним посиланням: ' + VariantsDir);
  HasVariantDirectory := DirectoryExists(VariantsDir);
  HasVariant := False;
  Reason := 'теки готових варіантів немає';
  if HasVariantDirectory then
    HasVariant := SelectBestVariantOrRaise(VariantsDir, PackageStem, CpuLevel,
      SelectedFile, SelectedHash, SelectedLevel, Reason);

  if not HasVariant then
  begin
    if SourceDir = '' then
      raise ENar.Create(Reason);
    if RequireSignature then
      raise ENar.Create('локально зібраний NAR не має підпису довіреного видавця; ' +
        'відмова через --require-signature');
    if WantHash <> '' then
      raise ENar.Create('--hash застосовується лише до готового NAR; локальний результат матиме інший хеш');
    WriteLn('немає сумісного готового варіанта: ', Reason);
    WriteLn('локальна збірка з джерел для ', PackageStem);
    { Клас локальної збірки визначає package.card. Передаємо 0, щоб
      BuildPackage узяв саме декларацію пакета й окремо перевірив її проти CPU. }
    BuildPackage(SourceDir, ProjectFile, Root, 0, CpuLevel, RequestedFpc,
      PackageStem, BuiltLevel);
    SelectedLevel := BuiltLevel;
    BuiltLocally := True;
    Exit;
  end;

  SelectedNarInfo := ChangeFileExt(SelectedFile, '.narinfo');
  if not FileExists(SelectedNarInfo) then
    SelectedNarInfo := '';
  if (WantHash <> '') and
     ((Length(WantHash) < HashChars) or not IsHex(LowerCase(WantHash))) then
    raise ENar.Create('--hash має бути щонайменше 7 hex-літер');
  if (WantHash <> '') and
     (Copy(SelectedHash, 1, Length(WantHash)) <> LowerCase(WantHash)) then
    raise ENar.Create('вибраний варіант не відповідає --hash');
  if InstallNarWithHardwareOrRaise(SelectedFile, Root, SelectedHash, Dest,
    SelectedNarInfo, TrustedKeysDir, RequireSignature, SignerKeyName,
    CpuLevel, PackageStem) then
    WriteLn('встановлено: ', Dest)
  else
    WriteLn('уже встановлено: ', Dest);
  WriteLn('варіант: ', CardHardwareLevelName(SelectedLevel), ' - ',
    ExtractFileName(SelectedFile));
end;

end.
