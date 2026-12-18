{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  bazar: простий пакетний менеджер. Сховище /bazar, пакет це папка, у дороз╕ це арх╕в NAR.
  Зроблений на честь Олександра Буханського й натхненний DeepStyle (docs/HISTORY-DEEPSTYLE.md).

    bazar install ПАКЕТ.nar [--cpu-level v1..v4] [--root ПАПКА] [--hash ХЕШ]
                  [--narinfo ФАЙЛ] [--trusted-keys ТЕКА] [--require-signature]
    bazar install --variants ТЕКА --cpu-level v1..v4 ╤М'Я-ВЕРС╤Я [--root ПАПКА]
    bazar list [--root ПАПКА]                            показати встановлене
    bazar remove ╤М'Я-ВЕРС╤Я-7HEX [--root ПАПКА]          видалити встановлене
    bazar check  ПАПКА [--archive ПАКЕТ.nar]              перев╕рити пакет
    bazar pack   ПАПКА ФАЙЛ.nar                          запакувати папку
    bazar unpack ФАЙЛ.nar ПАПКА                          розпакувати в нову папку
    bazar test                                           самоперев╕рка у тимчасов╕й папц╕

  Пакет ставиться в ПАПКА/╕м'я-верс╕я-хеш, де ╕м'я-верс╕я це ╕м'я файла без .nar, а хеш це
  перш╕ 7 hex SHA-256 арх╕ву (як скорочений хеш у git). Той самий арх╕в завжди да╓ ту саму
  папку; повторне встановлення н╕чого не м╕ня╓. Сховище за замовчуванням /bazar, зм╕ню╓ться
  зм╕нною BAZAR_ROOT або ключем --root. --hash ХЕШ (щонайменше 7 hex) в╕дмовить, якщо хеш
  арх╕ву ╕нший: так перев╕ряють арх╕в проти запису в кеш╕.

  У package.card формат card=2 дозволя╓ needs.N=<╕м'я-верс╕я-7hex> ╕ hw=v1..v4.
  В╕дсутн╓ hw (зокрема у card=1) означа╓ базовий клас x86-64-v1.
  --cpu-level переда╓ р╕вень з╕ зн╕мка wsm.cpu; --variants вибира╓ max(hw) <= cpu.
  У тец╕ вар╕ант╕в кожен .nar мусить мати package.card з однаковим ╕м'ям ╕ верс╕╓ю;
  в╕дпов╕дний .narinfo можна покласти поруч п╕д тим самим basename.
  Оск╕льки package.card входить до NAR, апаратний клас автоматично входить до SHA-256 ╕ ID.
  install перев╕ря╓ весь
  граф точних залежностей до публ╕кац╕╖; check пов╕домля╓ в╕дсутн╕ або цикл╕чн╕ залежност╕.
  Перед читанням package.card команда check зв╕ря╓ NAR-хеш самого каталогу з його ID.
  З --archive вона додатково зв╕ря╓ повний SHA-256 каталогу з ориг╕нальним NAR.
  Залежност╕ мають бути вже встановлен╕ в тому самому --root; розв'язувача верс╕й ╕ мереж╕ нема.
  Кожна залежн╕сть повторно паку╓ться в NAR ╕ зв╕ря╓ться з 7-hex преф╕ксом каталогу.
  З --narinfo Bazar зв╕ря╓ NarHash ╕ NarSize з NAR до створення staging-каталогу.
  Якщо ╓ Signature, вона обов'язково перев╕ря╓ться ключем ╕з --trusted-keys;
  сам ключ ╕з п╕дпису не дода╓ться до дов╕ри. --require-signature в╕дхиля╓
  narinfo без п╕дпису. Без --narinfo походження арх╕ву не п╕дтверджу╓ться.

  Програма це папка, у дороз╕ це арх╕в т╕╓╖ само╖ папки (ADR 0029). Арх╕в не м╕стить
  часових м╕ток, власник╕в ╕ прав, окр╕м одного б╕та "виконуваний": та сама папка
  завжди да╓ т╕ сам╕ байти, тож хеш арх╕ву однозначно назива╓ вм╕ст.

  Формат: рядки з 8-байтовою довжиною (little-endian) ╕ доповненням нулями до кратност╕ 8.
  Це той самий NAR, що чита╓ й пише guix: guix hash -S nar ╕ SHA-256 нашого арх╕ву зб╕гаються.

  Розпакування недов╕рливе: ╕мена з "/", ".", ".." ╕ порожн╕ в╕дхиляються, наявна папка
  призначення не перезапису╓ться, пакет спершу розпакову╓ться в тимчасову папку поруч ╕ лише
  пот╕м перейменову╓ться на м╕сце, тож нап╕врозпакованого пакета в сховищ╕ не бува╓.
}
{$mode objfpc}{$H+}
program bazar;

uses
  SysUtils, Classes{$IFDEF UNIX}, BaseUnix{$ENDIF}, bazar_nar, bazar_sha256, bazar_cpu_build, bazar_cpu_isa, bazar_dependencies, bazar_narinfo, bazar_guix_signature, bazar_trust_store, bazar_manager, vy_card;

{ ---------- встановлення ---------- }

const
  HashChars = bazar_manager.HashChars;

{ ---------- самоперев╕рка ---------- }

var
  Failed: Integer = 0;

procedure Check(const Name: string; Ok: Boolean);
begin
  if Ok then
    WriteLn('ок    ', Name)
  else
  begin
    WriteLn('FAIL  ', Name);
    Inc(Failed);
  end;
end;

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

function ReadFileText(const Path: string): string;
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  try
    SetLength(Result, F.Size);
    if F.Size > 0 then
      F.ReadBuffer(Result[1], F.Size);
  finally
    F.Free;
  end;
end;

{ Р╕вень x86-64, який bazar може заявити сам, коли --cpu-level не задано:
  сп╕льний п╕дтверджений ISA ус╕х CPU цього хоста (bazar_cpu_isa, /proc/cpuinfo).
  Якщо п╕дтвердити не вдалося, лиша╓ться v1: базова x86-64, н╕чого вище не
  вгаду╓ться. Явний --cpu-level (зн╕мок wsm.cpu ц╕л╕) цим не зм╕ню╓ться. }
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
    Note := 'сп╕льний ISA-р╕вень CPU не п╕дтверджений (' + Err + '); беру v1';
    Result := 1;
  end;
end;

procedure CopyBuildResult(const SourcePath, DestPath: string);
var
  Src, Dst: TFileStream;
begin
  if not IsRegularFile(SourcePath) then
    raise ENar.Create('результат FPC не ╓ звичайним файлом: ' + SourcePath);
  if IsLink(DestPath) or FileExists(DestPath) or DirectoryExists(DestPath) then
    raise ENar.Create('файл призначення вже ╕сну╓, не перезаписую: ' + DestPath);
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
  Hash, Stage, Payload, MetaText, Heading: string;
  F: TFileStream;
begin
  if IsLink(CacheFile) or not IsRegularFile(CacheFile) then
    raise ENar.Create('build cache ма╓ бути звичайним NAR-файлом: ' + CacheFile);
  InspectNarCandidate(CacheFile, Card, HasCard, Hash);
  if not HasCard then
    raise ENar.Create('build cache NAR не ма╓ package.card: ' + CacheFile);
  if Card.Id + '-' + Card.Version <> PackageStem then
    raise ENar.Create('build cache м╕стить ╕нший пакет: ' +
      Card.Id + '-' + Card.Version);
  if Card.HardwareLevel <> CpuLevel then
    raise ENar.Create('build cache ма╓ ╕нший hw-р╕вень');
  if Card.Run = '' then
    raise ENar.Create('build cache package.card не ма╓ run');

  Stage := CreateStageDir(GetTempDir, '.bazar-build-verify-');
  Payload := IncludeTrailingPathDelimiter(Stage) + 'payload';
  try
    F := TFileStream.Create(CacheFile, fmOpenRead or fmShareDenyWrite);
    try
      NarUnpack(F, Payload);
    finally
      F.Free;
    end;
    if not CheckCard(Payload, Heading) then
      raise ENar.Create('build cache пакет утратив package.card');
    if not ReadWhole(IncludeTrailingPathDelimiter(Payload) +
      'bazar-build.meta', MetaText) then
      raise ENar.Create('build cache не ма╓ bazar-build.meta');
    if MetaText <> ExpectedMeta then
      raise ENar.Create('build cache метадан╕ не в╕дпов╕дають точному проф╕лю зб╕рки');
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
    raise ENar.Create('теку вих╕дних код╕в не знайдено або це symlink: ' + SourceDir);
  if not ReadWhole(IncludeTrailingPathDelimiter(FullSourceDir) +
    'package.card', CardText) then
    raise ENar.Create('локальна зб╕рка потребу╓ package.card');
  if not CardParse(CardText, Card, Err) then
    raise ENar.Create('package.card: ' + Err);
  if Card.FormatVersion <> 2 then
    raise ENar.Create('локальна зб╕рка потребу╓ package.card формату card=2');
  { With no explicit --cpu-level, build exactly the target declared by
    package.card, but never above the live common CPU capability. }
  if CpuLevel = 0 then
    CpuLevel := Card.HardwareLevel;
  if (CpuLevel < 1) or (CpuLevel > 4) then
    raise ENar.Create('вибраний апаратний р╕вень ма╓ бути v1..v4');
  if CpuLevel > DetectedCpuLevel then
    raise ENar.Create('package.card/--cpu-level v' + IntToStr(CpuLevel) +
      ' перевищу╓ п╕дтверджений сп╕льний ISA-р╕вень v' +
      IntToStr(DetectedCpuLevel));
  if (CpuCeiling <> 0) and (CpuLevel > CpuCeiling) then
    raise ENar.Create('package.card hw=' + CardHardwareLevelName(CpuLevel) +
      ' перевищу╓ обмеження вибору ' + CardHardwareLevelName(CpuCeiling));
  BuiltLevel := CpuLevel;
  WriteLn('сп╕льний CPU ISA хоста: v', DetectedCpuLevel,
    '; ц╕ль зб╕рки: v', CpuLevel);
  if Card.HardwareLevel <> CpuLevel then
    raise ENar.Create('package.card hw=' + CardHardwareLevelName(Card.HardwareLevel) +
      ' не зб╕га╓ться з вибраною ц╕ллю ' + CardHardwareLevelName(CpuLevel));
  if Card.Run = '' then
    raise ENar.Create('package.card ма╓ оголосити run=╤М''Я_ВИКОНУВАНОГО_ФАЙЛА');
  if not ReadWhole(IncludeTrailingPathDelimiter(FullSourceDir) + Card.Icon,
    IconText) then
    raise ENar.Create('package.card: нема╓ файла значка ' + Card.Icon);
  if not CardIconParse(IconText, Icon, Err) then
    raise ENar.Create(Card.Icon + ': ' + Err);
  if IsLink(IncludeTrailingPathDelimiter(FullSourceDir) + ProjectFile) or
     not IsRegularFile(IncludeTrailingPathDelimiter(FullSourceDir) + ProjectFile) then
    raise ENar.Create('файл про╓кту ма╓ бути звичайним файлом у корен╕ джерел');
  if IsLink(IncludeTrailingPathDelimiter(FullSourceDir) + Card.Run) or
     FileExists(IncludeTrailingPathDelimiter(FullSourceDir) + Card.Run) or
     DirectoryExists(IncludeTrailingPathDelimiter(FullSourceDir) + Card.Run) then
    raise ENar.Create('run-файл уже ╕сну╓ у джерелах; build не перезапису╓ файли');
  if IsLink(IncludeTrailingPathDelimiter(FullSourceDir) + 'bazar-build.meta') or
     FileExists(IncludeTrailingPathDelimiter(FullSourceDir) + 'bazar-build.meta') or
     DirectoryExists(IncludeTrailingPathDelimiter(FullSourceDir) + 'bazar-build.meta') then
    raise ENar.Create('bazar-build.meta уже ╕сну╓ у джерелах');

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
    raise ENar.Create('FPC не п╕дтриму╓ потр╕бний апаратний проф╕ль: ' + Err);

  SourceHash := NarHash(FullSourceDir);
  PackageStem := Card.Id + '-' + Card.Version;
  if (ExpectedPackageStem <> '') and (PackageStem <> ExpectedPackageStem) then
    raise ENar.Create('джерела належать ' + PackageStem +
      ', оч╕кувався ' + ExpectedPackageStem);
  CacheKey := FpcBuildCacheKey(PackageStem, SourceHash, FpcVersion,
    TargetCPU, TargetOS, Profile);
  ExpectedMeta := BuildMetadata(SourceHash, FpcVersion, TargetCPU,
    TargetOS, Profile, CacheKey);
  CacheDir := IncludeTrailingPathDelimiter(ExpandFileName(Root)) + '.build-cache';
  if IsLink(CacheDir) or
     ((FileExists(CacheDir)) and not DirectoryExists(CacheDir)) then
    raise ENar.Create('build cache path ма╓ бути звичайним каталогом: ' + CacheDir);
  if not ForceDirectories(CacheDir) then
    raise ENar.Create('не вдалося створити build cache: ' + CacheDir);
  CacheFile := IncludeTrailingPathDelimiter(CacheDir) + CacheKey + '.nar';
  HasCache := IsLink(CacheFile) or FileExists(CacheFile) or DirectoryExists(CacheFile);
  if HasCache then
  begin
    ValidateBuildCacheFile(CacheFile, ExpectedMeta, PackageStem, CpuLevel);
    WriteLn('кеш: ', CacheKey);
    Installed := InstallNarWithHardware(CacheFile, Root, '', Dest, '', '', False,
      SignerKeyName, CpuLevel, PackageStem);
    if Installed then
      WriteLn('встановлено з кешу: ', Dest)
    else
      WriteLn('вже встановлено: ', Dest);
    Exit;
  end;

  Stage := CreateStageDir(GetTempDir, '.bazar-build-');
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
    PackNarSafely(FullSourceDir, CacheFile);
  finally
    if MetaAdded then
      DeleteFile(IncludeTrailingPathDelimiter(FullSourceDir) + 'bazar-build.meta');
    if BinaryAdded then
      DeleteFile(IncludeTrailingPathDelimiter(FullSourceDir) + Card.Run);
    RemoveTree(Stage);
  end;

  ValidateBuildCacheFile(CacheFile, ExpectedMeta, PackageStem, CpuLevel);
  WriteLn('з╕брано: ', PackageStem, ' для ',
    CardHardwareLevelName(CpuLevel));
  WriteLn('FPC: ', FpcVersion, ' [', TargetOS, '/', TargetCPU, '] (-Cp',
    Profile.CpuTarget, ' -Op', Profile.OptimizationTarget, ' -Cf',
    Profile.FpuTarget, ')');
  WriteLn('source SHA-256: ', SourceHash);
  WriteLn('cache key: ', CacheKey);
  Installed := InstallNarWithHardware(CacheFile, Root, '', Dest, '', '', False,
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
    raise ENar.Create('недопустиме ╕м''я пакета: ' + PackageStem);
  if (CpuLevel < 1) or (CpuLevel > 4) then
    raise ENar.Create('--cpu-level ма╓ бути v1..v4');
  if (SourceDir = '') <> (ProjectFile = '') then
    raise ENar.Create('--source ╕ --project потр╕бно вказати разом');
  if IsLink(VariantsDir) then
    raise ENar.Create('тека вар╕ант╕в не може бути символьним посиланням: ' + VariantsDir);
  HasVariantDirectory := DirectoryExists(VariantsDir);
  HasVariant := False;
  Reason := 'теки готових вар╕ант╕в нема╓';
  if HasVariantDirectory then
    HasVariant := SelectBestVariant(VariantsDir, PackageStem, CpuLevel,
      SelectedFile, SelectedHash, SelectedLevel, Reason);

  if not HasVariant then
  begin
    if SourceDir = '' then
      raise ENar.Create(Reason);
    if RequireSignature then
      raise ENar.Create('локально з╕браний NAR не ма╓ п╕дпису дов╕реного видавця; ' +
        'в╕дмова через --require-signature');
    if WantHash <> '' then
      raise ENar.Create('--hash застосову╓ться лише до готового NAR; локальний результат матиме ╕нший хеш');
    WriteLn('нема╓ сум╕сного готового вар╕анта: ', Reason);
    WriteLn('локальна зб╕рка з джерел для ', PackageStem);
    { Клас локально╖ зб╕рки визнача╓ package.card. Переда╓мо 0, щоб
      BuildPackage узяв саме декларац╕ю пакета й окремо перев╕рив ╖╖ проти CPU. }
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
    raise ENar.Create('--hash ма╓ бути щонайменше 7 hex-л╕тер');
  if (WantHash <> '') and
     (Copy(SelectedHash, 1, Length(WantHash)) <> LowerCase(WantHash)) then
    raise ENar.Create('вибраний вар╕ант не в╕дпов╕да╓ --hash');
  if InstallNarWithHardware(SelectedFile, Root, SelectedHash, Dest,
    SelectedNarInfo, TrustedKeysDir, RequireSignature, SignerKeyName,
    CpuLevel, PackageStem) then
    WriteLn('встановлено: ', Dest)
  else
    WriteLn('уже встановлено: ', Dest);
  WriteLn('вар╕ант: ', CardHardwareLevelName(SelectedLevel), ' - ',
    ExtractFileName(SelectedFile));
end;

function SizeOfFile(const Path: string): Int64;
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  try
    Result := F.Size;
  finally
    F.Free;
  end;
end;

function PackToString(const Dir: string): string;
var
  M: TMemoryStream;
begin
  M := TMemoryStream.Create;
  try
    NarPack(Dir, M);
    SetLength(Result, M.Size);
    if M.Size > 0 then
      Move(M.Memory^, Result[1], M.Size);
  finally
    M.Free;
  end;
end;

function Unpacks(const Data, Dir: string): Boolean;
var
  M: TMemoryStream;
begin
  Result := True;
  M := TMemoryStream.Create;
  try
    if Length(Data) > 0 then
      M.WriteBuffer(Data[1], Length(Data));
    M.Position := 0;
    try
      NarUnpack(M, Dir);
    except
      on ENar do
        Result := False;
    end;
  finally
    M.Free;
  end;
end;

function Str8(const T: string): string;
var
  M: TMemoryStream;
begin
  M := TMemoryStream.Create;
  try
    PutStr(M, T);
    SetLength(Result, M.Size);
    Move(M.Memory^, Result[1], M.Size);
  finally
    M.Free;
  end;
end;

function DeepDirectoryNar(Depth: Integer): string;
var
  Node: string;
  I: Integer;
begin
  Node := Str8('(') + Str8('type') + Str8('directory') + Str8(')');
  for I := 1 to Depth do
    Node := Str8('(') + Str8('type') + Str8('directory') +
      Str8('entry') + Str8('(') + Str8('name') + Str8('x') +
      Str8('node') + Node + Str8(')') + Str8(')');
  Result := Str8(Magic) + Node;
end;

procedure MetadataRegularFilesSelfTest(const Root: string);
{$IFDEF UNIX}
var
  Dir, Path, CardText, IconText, Title: string;
  Refused: Boolean;
  I: Integer;
{$ENDIF}
begin
{$IFDEF UNIX}
  { FIFO у package.card не ╓ в╕дсутньою карткою ╕ не може бути в╕дкритий. }
  Dir := Root + PathDelim + 'check-fifo-card';
  ForceDirectories(Dir);
  Path := Dir + PathDelim + 'package.card';
  if fpMkFifo(PChar(Path), &600) <> 0 then
    raise ENar.Create('не вдалося створити FIFO package.card для self-test');
  Refused := False;
  try
    CheckCard(Dir, Title);
  except
    on ENar do
      Refused := True;
  end;
  Check('check: FIFO зам╕сть package.card в╕дхиля╓ться без блокування', Refused);
  RemoveTree(Dir);

  IconText := '';
  for I := 1 to CardIconSize do
    IconText := IconText + StringOfChar('.', CardIconSize) + #10;

  { Значок теж чита╓ться як metadata ╕ мусить бути звичайним файлом. }
  Dir := Root + PathDelim + 'check-fifo-icon';
  ForceDirectories(Dir);
  CardText := 'card=1' + #10 + 'id=fifo-icon' + #10 + 'version=1.0' + #10 +
    'title=FIFO icon' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.pipe' + #10;
  WriteFile(Dir + PathDelim + 'package.card', CardText);
  Path := Dir + PathDelim + 'icon.pipe';
  if fpMkFifo(PChar(Path), &600) <> 0 then
    raise ENar.Create('не вдалося створити FIFO значка для self-test');
  Refused := False;
  try
    CheckCard(Dir, Title);
  except
    on ENar do
      Refused := True;
  end;
  Check('check: FIFO зам╕сть значка в╕дхиля╓ться без блокування', Refused);
  RemoveTree(Dir);

  { run не чита╓ться, але також ма╓ бути звичайним файлом. }
  Dir := Root + PathDelim + 'check-fifo-run';
  ForceDirectories(Dir);
  CardText := 'card=1' + #10 + 'id=fifo-run' + #10 + 'version=1.0' + #10 +
    'title=FIFO run' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 + 'run=run.pipe' + #10;
  WriteFile(Dir + PathDelim + 'package.card', CardText);
  WriteFile(Dir + PathDelim + 'icon.txt', IconText);
  Path := Dir + PathDelim + 'run.pipe';
  if fpMkFifo(PChar(Path), &600) <> 0 then
    raise ENar.Create('не вдалося створити FIFO програми для self-test');
  Refused := False;
  try
    CheckCard(Dir, Title);
  except
    on ENar do
      Refused := True;
  end;
  Check('check: FIFO зам╕сть run в╕дхиля╓ться', Refused);
  RemoveTree(Dir);
{$ENDIF}
end;

procedure ArchiveLimitsSelfTest(const Root: string);
var
  M: TMemoryStream;
  F: TFileStream;
  Data, Dest, Name, PackRoot, Current, SpecialRoot, SpecialPath: string;
  LockedRoot, LockedPath, TokenPath: string;
  I: Integer;
  Refused: Boolean;
begin
  { Захист ма╓ працювати ╕ п╕д час створення арх╕ву, а не лише його читання. }
  PackRoot := Root + PathDelim + 'nar-pack-depth';
  ForceDirectories(PackRoot);
  Current := PackRoot;
  for I := 1 to NarMaxDepth + 1 do
  begin
    Current := IncludeTrailingPathDelimiter(Current) + 'x';
    if not CreateDir(Current) then
      raise ENar.Create('не вдалося побудувати дерево для NAR depth self-test');
  end;
  M := TMemoryStream.Create;
  try
    Refused := False;
    try
      NarPack(PackRoot, M);
    except
      on ENar do
        Refused := True;
    end;
    Check('NAR pack: надм╕рна глибина дерева в╕дхиля╓ться',
          Refused and (M.Size > 0));
  finally
    M.Free;
  end;

  { PackNarSafely не публ╕ку╓ частковий NAR ╕ прибира╓ власний stage. }
  Dest := Root + PathDelim + 'nar-pack-depth.nar';
  Refused := False;
  try
    PackNarSafely(PackRoot, Dest);
  except
    on ENar do
      Refused := True;
  end;
  Check('bazar pack: надм╕рна глибина не лиша╓ арх╕ву або staging',
        Refused and (not FileExists(Dest)) and
        (not DirectoryExists(Root + PathDelim + '.bazar-pack-' + IntToStr(GetProcessID))));
  RemoveTree(PackRoot);

{$IFDEF UNIX}
  { FIFO не ╓ звичайним файлом: читання його як файла могло б зависнути. }
  SpecialRoot := Root + PathDelim + 'nar-special-node';
  ForceDirectories(SpecialRoot);
  SpecialPath := SpecialRoot + PathDelim + 'pipe';
  if fpMkFifo(PChar(SpecialPath), &600) <> 0 then
    raise ENar.Create('не вдалося створити FIFO для NAR self-test');
  M := TMemoryStream.Create;
  try
    Refused := False;
    try
      NarPack(SpecialRoot, M);
    except
      on ENar do
        Refused := True;
    end;
    Check('NAR pack: FIFO в╕дхиля╓ться зам╕сть читання як звичайного файла', Refused);
  finally
    M.Free;
  end;
  RemoveTree(SpecialRoot);

  { ╤мена, як╕ розпаковувач в╕дхиля╓ для переносимост╕, не можна запакувати. }
  SpecialRoot := Root + PathDelim + 'nar-invalid-name';
  ForceDirectories(SpecialRoot);
  WriteFile(SpecialRoot + PathDelim + 'bad\name', 'payload');
  M := TMemoryStream.Create;
  try
    Refused := False;
    try
      NarPack(SpecialRoot, M);
    except
      on ENar do
        Refused := True;
    end;
    Check('NAR pack: непереносиме ╕м''я з backslash в╕дхиля╓ться', Refused);
  finally
    M.Free;
  end;
  RemoveTree(SpecialRoot);

  { Нема╓ права читати вкладений каталог - не можна мовчки хешувати його як порожн╕й. }
  if fpGetEuid <> 0 then
  begin
    LockedRoot := Root + PathDelim + 'nar-unreadable';
    LockedPath := LockedRoot + PathDelim + 'locked';
    ForceDirectories(LockedPath);
    if fpChmod(LockedPath, 0) <> 0 then
      raise ENar.Create('не вдалося закрити доступ до NAR self-test каталогу');
    M := TMemoryStream.Create;
    try
      Refused := False;
      try
        NarPack(LockedRoot, M);
      except
        on ENar do
          Refused := True;
      end;
      Check('NAR pack: помилка читання каталогу в╕дхиля╓ться, а не да╓ порожн╕й вузол',
            Refused);
    finally
      fpChmod(LockedPath, &700);
      M.Free;
    end;
    RemoveTree(LockedRoot);
  end;
{$ENDIF}

  { Межове значення р╕вно 1 MiB лиша╓ться допустимим з обох бок╕в формату.
    Файловий пот╕к тут навмисний: тесту╓мо контракт TStream без тимчасового
    мегабайтного буфера TMemoryStream, який приховував би помилки керування
    пам'яттю в╕д самого записувача. }
  TokenPath := Root + PathDelim + 'nar-token-limit.bin';
  Data := StringOfChar('x', NarMaxToken);
  F := TFileStream.Create(TokenPath, fmCreate);
  try
    PutStr(F, Data);
    Check('NAR put: службовий рядок р╕вно 1 MiB прийма╓ться',
          F.Size = NarMaxToken + 8);
  finally
    F.Free;
    DeleteFile(TokenPath);
    Data := '';
  end;

  { Записувач не ма╓ створювати службов╕ рядки, як╕ читач не прийме. }
  Data := StringOfChar('x', NarMaxToken + 1);
  F := TFileStream.Create(TokenPath, fmCreate);
  try
    Refused := False;
    try
      PutStr(F, Data);
    except
      on ENar do
        Refused := True;
    end;
    Check('NAR put: службовий рядок понад 1 MiB в╕дхиля╓ться до запису',
          Refused and (F.Size = 0));
  finally
    F.Free;
    DeleteFile(TokenPath);
    Data := '';
  end;

  Data := DeepDirectoryNar(NarMaxDepth + 1);
  M := TMemoryStream.Create;
  try
    M.WriteBuffer(Data[1], Length(Data));
    M.Position := 0;
    Dest := Root + PathDelim + 'nar-depth-limit';
    Refused := False;
    try
      UnpackNarSafely(M, Dest);
    except
      on ENar do
        Refused := True;
    end;
    Check('NAR: надм╕рна глибина дерева в╕дхиля╓ться без публ╕кац╕╖',
          Refused and (not DirectoryExists(Dest)) and (not FileExists(Dest)));
  finally
    M.Free;
  end;

  M := TMemoryStream.Create;
  try
    PutStr(M, Magic);
    PutStr(M, '(');
    PutStr(M, 'type');
    PutStr(M, 'directory');
    for I := 1 to NarMaxNodes do
    begin
      Name := IntToStr(I);
      while Length(Name) < 8 do
        Name := '0' + Name;
      Name := 'n' + Name;
      PutStr(M, 'entry');
      PutStr(M, '(');
      PutStr(M, 'name');
      PutStr(M, Name);
      PutStr(M, 'node');
      PutStr(M, '(');
      PutStr(M, 'type');
      PutStr(M, 'directory');
      PutStr(M, ')');
      PutStr(M, ')');
    end;
    PutStr(M, ')');
    M.Position := 0;
    Dest := Root + PathDelim + 'nar-node-limit';
    Refused := False;
    try
      UnpackNarSafely(M, Dest);
    except
      on ENar do
        Refused := True;
    end;
    Check('NAR: надм╕рна к╕льк╕сть вузл╕в в╕дхиля╓ться без публ╕кац╕╖',
          Refused and (not DirectoryExists(Dest)) and (not FileExists(Dest)));
  finally
    M.Free;
  end;
end;

procedure DependencySelfTest;
var
  Root, Candidate, DepSource, DepDir, CardPath, CandidateId, DepId, Missing, Cycle, Problem: string;
  TransitSource, TransitDir, TransitId, GhostId: string;
  MismatchSource, MismatchDir, MismatchId: string;
  InvalidIconSource, InvalidIconDir, InvalidIconId: string;
  InvalidRunSource, InvalidRunDir, InvalidRunId: string;
  FifoIconDir, FifoIconId, FifoRunDir, FifoRunId, FifoPath: string;
  FifoCardDir, FifoCardId: string;
  Src, Archive, InstallRoot, Dest, IconText, Hash, RequiresId, OriginalCard: string;
  Dependents, LinkPath: string;
  F: TFileStream;
  Refused, Fresh: Boolean;
  I: Integer;
begin
  Root := IncludeTrailingPathDelimiter(GetTempDir) + 'bazar-dependencies-' + IntToStr(GetProcessID);
  RemoveTree(Root);
  Candidate := Root + PathDelim + 'candidate-1.0-0123456';
  CandidateId := 'candidate-1.0-0123456';
  DepId := 'dep-1.0-abcdef0';
  ForceDirectories(Candidate);
  WriteFile(Candidate + PathDelim + 'package.card',
    'card=2' + #10 + 'id=candidate' + #10 + 'version=1.0' + #10 +
    'title=Кандидат' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 +
    'needs.1=' + DepId + #10 + 'needs.2=other-1.0-abcdef1' + #10);
  IconText := '';
  for I := 1 to CardIconSize do
    IconText := IconText + StringOfChar('.', CardIconSize) + #10;
  WriteFile(Candidate + PathDelim + 'icon.txt', IconText);

  Check('залежност╕: ус╕ в╕дсутн╕ точн╕ ID перел╕чено',
        (not DependencyStatus(Candidate, CandidateId, Root, Missing, Cycle, Problem)) and
        (Pos(DepId, Missing) > 0) and (Pos('other-1.0-abcdef1', Missing) > 0) and
        (Cycle = '') and (Problem = ''));

  { Побудувати справжн╕й directory-ID: хеш береться з NAR-представлення теки. }
  DepSource := Root + PathDelim + 'dep-content';
  ForceDirectories(DepSource);
  WriteFile(DepSource + PathDelim + 'package.card',
    'card=1' + #10 + 'id=dep' + #10 + 'version=1.0' + #10 +
    'title=Залежн╕сть' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10);
  IconText := '';
  for I := 1 to CardIconSize do
    IconText := IconText + StringOfChar('.', CardIconSize) + #10;
  WriteFile(DepSource + PathDelim + 'icon.txt', IconText);
  Archive := Root + PathDelim + 'dep-content.nar';
  F := TFileStream.Create(Archive, fmCreate);
  try
    NarPack(DepSource, F);
  finally
    F.Free;
  end;
  F := TFileStream.Create(Archive, fmOpenRead or fmShareDenyWrite);
  try
    Hash := Sha256Stream(F);
  finally
    F.Free;
  end;
  DepId := 'dep-1.0-' + Copy(Hash, 1, HashChars);
  DepDir := Root + PathDelim + DepId;
  if not RenameFile(DepSource, DepDir) then
    raise ENar.Create('не вдалось п╕дготувати тестову залежн╕сть');
  WriteFile(Candidate + PathDelim + 'package.card',
    'card=2' + #10 + 'id=candidate' + #10 + 'version=1.0' + #10 +
    'title=Кандидат' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 + 'needs.1=' + DepId + #10);
  Check('залежност╕: встановлений точний ID ╕ вм╕ст приймаються',
        DependencyStatus(Candidate, CandidateId, Root, Missing, Cycle, Problem));

  { Каталог ма╓ в╕дпов╕дати id/version, записаним у власн╕й картц╕. }
  MismatchSource := Root + PathDelim + 'identity-mismatch';
  ForceDirectories(MismatchSource);
  WriteFile(MismatchSource + PathDelim + 'package.card',
    'card=1' + #10 + 'id=spoofed' + #10 + 'version=1.0' + #10 +
    'title=╤нша ╕дентичн╕сть' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10);
  WriteFile(MismatchSource + PathDelim + 'icon.txt', IconText);
  Archive := Root + PathDelim + 'identity-mismatch.nar';
  F := TFileStream.Create(Archive, fmCreate);
  try
    NarPack(MismatchSource, F);
  finally
    F.Free;
  end;
  F := TFileStream.Create(Archive, fmOpenRead or fmShareDenyWrite);
  try
    Hash := Sha256Stream(F);
  finally
    F.Free;
  end;
  MismatchId := 'alias-1.0-' + Copy(Hash, 1, HashChars);
  MismatchDir := Root + PathDelim + MismatchId;
  if not RenameFile(MismatchSource, MismatchDir) then
    raise ENar.Create('не вдалось п╕дготувати тест нев╕дпов╕дно╖ ╕дентичност╕');
  WriteFile(Candidate + PathDelim + 'package.card',
    'card=2' + #10 + 'id=candidate' + #10 + 'version=1.0' + #10 +
    'title=Кандидат' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 + 'needs.1=' + MismatchId + #10);
  Check('залежност╕: id/version картки мусять зб╕гатися з точним ID каталогу',
        (not DependencyStatus(Candidate, CandidateId, Root, Missing, Cycle, Problem)) and
        (Pos('ID картки', Problem) > 0) and (Missing = '') and (Cycle = ''));
  WriteFile(Candidate + PathDelim + 'package.card',
    'card=2' + #10 + 'id=candidate' + #10 + 'version=1.0' + #10 +
    'title=Кандидат' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 + 'needs.1=' + DepId + #10);

  { Пакет ╕з синтаксично правильною карткою, але без заявленого значка, не ╓ залежн╕стю. }
  InvalidIconSource := Root + PathDelim + 'invalid-icon-content';
  ForceDirectories(InvalidIconSource);
  WriteFile(InvalidIconSource + PathDelim + 'package.card',
    'card=1' + #10 + 'id=bad-icon' + #10 + 'version=1.0' + #10 +
    'title=Без значка' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=missing.txt' + #10);
  Archive := Root + PathDelim + 'invalid-icon-content.nar';
  F := TFileStream.Create(Archive, fmCreate);
  try
    NarPack(InvalidIconSource, F);
  finally
    F.Free;
  end;
  F := TFileStream.Create(Archive, fmOpenRead or fmShareDenyWrite);
  try
    Hash := Sha256Stream(F);
  finally
    F.Free;
  end;
  InvalidIconId := 'bad-icon-1.0-' + Copy(Hash, 1, HashChars);
  InvalidIconDir := Root + PathDelim + InvalidIconId;
  if not RenameFile(InvalidIconSource, InvalidIconDir) then
    raise ENar.Create('не вдалось п╕дготувати залежн╕сть без значка');
  WriteFile(Candidate + PathDelim + 'package.card',
    'card=2' + #10 + 'id=candidate' + #10 + 'version=1.0' + #10 +
    'title=Кандидат' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 + 'needs.1=' + InvalidIconId + #10);
  Check('залежност╕: пакет без заявленого значка в╕дхиля╓ться',
        (not DependencyStatus(Candidate, CandidateId, Root, Missing, Cycle, Problem)) and
        (Pos('значка', Problem) > 0));

  { Так само картка не може оголосити програму, яко╖ в пакет╕ нема╓. }
  InvalidRunSource := Root + PathDelim + 'invalid-run-content';
  ForceDirectories(InvalidRunSource);
  WriteFile(InvalidRunSource + PathDelim + 'package.card',
    'card=1' + #10 + 'id=bad-run' + #10 + 'version=1.0' + #10 +
    'title=Без програми' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 + 'run=missing-run' + #10);
  WriteFile(InvalidRunSource + PathDelim + 'icon.txt', IconText);
  Archive := Root + PathDelim + 'invalid-run-content.nar';
  F := TFileStream.Create(Archive, fmCreate);
  try
    NarPack(InvalidRunSource, F);
  finally
    F.Free;
  end;
  F := TFileStream.Create(Archive, fmOpenRead or fmShareDenyWrite);
  try
    Hash := Sha256Stream(F);
  finally
    F.Free;
  end;
  InvalidRunId := 'bad-run-1.0-' + Copy(Hash, 1, HashChars);
  InvalidRunDir := Root + PathDelim + InvalidRunId;
  if not RenameFile(InvalidRunSource, InvalidRunDir) then
    raise ENar.Create('не вдалось п╕дготувати залежн╕сть без програми');
  WriteFile(Candidate + PathDelim + 'package.card',
    'card=2' + #10 + 'id=candidate' + #10 + 'version=1.0' + #10 +
    'title=Кандидат' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 + 'needs.1=' + InvalidRunId + #10);
  Check('залежност╕: пакет без оголошено╖ програми в╕дхиля╓ться',
        (not DependencyStatus(Candidate, CandidateId, Root, Missing, Cycle, Problem)) and
        (Pos('програми', Problem) > 0));

{$IFDEF UNIX}
  { Спец╕альн╕ вузли в metadata не можна в╕дкривати як файли: FIFO зависа╓
    без writer-а. Перев╕ря╓мо обидва шляхи, як╕ ран╕ше читали metadata. }
  FifoIconId := 'fifo-icon-1.0-abcdef0';
  FifoIconDir := Root + PathDelim + FifoIconId;
  ForceDirectories(FifoIconDir);
  WriteFile(FifoIconDir + PathDelim + 'package.card',
    'card=1' + #10 + 'id=fifo-icon' + #10 + 'version=1.0' + #10 +
    'title=FIFO icon' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.pipe' + #10);
  FifoPath := FifoIconDir + PathDelim + 'icon.pipe';
  if fpMkFifo(PChar(FifoPath), &600) <> 0 then
    raise ENar.Create('не вдалося створити FIFO значка для dependency self-test');
  WriteFile(Candidate + PathDelim + 'package.card',
    'card=2' + #10 + 'id=candidate' + #10 + 'version=1.0' + #10 +
    'title=Кандидат' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 + 'needs.1=' + FifoIconId + #10);
  Refused := not DependencyStatus(Candidate, CandidateId, Root, Missing, Cycle, Problem);
  Check('залежност╕: FIFO зам╕сть значка в╕дхиля╓ться без блокування',
        Refused and (Pos('значка', Problem) > 0) and
        (Pos('не ╓ звичайним файлом', Problem) > 0));
  if not (Refused and (Pos('значка', Problem) > 0) and
      (Pos('не ╓ звичайним файлом', Problem) > 0)) then
    WriteLn('      причина: ', Problem);

  FifoRunId := 'fifo-run-1.0-abcdef0';
  FifoRunDir := Root + PathDelim + FifoRunId;
  ForceDirectories(FifoRunDir);
  WriteFile(FifoRunDir + PathDelim + 'package.card',
    'card=1' + #10 + 'id=fifo-run' + #10 + 'version=1.0' + #10 +
    'title=FIFO run' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 + 'run=run.pipe' + #10);
  WriteFile(FifoRunDir + PathDelim + 'icon.txt', IconText);
  FifoPath := FifoRunDir + PathDelim + 'run.pipe';
  if fpMkFifo(PChar(FifoPath), &600) <> 0 then
    raise ENar.Create('не вдалося створити FIFO run для dependency self-test');
  WriteFile(Candidate + PathDelim + 'package.card',
    'card=2' + #10 + 'id=candidate' + #10 + 'version=1.0' + #10 +
    'title=Кандидат' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 + 'needs.1=' + FifoRunId + #10);
  Check('залежност╕: FIFO зам╕сть run в╕дхиля╓ться без блокування',
        (not DependencyStatus(Candidate, CandidateId, Root, Missing, Cycle, Problem)) and
        (Pos('програми', Problem) > 0));

  { Root package check must reject the same non-regular metadata nodes. }
  FifoCardId := 'fifo-card-1.0-abcdef0';
  FifoCardDir := Root + PathDelim + FifoCardId;
  ForceDirectories(FifoCardDir);
  FifoPath := FifoCardDir + PathDelim + 'package.card';
  if fpMkFifo(PChar(FifoPath), &600) <> 0 then
    raise ENar.Create('не вдалося створити FIFO картки для bazar self-test');
  WriteFile(Candidate + PathDelim + 'package.card',
    'card=2' + #10 + 'id=candidate' + #10 + 'version=1.0' + #10 +
    'title=Кандидат' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 + 'needs.1=' + FifoCardId + #10);
  Check('залежност╕: FIFO зам╕сть package.card в╕дхиля╓ться без блокування',
        (not DependencyStatus(Candidate, CandidateId, Root, Missing, Cycle, Problem)) and
        (Problem <> ''));
  Refused := False;
  try
    CheckCard(FifoCardDir, Problem);
  except
    on ENar do
      Refused := True;
  end;
  Check('bazar check: FIFO зам╕сть package.card в╕дхиля╓ться без блокування', Refused);

  Refused := False;
  try
    CheckCard(FifoIconDir, Problem);
  except
    on ENar do
      Refused := True;
  end;
  Check('bazar check: FIFO зам╕сть значка в╕дхиля╓ться без блокування', Refused);

  Refused := False;
  try
    CheckCard(FifoRunDir, Problem);
  except
    on ENar do
      Refused := True;
  end;
  Check('bazar check: FIFO зам╕сть run в╕дхиля╓ться без блокування', Refused);
{$ENDIF}

  { Прибира╓мо тестов╕ ID до перев╕рки транзитивного графа. }
  WriteFile(Candidate + PathDelim + 'package.card',
    'card=2' + #10 + 'id=candidate' + #10 + 'version=1.0' + #10 +
    'title=Кандидат' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 + 'needs.1=' + DepId + #10);
  RemoveTree(InvalidIconDir);
  RemoveTree(InvalidRunDir);

  { Транзитивний пакет сам вимага╓ ще один, якого нема╓ у сховищ╕. }
  TransitSource := Root + PathDelim + 'transit-content';
  ForceDirectories(TransitSource);
  GhostId := 'ghost-1.0-badbeef';
  WriteFile(TransitSource + PathDelim + 'package.card',
    'card=2' + #10 + 'id=transit' + #10 + 'version=1.0' + #10 +
    'title=Транзитивний' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 + 'needs.1=' + GhostId + #10);
  WriteFile(TransitSource + PathDelim + 'icon.txt', IconText);
  Archive := Root + PathDelim + 'transit-content.nar';
  F := TFileStream.Create(Archive, fmCreate);
  try
    NarPack(TransitSource, F);
  finally
    F.Free;
  end;
  F := TFileStream.Create(Archive, fmOpenRead or fmShareDenyWrite);
  try
    Hash := Sha256Stream(F);
  finally
    F.Free;
  end;
  TransitId := 'transit-1.0-' + Copy(Hash, 1, HashChars);
  TransitDir := Root + PathDelim + TransitId;
  if not RenameFile(TransitSource, TransitDir) then
    raise ENar.Create('не вдалось п╕дготувати транзитивну тестову залежн╕сть');
  WriteFile(Candidate + PathDelim + 'package.card',
    'card=2' + #10 + 'id=candidate' + #10 + 'version=1.0' + #10 +
    'title=Кандидат' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 + 'needs.1=' + TransitId + #10);
  Check('залежност╕: в╕дсутню транзитивну залежн╕сть знайдено',
        (not DependencyStatus(Candidate, CandidateId, Root, Missing, Cycle, Problem)) and
        (Pos(GhostId, Missing) > 0) and (Cycle = '') and (Problem = ''));
  WriteFile(Candidate + PathDelim + 'package.card',
    'card=2' + #10 + 'id=candidate' + #10 + 'version=1.0' + #10 +
    'title=Кандидат' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 + 'needs.1=' + DepId + #10);

  CardPath := DepDir + PathDelim + 'package.card';
  DeleteFile(CardPath);
  ForceDirectories(CardPath);
  Check('залежност╕: каталог зам╕сть картки в╕дхиля╓ться',
        (not DependencyStatus(Candidate, CandidateId, Root, Missing, Cycle, Problem)) and
        (Problem <> ''));
  RemoveTree(CardPath);

  WriteFile(DepDir + PathDelim + 'package.card',
    'card=2' + #10 + 'id=dep' + #10 + 'version=1.0' + #10 +
    'title=Залежн╕сть' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 + 'needs.1=' + CandidateId + #10);
  Check('залежност╕: цикл показано окремо',
        (not DependencyStatus(Candidate, CandidateId, Root, Missing, Cycle, Problem)) and
        (Cycle <> '') and (Problem = ''));

  { ╤нтеграц╕йний тест: install ма╓ в╕дмовити до публ╕кац╕╖ каталогу. }
  Src := Root + PathDelim + 'blocked-1.0';
  ForceDirectories(Src);
  WriteFile(Src + PathDelim + 'package.card',
    'card=2' + #10 + 'id=blocked' + #10 + 'version=1.0' + #10 +
    'title=Заблокований' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 +
    'needs.1=not-installed-1.0-abcdef0' + #10);
  IconText := '';
  for I := 1 to CardIconSize do
    IconText := IconText + StringOfChar('.', CardIconSize) + #10;
  WriteFile(Src + PathDelim + 'icon.txt', IconText);
  Archive := Root + PathDelim + 'blocked-1.0.nar';
  F := TFileStream.Create(Archive, fmCreate);
  try
    NarPack(Src, F);
  finally
    F.Free;
  end;
  InstallRoot := Root + PathDelim + 'install';
  Refused := False;
  Dest := '';
  try
    InstallNar(Archive, InstallRoot, '', Dest);
  except
    on ENar do
      Refused := True;
  end;
  Check('install: пакет ╕з в╕дсутньою залежн╕стю не публ╕ку╓ться',
        Refused and (Dest <> '') and (not DirectoryExists(Dest)));

  { Нав╕ть коренева картка мусить в╕дпов╕дати ╕мен╕ арх╕ву/каталогу. }
  Src := Root + PathDelim + 'spoof-root';
  ForceDirectories(Src);
  WriteFile(Src + PathDelim + 'package.card',
    'card=1' + #10 + 'id=real-package' + #10 + 'version=1.0' + #10 +
    'title=П╕дм╕на кореня' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10);
  WriteFile(Src + PathDelim + 'icon.txt', IconText);
  Archive := Root + PathDelim + 'spoofed-1.0.nar';
  F := TFileStream.Create(Archive, fmCreate);
  try
    NarPack(Src, F);
  finally
    F.Free;
  end;
  Refused := False;
  Dest := '';
  try
    InstallNar(Archive, InstallRoot, '', Dest);
  except
    on ENar do
      Refused := True;
  end;
  Check('install: картка не може видати root-пакет за ╕нший id/version',
        Refused and (Dest <> '') and (not DirectoryExists(Dest)));

  { Позитивний шлях через реальний NAR: залежн╕сть встановлено за ╖╖ точним ID. }
  Src := Root + PathDelim + 'dep-2.0';
  ForceDirectories(Src);
  WriteFile(Src + PathDelim + 'payload', 'dependency');
  Archive := Root + PathDelim + 'dep-2.0.nar';
  F := TFileStream.Create(Archive, fmCreate);
  try
    NarPack(Src, F);
  finally
    F.Free;
  end;
  F := TFileStream.Create(Archive, fmOpenRead or fmShareDenyWrite);
  try
    Hash := Sha256Stream(F);
  finally
    F.Free;
  end;
  DepId := 'dep-2.0-' + Copy(Hash, 1, HashChars);
  Fresh := InstallNar(Archive, InstallRoot, '', Dest);

  Src := Root + PathDelim + 'requires-1.0';
  ForceDirectories(Src);
  WriteFile(Src + PathDelim + 'package.card',
    'card=2' + #10 + 'id=requires' + #10 + 'version=1.0' + #10 +
    'title=Залежний' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 + 'needs.1=' + DepId + #10);
  WriteFile(Src + PathDelim + 'icon.txt', IconText);
  Archive := Root + PathDelim + 'requires-1.0.nar';
  F := TFileStream.Create(Archive, fmCreate);
  try
    NarPack(Src, F);
  finally
    F.Free;
  end;
  Fresh := InstallNar(Archive, InstallRoot, '', Dest);
  Check('install: пакет ╕з наявною точною залежн╕стю встановлю╓ться',
        Fresh and DirectoryExists(Dest));
  RequiresId := ExtractFileName(ExcludeTrailingPathDelimiter(Dest));
  Check('install: точний хеш наявно╖ залежност╕ зб╕га╓ться',
        DependencyStatus(Dest, RequiresId, InstallRoot, Missing, Cycle, Problem));

  { check не ма╓ дов╕ряти зм╕нен╕й package.card нав╕ть тод╕, коли вона синтаксично д╕йсна.
    ╤накше п╕сля встановлення можна прибрати needs ╕ приховати залежн╕сть. }
  CardPath := Dest + PathDelim + 'package.card';
  if not ReadWhole(CardPath, OriginalCard) then
    raise ENar.Create('не вдалося прочитати тестову картку залежного пакета');
  RequirePackageContentId(Dest, RequiresId);
  WriteFile(CardPath, StringReplace(OriginalCard, 'needs.1=' + DepId + #10, '', []));
  Refused := False;
  try
    RequirePackageContentId(Dest, RequiresId);
  except
    on ENar do
      Refused := True;
  end;
  Check('check: зм╕нена package.card не може приховати needs', Refused);

  { Зворотний ╕ндекс не ма╓ дов╕ряти п╕дм╕нен╕й картц╕ споживача. }
  Refused := False;
  try
    RemoveInstalled(DepId, InstallRoot);
  except
    on ENar do
      Refused := True;
  end;
  Check('remove: п╕дм╕на package.card не прихову╓ зворотну залежн╕сть',
        Refused and DirectoryExists(InstallRoot + PathDelim + DepId));

  WriteFile(CardPath, OriginalCard);

  { Вилучення картки не перетворю╓ пакет ╕з пошкодженим ID на legacy-пакет. }
  if not DeleteFile(CardPath) then
    raise ENar.Create('не вдалося прибрати тестову package.card');
  Refused := False;
  try
    RemoveInstalled(DepId, InstallRoot);
  except
    on ENar do
      Refused := True;
  end;
  Check('remove: видалена package.card не прихову╓ зворотну залежн╕сть',
        Refused and DirectoryExists(InstallRoot + PathDelim + DepId));
  WriteFile(CardPath, OriginalCard);

{$IFDEF UNIX}
  { Посилання на теку може не мати faDirectory; сканер мусить побачити його через lstat. }
  LinkPath := InstallRoot + PathDelim + 'shadow-package';
  if fpSymlink(PChar(Dest), PChar(LinkPath)) <> 0 then
    raise ENar.Create('не вдалося створити тестове посилання на пакет');
  Refused := (not FindInstalledDependents(DepId, InstallRoot, Dependents, Problem)) and
             (Problem <> '');
  Check('remove: зворотна перев╕рка в╕дхиля╓ symlink-запис сховища', Refused);
  if not DeleteFile(LinkPath) then
    raise ENar.Create('не вдалося прибрати тестове посилання на пакет');
{$ENDIF}

  { Зм╕на файл╕в у вже встановлен╕й залежност╕ не повинна лишатися непом╕тною. }
  DepDir := InstallRoot + PathDelim + DepId;
  WriteFile(DepDir + PathDelim + 'payload', 'tampered after install');
  Check('залежност╕: зм╕нений вм╕ст в╕дхиля╓ться, нав╕ть коли каталог ╕сну╓',
        (not DependencyStatus(Dest, RequiresId, InstallRoot, Missing, Cycle, Problem)) and
        (Pos('хеш вм╕сту', Problem) > 0));
  Refused := False;
  try
    InstallNar(Archive, InstallRoot, '', Dest);
  except
    on ENar do
      Refused := True;
  end;
  Check('install: не прийма╓ пакет ╕з п╕дм╕аною встановленою залежн╕стю', Refused);

  { Поверта╓мо тестову залежн╕сть у контрольний стан перед перев╕ркою remove. }
  WriteFile(DepDir + PathDelim + 'payload', 'dependency');
  Check('залежност╕: в╕дновлений payload знову проходить перев╕рку',
        DependencyStatus(Dest, RequiresId, InstallRoot, Missing, Cycle, Problem));

  { Не можна видалити залежн╕сть, поки ╖╖ потребу╓ встановлений пакет. }
  Refused := False;
  try
    RemoveInstalled(DepId, InstallRoot);
  except
    on ENar do
      Refused := True;
  end;
  Check('remove: залежн╕сть захищено в╕д видалення', Refused and DirectoryExists(DepDir));

  { Спочатку видаля╓мо споживача, а тод╕ ста╓ можливим видалити залежн╕сть. }
  RemoveInstalled(RequiresId, InstallRoot);
  Check('remove: залежний пакет видалено', not DirectoryExists(Dest));
  RemoveInstalled(DepId, InstallRoot);
  Check('remove: б╕льше не потр╕бна залежн╕сть видалена', not DirectoryExists(DepDir));

  RemoveTree(Root);
end;

procedure InstallSelfTest;
var
  Root, Src, ReorderedSrc, NarF, Dest, Dest2, Full, BazarRoot, Outside, ForeignStage, AtomicOut, AtomicStage, Heading: string;
  PackOut, PackExisting, PackStage, PackedHash, ExpectedHash: string;
  LongSource, LongArchive, LongName, LongRoot, LongDest: string;
  TooLongSource, TooLongArchive, TooLongName, TooLongRoot, TooLongDest: string;
  NulTarget, ArchiveLink, ArchiveFifo, RejectedRoot, FifoPath: string;
  StoreRootLink, StoreParentLink, StoreAlias, StorePackageId,
  StoreTrustLinkId, StoreVerifySummary, StoreSignerName,
  StoreSignerFingerprint, StoreError: string;
  StorePackages: TBazarInstalledPackages;
  StoreListTruncated, StoreVerifyOk, StoreTrustOk: Boolean;
  F: TFileStream;
  Fresh, Refused: Boolean;
  Icon: TCardIcon;
  Row: Integer;
begin
  Check('sha256 порожнього рядка',
        Sha256String('') = 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855');
  Check('sha256 "abc"',
        Sha256String('abc') = 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
  Check('sha256 довгого вх╕дного (кордон блока 55/56/64 байти)',
        (Sha256String(StringOfChar('a', 55)) = '9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318') and
        (Sha256String(StringOfChar('a', 56)) = 'b35439a4ac6f0948b6d6f9e3c6af0f5f590ce20f1bde7090ef7970686ec6738a') and
        (Sha256String(StringOfChar('a', 64)) = 'ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb'));

  Root := IncludeTrailingPathDelimiter(GetTempDir) + 'bazar-test-' + IntToStr(GetProcessID);
  RemoveTree(Root);
  ForceDirectories(Root);
  ArchiveLimitsSelfTest(Root);
  MetadataRegularFilesSelfTest(Root);
  Src := Root + PathDelim + 'hello-1.0';
  ForceDirectories(Src + PathDelim + 'bin');
  WriteFile(Src + PathDelim + 'bin' + PathDelim + 'hello', 'echo hello');
  WriteFile(Src + PathDelim + 'README', 'прив╕т з /bazar');
  NarF := Root + PathDelim + 'hello-1.0.nar';
  PackOut := Root + PathDelim + 'packed.nar';
  PackStage := Root + PathDelim + '.bazar-pack-' + IntToStr(GetProcessID);
  PackNarSafely(Src, PackOut);

{$IFDEF UNIX}
  { install must reject archive path indirection/special nodes before opening. }
  ArchiveLink := Root + PathDelim + 'archive-link.nar';
  if fpSymlink(PChar(PackOut), PChar(ArchiveLink)) <> 0 then
    raise ENar.Create('не вдалося створити symlink арх╕ву для self-test');
  RejectedRoot := Root + PathDelim + 'install-symlink-archive';
  Refused := False;
  try
    InstallNarWithTrust(ArchiveLink, RejectedRoot, '', Dest, '', '', False, Full);
  except
    on ENar do
      Refused := True;
  end;
  Check('install: symlink зам╕сть NAR в╕дхиля╓ться до в╕дкриття',
        Refused and not DirectoryExists(RejectedRoot));

  Refused := False;
  try
    RequirePackageMatchesArchive(Src, ArchiveLink);
  except
    on ENar do
      Refused := True;
  end;
  Check('check --archive: symlink зам╕сть NAR в╕дхиля╓ться до в╕дкриття', Refused);
  fpUnlink(PChar(ArchiveLink));

  ArchiveFifo := Root + PathDelim + 'archive-fifo.nar';
  if fpMkFifo(PChar(ArchiveFifo), &600) <> 0 then
    raise ENar.Create('не вдалося створити FIFO арх╕ву для self-test');
  RejectedRoot := Root + PathDelim + 'install-fifo-archive';
  Refused := False;
  try
    InstallNarWithTrust(ArchiveFifo, RejectedRoot, '', Dest, '', '', False, Full);
  except
    on ENar do
      Refused := True;
  end;
  Check('install: FIFO зам╕сть NAR в╕дхиля╓ться без блокування',
        Refused and not DirectoryExists(RejectedRoot));

  Refused := False;
  try
    RequirePackageMatchesArchive(Src, ArchiveFifo);
  except
    on ENar do
      Refused := True;
  end;
  Check('check --archive: FIFO зам╕сть NAR в╕дхиля╓ться без блокування', Refused);
  fpUnlink(PChar(ArchiveFifo));
{$ENDIF}

  F := TFileStream.Create(PackOut, fmOpenRead or fmShareDenyWrite);
  try
    PackedHash := Sha256Stream(F);
  finally
    F.Free;
  end;
  ExpectedHash := Sha256String(PackToString(Src));
  Check('pack: опубл╕кований арх╕в повний ╕ байт-у-байт детерм╕нований',
        (PackedHash = ExpectedHash) and (not DirectoryExists(PackStage)));
  Check('NAR hash: потоковий SHA-256 зб╕га╓ться з еталонними байтами',
        NarHash(Src) = ExpectedHash);

  { Однакове дерево, створене в ╕ншому порядку, ма╓ т╕ сам╕ NAR-байти. }
  ReorderedSrc := Root + PathDelim + 'hello-reordered';
  ForceDirectories(ReorderedSrc);
  WriteFile(ReorderedSrc + PathDelim + 'README', 'прив╕т з /bazar');
  ForceDirectories(ReorderedSrc + PathDelim + 'bin');
  WriteFile(ReorderedSrc + PathDelim + 'bin' + PathDelim + 'hello', 'echo hello');
  Check('NAR: порядок створення файл╕в не вплива╓ на байти арх╕ву',
        PackToString(ReorderedSrc) = PackToString(Src));

  PackExisting := Root + PathDelim + 'keep.nar';
  WriteFile(PackExisting, 'preserve-existing-archive');
  Refused := False;
  try
    PackNarSafely(Src, PackExisting);
  except
    on ENar do
      Refused := True;
  end;
  Check('pack: наявний арх╕в не перезапису╓ться',
        Refused and (ReadFileText(PackExisting) = 'preserve-existing-archive'));

  PackOut := Root + PathDelim + 'failed.nar';
  Refused := False;
  try
    PackNarSafely(Root + PathDelim + 'missing-source', PackOut);
  except
    on ENar do
      Refused := True;
  end;
  Check('pack: хибне джерело не залиша╓ арх╕ву або staging',
        Refused and (not FileExists(PackOut)) and (not DirectoryExists(PackStage)));

  { Найдовший допустимий package basename да╓ ID р╕вно CardPackageIdMax. }
  LongName := StringOfChar('a', 63) + '-' + StringOfChar('b', 31);
  LongSource := Root + PathDelim + 'long-source';
  ForceDirectories(LongSource);
  WriteFile(LongSource + PathDelim + 'payload', 'boundary');
  LongArchive := Root + PathDelim + LongName + '.nar';
  F := TFileStream.Create(LongArchive, fmCreate);
  try
    NarPack(LongSource, F);
  finally
    F.Free;
  end;
  LongRoot := Root + PathDelim + 'long-store';
  Fresh := InstallNar(LongArchive, LongRoot, '', LongDest);
  Check('install: ID р╕вно 103 символи прийма╓ться й ма╓ сп╕льну граматику',
        Fresh and (Length(ExtractFileName(LongDest)) = CardPackageIdMax) and
        CardPackageIdValid(ExtractFileName(LongDest)) and DirectoryExists(LongDest));
  RemoveInstalled(ExtractFileName(LongDest), LongRoot);
  Check('remove: пакет гранично╖ довжини залиша╓ться видалимим', not DirectoryExists(LongDest));

  { Один зайвий байт у basename робив би ID неканон╕чним та невидалимим. }
  TooLongName := StringOfChar('a', 64) + '-' + StringOfChar('b', 31);
  TooLongSource := Root + PathDelim + 'too-long-source';
  ForceDirectories(TooLongSource);
  WriteFile(TooLongSource + PathDelim + 'payload', 'too long');
  TooLongArchive := Root + PathDelim + TooLongName + '.nar';
  F := TFileStream.Create(TooLongArchive, fmCreate);
  try
    NarPack(TooLongSource, F);
  finally
    F.Free;
  end;
  TooLongRoot := Root + PathDelim + 'too-long-store';
  TooLongDest := '';
  Refused := False;
  try
    InstallNar(TooLongArchive, TooLongRoot, '', TooLongDest);
  except
    on ENar do
      Refused := True;
  end;
  Check('install: ID понад 103 символи в╕дхиля╓ться до створення сховища',
        Refused and (not DirectoryExists(TooLongRoot)) and (TooLongDest = ''));

  Outside := Root + PathDelim + 'outside';
  ForceDirectories(Outside);
  WriteFile(Outside + PathDelim + 'keep', 'do not delete');
{$IFDEF UNIX}
  fpSymlink(PChar(Outside + PathDelim + 'keep'), PChar(Src + PathDelim + 'outside-link'));
{$ENDIF}
  F := TFileStream.Create(NarF, fmCreate);
  try
    NarPack(Src, F);
  finally
    F.Free;
  end;
  try
    BazarRoot := Root + PathDelim + 'bazar';
    ForceDirectories(BazarRoot);
    ForeignStage := BazarRoot + PathDelim + '.bazar-stage-' + IntToStr(GetProcessID);
    ForceDirectories(ForeignStage);
    WriteFile(ForeignStage + PathDelim + 'keep', 'must survive');
    Fresh := InstallNar(NarF, BazarRoot, '', Dest);
    Full := Sha256String(PackToString(Src));
    Check('install: зайнятий staging-ID не очища╓ чужий каталог',
          FileExists(ForeignStage + PathDelim + 'keep'));
    RemoveTree(ForeignStage);
    Check('install: пакет у папц╕ ╕м''я-верс╕я-7hex хеша арх╕ву',
          Fresh and (ExtractFileName(Dest) = 'hello-1.0-' + Copy(Full, 1, 7)) and
          FileExists(Dest + PathDelim + 'README') and FileExists(Dest + PathDelim + 'bin' + PathDelim + 'hello'));

    StorePackageId := ExtractFileName(Dest);
    StoreVerifySummary := '';
    StoreSignerName := '';
    StoreSignerFingerprint := '';
    StoreError := '';
    StoreVerifyOk := BazarManagerVerify(Dest, IncludeTrailingPathDelimiter(BazarRoot), '',
      StoreVerifySummary, StoreSignerName, StoreSignerFingerprint, StoreError);
    Check('verify: пакет безпосередньо у сховищ╕ проходить перев╕рку',
          StoreVerifyOk and (StoreError = ''));

    StoreError := '';
    StoreTrustOk := BazarManagerTrust(StorePackageId, BazarRoot,
      StoreSignerName, StoreSignerFingerprint, StoreError);
    Check('trust: в╕дсутн╕й receipt не вида╓ться за нед╕йсний п╕дпис',
      (not StoreTrustOk) and (StoreError = ''));

    StoreError := '';
    Check('trust: тестовий receipt записано для точного NAR-хешу',
      WritePackageTrustReceipt(BazarRoot, StorePackageId, Full,
        'bazar-selftest', StringOfChar('a', 64), StoreError));
    StoreTrustOk := BazarManagerTrust(StorePackageId, BazarRoot,
      StoreSignerName, StoreSignerFingerprint, StoreError);
    Check('trust: manager поверта╓ п╕дписанта лише для точного встановленого пакета',
      StoreTrustOk and (StoreSignerName = 'bazar-selftest') and
      (StoreSignerFingerprint = StringOfChar('a', 64)) and (StoreError = ''));

    StoreError := '';
    StoreTrustOk := BazarManagerTrust('../escape', BazarRoot,
      StoreSignerName, StoreSignerFingerprint, StoreError);
    Check('trust: ID ╕з переходом до батьк╕вського каталогу в╕дхиля╓ться',
      (not StoreTrustOk) and (StoreError <> '') and
      (StoreSignerName = '') and (StoreSignerFingerprint = ''));

    StoreError := '';
    StoreVerifyOk := BazarManagerVerify(Outside, BazarRoot, '',
      StoreVerifySummary, StoreSignerName, StoreSignerFingerprint, StoreError);
    Check('verify: зовн╕шн╕й каталог поза коренем Bazar в╕дхиля╓ться',
          (not StoreVerifyOk) and (Pos('доч╕рн╕м каталогом', StoreError) > 0));

{$IFDEF UNIX}
    StoreTrustLinkId := 'trust-link-1.0-' + Copy(Full, 1, 7);
    if fpSymlink(PChar(Dest),
      PChar(BazarRoot + PathDelim + StoreTrustLinkId)) <> 0 then
      raise ENar.Create('не вдалося створити symlink каталогу пакета для trust self-test');
    StoreError := '';
    StoreTrustOk := BazarManagerTrust(StoreTrustLinkId, BazarRoot,
      StoreSignerName, StoreSignerFingerprint, StoreError);
    Check('trust: symlink каталогу пакета в╕дхиля╓ться',
      (not StoreTrustOk) and
      (Pos('символьне посилання', StoreError) > 0) and
      (StoreSignerName = '') and (StoreSignerFingerprint = ''));
    if fpUnlink(PChar(BazarRoot + PathDelim + StoreTrustLinkId)) <> 0 then
      raise ENar.Create('не вдалося прибрати symlink каталогу пакета п╕сля trust self-test');

    StoreRootLink := Root + PathDelim + 'bazar-root-link';
    if fpSymlink(PChar(BazarRoot), PChar(StoreRootLink)) <> 0 then
      raise ENar.Create('не вдалося створити symlink кореня Bazar для self-test');

    StoreListTruncated := False;
    StoreError := '';
    Refused := not BazarManagerList(IncludeTrailingPathDelimiter(StoreRootLink),
      StorePackages, StoreListTruncated, StoreError);
    Check('list API: symlink-кор╕нь з к╕нцевим розд╕льником в╕дхиля╓ться',
          Refused and (Pos('символьним посиланням', StoreError) > 0));

    StoreError := '';
    StoreTrustOk := BazarManagerTrust(StorePackageId,
      IncludeTrailingPathDelimiter(StoreRootLink), StoreSignerName,
      StoreSignerFingerprint, StoreError);
    Check('trust: symlink-кор╕нь в╕дхиля╓ться перед читанням receipt',
      (not StoreTrustOk) and
      (Pos('символьним посиланням', StoreError) > 0));

    Refused := False;
    try
      ListBazar(IncludeTrailingPathDelimiter(StoreRootLink), False);
    except
      on ENar do
        Refused := True;
    end;
    Check('list CLI: symlink-кор╕нь з к╕нцевим розд╕льником в╕дхиля╓ться', Refused);

    RejectedRoot := '';
    Refused := False;
    try
      InstallNar(NarF, IncludeTrailingPathDelimiter(StoreRootLink), '', RejectedRoot);
    except
      on ENar do
        Refused := True;
    end;
    Check('install: symlink-кор╕нь в╕дхиля╓ться до публ╕кац╕╖ пакета',
          Refused and (RejectedRoot = '') and DirectoryExists(Dest));

    StoreError := '';
    Refused := False;
    try
      RemoveInstalled(StorePackageId, IncludeTrailingPathDelimiter(StoreRootLink));
    except
      on ENar do
        Refused := True;
    end;
    Check('remove: symlink-кор╕нь з к╕нцевим розд╕льником не видаля╓ пакет',
          Refused and DirectoryExists(Dest));
    if fpUnlink(PChar(StoreRootLink)) <> 0 then
      raise ENar.Create('не вдалося прибрати symlink кореня Bazar п╕сля self-test');

    { A symlink in an ancestor component must be rejected even when the
      final store directory itself is a real directory. }
    StoreParentLink := Root + PathDelim + 'bazar-parent-link';
    if fpSymlink(PChar(Root), PChar(StoreParentLink)) <> 0 then
      raise ENar.Create('не вдалося створити symlink батьк╕вського каталогу для self-test');
    StoreAlias := StoreParentLink + PathDelim + 'bazar';

    StoreListTruncated := False;
    StoreError := '';
    Refused := not BazarManagerList(StoreAlias, StorePackages,
      StoreListTruncated, StoreError);
    Check('list API: symlink батьк╕вського каталогу в╕дхиля╓ться',
      Refused and (Pos('символьним посиланням', StoreError) > 0));

    Refused := False;
    try
      ListBazar(StoreAlias, False);
    except
      on ENar do
        Refused := True;
    end;
    Check('list CLI: symlink батьк╕вського каталогу в╕дхиля╓ться', Refused);

    RejectedRoot := '';
    Refused := False;
    try
      InstallNar(NarF, StoreAlias, '', RejectedRoot);
    except
      on ENar do
        Refused := True;
    end;
    Check('install: symlink батьк╕вського каталогу в╕дхиля╓ться без публ╕кац╕╖',
      Refused and (RejectedRoot = '') and DirectoryExists(Dest));

    StoreError := '';
    StoreVerifyOk := BazarManagerVerify(
      IncludeTrailingPathDelimiter(StoreAlias) + StorePackageId,
      StoreAlias, '', StoreVerifySummary, StoreSignerName,
      StoreSignerFingerprint, StoreError);
    Check('verify: symlink батьк╕вського каталогу в╕дхиля╓ться',
      (not StoreVerifyOk) and
      (Pos('символьним посиланням', StoreError) > 0));

    StoreError := '';
    StoreTrustOk := BazarManagerTrust(StorePackageId, StoreAlias,
      StoreSignerName, StoreSignerFingerprint, StoreError);
    Check('trust: symlink батьк╕вського каталогу в╕дхиля╓ться перед читанням receipt',
      (not StoreTrustOk) and
      (Pos('символьним посиланням', StoreError) > 0));

    Refused := False;
    try
      RemoveInstalled(StorePackageId, StoreAlias);
    except
      on ENar do
        Refused := True;
    end;
    Check('remove: symlink батьк╕вського каталогу не видаля╓ пакет',
      Refused and DirectoryExists(Dest));
    if fpUnlink(PChar(StoreParentLink)) <> 0 then
      raise ENar.Create('не вдалося прибрати symlink батьк╕вського каталогу п╕сля self-test');
{$ENDIF}

    Check('install: повторне встановлення н╕чого не м╕ня╓',
          (not InstallNar(NarF, Root + PathDelim + 'bazar', Copy(Full, 1, 12), Dest2)) and (Dest2 = Dest));
    Refused := False;
    try
      RequirePackageMatchesArchive(Dest, NarF);
    except
      on ENar do
        Refused := True;
    end;
    Check('check --archive: повний SHA-256 зб╕га╓ться з ориг╕нальним NAR', not Refused);

{$IFDEF UNIX}
    { FIFO на вход╕ check/unpack треба в╕дхилити до TFileStream.Create. }
    FifoPath := Root + PathDelim + 'archive-input.pipe';
    if fpMkFifo(PChar(FifoPath), &600) <> 0 then
      raise ENar.Create('не вдалося створити FIFO арх╕ву для self-test');

    Refused := False;
    try
      RequirePackageMatchesArchive(Dest, FifoPath);
    except
      on ENar do
        Refused := True;
    end;
    Check('check --archive: FIFO в╕дхиля╓ться до в╕дкриття', Refused);

    Refused := False;
    try
      RequireRegularInputFile(FifoPath, 'арх╕в для unpack');
    except
      on ENar do
        Refused := True;
    end;
    Check('unpack: FIFO в╕дхиля╓ться до в╕дкриття', Refused);
    if fpUnlink(PChar(FifoPath)) <> 0 then
      raise ENar.Create('не вдалося прибрати FIFO арх╕ву п╕сля self-test');
{$ENDIF}

    WriteFile(Dest + PathDelim + 'README', 'modified after installation');
    Refused := False;
    try
      RequirePackageMatchesArchive(Dest, NarF);
    except
      on ENar do
        Refused := True;
    end;
    Check('check --archive: повний SHA-256 виявля╓ зм╕нений вм╕ст', Refused);
    Refused := False;
    try
      InstallNar(NarF, Root + PathDelim + 'bazar', '', Dest2);
    except
      on ENar do
        Refused := True;
    end;
    Check('install: зм╕нений каталог не прийма╓ться як той самий пакет', Refused);
    WriteFile(Dest + PathDelim + 'README', 'прив╕т з /bazar');

    Check('install: власний staging-каталог прибрано п╕сля встановлення',
          not DirectoryExists(BazarRoot + PathDelim + '.bazar-stage-' + IntToStr(GetProcessID) + '-1'));

    Refused := False;
    try
      InstallNar(NarF, Root + PathDelim + 'bazar2', 'deadbeef', Dest2);
    except
      on ENar do
        Refused := True;
    end;
    Check('install: чужий --hash в╕дхиля╓ться до розпакування, сховище не створю╓ться',
          Refused and (not DirectoryExists(Root + PathDelim + 'bazar2')));

    WriteFile(Root + PathDelim + 'broken.nar', Copy(PackToString(Src), 1, 100));
    Refused := False;
    try
      InstallNar(Root + PathDelim + 'broken.nar', Root + PathDelim + 'bazar3', '', Dest2);
    except
      on ENar do
        Refused := True;
    end;
    Check('install: пошкоджений арх╕в в╕дхиля╓ться й не лиша╓ нап╕врозпакованого',
          Refused and (not DirectoryExists(Dest2)));

    { unpack публ╕ку╓ т╕льки повний каталог ╕ прибира╓ stage п╕сля помилки. }
    AtomicOut := Root + PathDelim + 'atomic-unpack';
    F := TFileStream.Create(NarF, fmOpenRead or fmShareDenyWrite);
    try
      UnpackNarSafely(F, AtomicOut);
    finally
      F.Free;
    end;
    Check('unpack: повний каталог з''явився лише п╕сля усп╕шно╖ розпаковки',
          DirectoryExists(AtomicOut) and
          FileExists(AtomicOut + PathDelim + 'README') and
          FileExists(AtomicOut + PathDelim + 'bin' + PathDelim + 'hello'));
    RemoveTree(AtomicOut);

    AtomicOut := Root + PathDelim + 'atomic-broken';
    AtomicStage := Root + PathDelim + '.bazar-unpack-' + IntToStr(GetProcessID);
    F := TFileStream.Create(Root + PathDelim + 'broken.nar', fmOpenRead or fmShareDenyWrite);
    Refused := False;
    try
      try
        UnpackNarSafely(F, AtomicOut);
      except
        on ENar do
          Refused := True;
      end;
    finally
      F.Free;
    end;
    Check('unpack: пошкоджений NAR не лиша╓ часткового каталогу або stage',
          Refused and (not DirectoryExists(AtomicOut)) and
          (not FileExists(AtomicOut)) and (not DirectoryExists(AtomicStage)));

    { Некоректна symlink-ц╕ль мусить пройти через той самий атомарний cleanup. }
    NulTarget := Str8(Magic) + Str8('(') + Str8('type') + Str8('directory') +
      Str8('entry') + Str8('(') + Str8('name') + Str8('link') + Str8('node') +
      Str8('(') + Str8('type') + Str8('symlink') + Str8('target') +
      Str8('safe' + #0 + 'evil') + Str8(')') + Str8(')') + Str8(')') + Str8(')');
    WriteFile(Root + PathDelim + 'nul-target.nar', NulTarget);
    AtomicOut := Root + PathDelim + 'atomic-nul';
    AtomicStage := Root + PathDelim + '.bazar-unpack-' + IntToStr(GetProcessID);
    F := TFileStream.Create(Root + PathDelim + 'nul-target.nar', fmOpenRead or fmShareDenyWrite);
    Refused := False;
    try
      try
        UnpackNarSafely(F, AtomicOut);
      except
        on ENar do
          Refused := True;
      end;
    finally
      F.Free;
    end;
    Check('unpack: NUL у symlink в╕дхиля╓ться без залишку каталогу або stage',
          Refused and (not DirectoryExists(AtomicOut)) and
          (not FileExists(AtomicOut)) and (not DirectoryExists(AtomicStage)));

{$IFDEF UNIX}
    { NarUnpack must not resolve a symlink in the destination's parent path. }
    AtomicStage := Root + PathDelim + 'unpack-parent-link';
    if fpSymlink(PChar(Root), PChar(AtomicStage)) <> 0 then
      raise ENar.Create('не вдалося створити symlink батьк╕вського каталогу для self-test');
    AtomicOut := AtomicStage + PathDelim + 'escaped-output';
    F := TFileStream.Create(NarF, fmOpenRead or fmShareDenyWrite);
    Refused := False;
    try
      try
        NarUnpack(F, AtomicOut);
      except
        on ENar do
          Refused := True;
      end;
    finally
      F.Free;
    end;
    Check('unpack: symlink у батьк╕вському шляху в╕дхиля╓ться', Refused and
      (not DirectoryExists(Root + PathDelim + 'escaped-output')) and
      (not FileExists(Root + PathDelim + 'escaped-output')));
    if fpUnlink(PChar(AtomicStage)) <> 0 then
      raise ENar.Create('не вдалося прибрати symlink батьк╕вського каталогу п╕сля self-test');
{$ENDIF}

    F := TFileStream.Create(NarF, fmOpenRead or fmShareDenyWrite);
    try
      Refused := False;
      try
        UnpackNarSafely(F, Outside);
      except
        on ENar do
          Refused := True;
      end;
    finally
      F.Free;
    end;
    Check('unpack: наявне призначення не перезапису╓ться',
          Refused and FileExists(Outside + PathDelim + 'keep'));

    Refused := False;
    try
      InstallNar(Root + PathDelim + '..bad.nar', Root + PathDelim + 'bazar4', '', Dest2);
    except
      on ENar do
        Refused := True;
    end;
    Check('install: ╕м''я пакета з крапки на початку в╕дхиля╓ться', Refused);

    { картка пакета: правила системи при встановленн╕ }
    Src := Root + PathDelim + 'card-1.0';
    ForceDirectories(Src);
    WriteFile(Src + PathDelim + 'package.card',
      'card=1' + #10 + 'id=card' + #10 + 'version=1.0' + #10 + 'title=Картка' + #10 +
      'licence=LicenseRef-VOLNOSTI' + #10 + 'system=0.1' + #10 + 'icon=icon.txt' + #10);
    NarF := Root + PathDelim + 'card-1.0.nar';
    F := TFileStream.Create(NarF, fmCreate);
    try
      NarPack(Src, F);
    finally
      F.Free;
    end;
    Refused := False;
    try
      InstallNar(NarF, Root + PathDelim + 'bazar5', '', Dest2);
    except
      on ENar do
        Refused := True;
    end;
    Check('install: картка без файла значка в╕дхиля╓ться й не лиша╓ пакета',
          Refused and (not DirectoryExists(Dest2)));

    WriteFile(Src + PathDelim + 'icon.txt', StringOfChar('.', 32) + #10);   { один рядок зам╕сть 32 }
    F := TFileStream.Create(NarF, fmCreate);
    try
      NarPack(Src, F);
    finally
      F.Free;
    end;
    Refused := False;
    try
      InstallNar(NarF, Root + PathDelim + 'bazar5', '', Dest2);
    except
      on ENar do
        Refused := True;
    end;
    Check('install: значок не 32x32 в╕дхиля╓ться', Refused and (not DirectoryExists(Dest2)));

    WriteFile(Src + PathDelim + 'icon.txt', StringOfChar('.', 32) + #10 + StringOfChar('#', 32) + #10);
    Check('check: картка бачить значок з двома рядками як помилку',
          not CardIconParse(StringOfChar('.', 32) + #10 + StringOfChar('#', 32) + #10, Icon, Heading));
    Heading := '';
    for Row := 1 to 32 do
      Heading := Heading + StringOfChar('.', 32) + #10;
    WriteFile(Src + PathDelim + 'icon.txt', Heading);
    F := TFileStream.Create(NarF, fmCreate);
    try
      NarPack(Src, F);
    finally
      F.Free;
    end;
    Check('install: пакет з д╕йсною карткою й значком ставиться',
          InstallNar(NarF, Root + PathDelim + 'bazar5', '', Dest2) and
          FileExists(Dest2 + PathDelim + 'package.card'));
    Check('check: д╕йсна картка да╓ заголовок "Картка 1.0"',
          CheckCard(Dest2, Heading) and (Heading = 'Картка 1.0'));

    { Метадан╕ не повинн╕ виводити читача за меж╕ пакета через symlink. }
    Heading := '';
    for Row := 1 to CardIconSize do
      Heading := Heading + StringOfChar('.', CardIconSize) + #10;
{$IFDEF UNIX}
    Src := Root + PathDelim + 'card-link-1.0';
    ForceDirectories(Src);
    WriteFile(Src + PathDelim + 'icon.txt', Heading);
    WriteFile(Outside + PathDelim + 'card-link.card',
      'card=1' + #10 + 'id=card-link' + #10 + 'version=1.0' + #10 + 'title=Картка' + #10 +
      'licence=LicenseRef-VOLNOSTI' + #10 + 'system=0.1' + #10 + 'icon=icon.txt' + #10);
    if fpSymlink(PChar(Outside + PathDelim + 'card-link.card'),
                 PChar(Src + PathDelim + 'package.card')) <> 0 then
      raise ENar.Create('не вдалося створити symlink package.card у самотест╕');
    NarF := Root + PathDelim + 'card-link-1.0.nar';
    F := TFileStream.Create(NarF, fmCreate);
    try
      NarPack(Src, F);
    finally
      F.Free;
    end;
    Refused := False;
    try
      InstallNar(NarF, Root + PathDelim + 'bazar5', '', Dest2);
    except
      on ENar do
        Refused := True;
    end;
    Check('install: symlink package.card поза пакетом в╕дхиля╓ться',
          Refused and (not DirectoryExists(Dest2)));

    Src := Root + PathDelim + 'icon-link-1.0';
    ForceDirectories(Src);
    WriteFile(Src + PathDelim + 'package.card',
      'card=1' + #10 + 'id=icon-link' + #10 + 'version=1.0' + #10 + 'title=Картка' + #10 +
      'licence=LicenseRef-VOLNOSTI' + #10 + 'system=0.1' + #10 + 'icon=icon.txt' + #10);
    WriteFile(Outside + PathDelim + 'outside-icon.txt', Heading);
    if fpSymlink(PChar(Outside + PathDelim + 'outside-icon.txt'),
                 PChar(Src + PathDelim + 'icon.txt')) <> 0 then
      raise ENar.Create('не вдалося створити symlink значка у самотест╕');
    NarF := Root + PathDelim + 'icon-link-1.0.nar';
    F := TFileStream.Create(NarF, fmCreate);
    try
      NarPack(Src, F);
    finally
      F.Free;
    end;
    Refused := False;
    try
      InstallNar(NarF, Root + PathDelim + 'bazar5', '', Dest2);
    except
      on ENar do
        Refused := True;
    end;
    Check('install: symlink значка поза пакетом в╕дхиля╓ться',
          Refused and (not DirectoryExists(Dest2)));

    Src := Root + PathDelim + 'run-link-1.0';
    ForceDirectories(Src);
    WriteFile(Src + PathDelim + 'package.card',
      'card=1' + #10 + 'id=run-link' + #10 + 'version=1.0' + #10 + 'title=Картка' + #10 +
      'licence=LicenseRef-VOLNOSTI' + #10 + 'system=0.1' + #10 +
      'icon=icon.txt' + #10 + 'run=program.wasm' + #10);
    WriteFile(Src + PathDelim + 'icon.txt', Heading);
    WriteFile(Outside + PathDelim + 'outside-program.wasm', 'not executable in this test');
    if fpSymlink(PChar(Outside + PathDelim + 'outside-program.wasm'),
                 PChar(Src + PathDelim + 'program.wasm')) <> 0 then
      raise ENar.Create('не вдалося створити symlink WASM у самотест╕');
    NarF := Root + PathDelim + 'run-link-1.0.nar';
    F := TFileStream.Create(NarF, fmCreate);
    try
      NarPack(Src, F);
    finally
      F.Free;
    end;
    Refused := False;
    try
      InstallNar(NarF, Root + PathDelim + 'bazar5', '', Dest2);
    except
      on ENar do
        Refused := True;
    end;
    Check('install: symlink WASM-модуля поза пакетом в╕дхиля╓ться',
          Refused and (not DirectoryExists(Dest2)));
{$ENDIF}

    { Не чита╓мо метадан╕ необмеженого розм╕ру в пам'ять. }
    Src := Root + PathDelim + 'large-card';
    ForceDirectories(Src);
    WriteFile(Src + PathDelim + 'package.card',
      'card=1' + #10 + '#' + StringOfChar('x', MaxPackageMetadataBytes + 1) + #10);
    Refused := False;
    try
      CheckCard(Src, Heading);
    except
      on ENar do
        Refused := True;
    end;
    Check('check: метадан╕ понад 1 MiB в╕дхиляються до читання', Refused);

{$IFDEF UNIX}
    Check('remove: тестовий пакет справд╕ м╕стить символьне посилання',
          IsLink(Dest + PathDelim + 'outside-link'));
{$ENDIF}
    { Видаля╓мо лише пакет за його точним ╕м'ям-хешем. }
    RemoveInstalled(ExtractFileName(Dest), BazarRoot);
    Check('remove: каталог пакета видалено, кор╕нь сховища збережено',
          (not DirectoryExists(Dest)) and DirectoryExists(BazarRoot));
{$IFDEF UNIX}
    Check('remove: символьне посилання видалено без видалення його зовн╕шньо╖ ц╕л╕',
          (not FileExists(Dest + PathDelim + 'outside-link')) and
          FileExists(Outside + PathDelim + 'keep'));
{$ENDIF}
    Refused := False;
    try
      RemoveInstalled('../outside', BazarRoot);
    except
      on ENar do
        Refused := True;
    end;
    Check('remove: шлях traversal в╕дхиля╓ться', Refused and FileExists(Outside + PathDelim + 'keep'));

    Refused := False;
    try
      RemoveInstalled('hello-0123456', BazarRoot);
    except
      on ENar do
        Refused := True;
    end;
    Check('remove: ID без сегмента верс╕╖ в╕дхиля╓ться', Refused);

    Refused := False;
    try
      RemoveInstalled('hello-1.0-fffffff', BazarRoot);
    except
      on ENar do
        Refused := True;
    end;
    Check('remove: невстановлений ID в╕дхиля╓ться', Refused and DirectoryExists(BazarRoot));
  finally
    RemoveTree(Root);
  end;
end;

procedure NarInfoSelfTest;
var
  Root, SourceDir, Archive, InfoPath, Hash, NixHash, InfoText, BadInfo: string;
  InstallRoot, TrustedRoot, Dest, ErrorText, SignerKeyName, FifoPath: string;
  F: TFileStream;
  ArchiveSize: QWord;
  Refused: Boolean;
begin
  Root := IncludeTrailingPathDelimiter(GetTempDir) + 'bazar-signature-install-' + IntToStr(GetProcessID);
  RemoveTree(Root);
  SourceDir := Root + PathDelim + 'payload';
  ForceDirectories(SourceDir);
  WriteFile(SourceDir + PathDelim + 'hello.txt', 'signature gate self-test' + #10);

  Archive := Root + PathDelim + 'signature-gate-1.0.nar';
  F := TFileStream.Create(Archive, fmCreate);
  try
    NarPack(SourceDir, F);
  finally
    F.Free;
  end;

  F := TFileStream.Create(Archive, fmOpenRead or fmShareDenyWrite);
  try
    Hash := Sha256Stream(F);
    ArchiveSize := QWord(F.Size);
  finally
    F.Free;
  end;

  NixHash := NarInfoHashNixBase32(Hash);
  if NixHash = '' then
    raise ENar.Create('не вдалося кодувати NAR SHA-256 у Nix32');

  InfoText :=
    'StorePath: /gnu/store/00000000000000000000000000000000-signature-gate-1.0' + #10 +
    'URL: nar/' + NixHash + '.nar' + #10 +
    'Compression: none' + #10 +
    'NarHash: sha256:' + NixHash + #10 +
    'NarSize: ' + UIntToStr(ArchiveSize) + #10 +
    'References: ' + #10;
  InfoPath := Root + PathDelim + 'signature-gate.narinfo';
  WriteFile(InfoPath, InfoText);

  { Known-answer vector decoded from the published GNU Guix narinfo for re2c-4.2. }
  Check('narinfo: Nix32 hash ╕з реального Guix narinfo коду╓ться точно',
    NarInfoHashNixBase32('40cb870afc170adee79fb535cfcc1270ee03a9e0cbdfa576f2e1e6039c163290') =
      '141j2sf07rp1y9vabpybw2lh7vkh2b6cyddmkzkxw2hpzh58gjs0');

  Check('signature gate: коректний NarHash/NarSize прийма╓ться',
    NarInfoMatches(InfoText, Hash, ArchiveSize, ErrorText));
{$IFDEF UNIX}
  { The standalone file API must reject FIFO before opening it. }
  FifoPath := Root + PathDelim + 'fifo.narinfo';
  if fpMkFifo(PChar(FifoPath), &600) <> 0 then
    raise ENar.Create('не вдалося створити FIFO narinfo для самотесту');
  Check('narinfo API: FIFO в╕дхиля╓ться до в╕дкриття',
    not VerifyNarInfoFile(FifoPath, Hash, ArchiveSize, ErrorText));
  fpUnlink(PChar(FifoPath));
{$ENDIF}

  InstallRoot := Root + PathDelim + 'install-good';
  Check('install: unsigned narinfo дозволений лише коли Signature не вимага╓ться',
    InstallNarWithTrust(Archive, InstallRoot, '', Dest, InfoPath, '', False,
      SignerKeyName) and DirectoryExists(Dest));

  BadInfo := StringReplace(InfoText, 'NarHash: sha256:' + NixHash,
    'NarHash: sha256:' + Copy(NixHash, 2, Length(NixHash)) + '0', []);
  WriteFile(InfoPath, BadInfo);
  Refused := False;
  try
    InstallNarWithTrust(Archive, Root + PathDelim + 'install-bad-hash',
      '', Dest, InfoPath, '', False, SignerKeyName);
  except
    on ENar do
      Refused := True;
  end;
  Check('install: п╕дм╕на NarHash блоку╓ публ╕кац╕ю до staging',
    Refused and not DirectoryExists(Root + PathDelim + 'install-bad-hash'));

  BadInfo := StringReplace(InfoText, 'NarSize: ' + UIntToStr(ArchiveSize),
    'NarSize: ' + UIntToStr(ArchiveSize + 1), []);
  WriteFile(InfoPath, BadInfo);
  Refused := False;
  try
    InstallNarWithTrust(Archive, Root + PathDelim + 'install-bad-size',
      '', Dest, InfoPath, '', False, SignerKeyName);
  except
    on ENar do
      Refused := True;
  end;
  Check('install: п╕дм╕на NarSize блоку╓ публ╕кац╕ю до staging',
    Refused and not DirectoryExists(Root + PathDelim + 'install-bad-size'));

  TrustedRoot := Root + PathDelim + 'trusted-keys';
  if not CreateDir(TrustedRoot) then
    raise ENar.Create('не вдалося створити тестовий каталог дов╕ри');

  WriteFile(InfoPath, InfoText);
  Refused := False;
  try
    InstallNarWithTrust(Archive, Root + PathDelim + 'install-signature-required',
      '', Dest, InfoPath, TrustedRoot, True, SignerKeyName);
  except
    on ENar do
      Refused := True;
  end;
  Check('install: --require-signature в╕дхиля╓ narinfo без Signature',
    Refused and not DirectoryExists(Root + PathDelim + 'install-signature-required'));

  WriteFile(InfoPath, InfoText + 'Signature: 1;untrusted;AA==' + #10);
  Refused := False;
  try
    InstallNarWithTrust(Archive, Root + PathDelim + 'install-untrusted-signature',
      '', Dest, InfoPath, '', False, SignerKeyName);
  except
    on ENar do
      Refused := True;
  end;
  Check('install: Signature не ╕гнору╓ться без каталогу дов╕рених ключ╕в',
    Refused and not DirectoryExists(Root + PathDelim + 'install-untrusted-signature'));

  Refused := False;
  try
    InstallNarWithTrust(Archive, Root + PathDelim + 'install-invalid-signature',
      '', Dest, InfoPath, TrustedRoot, False, SignerKeyName);
  except
    on ENar do
      Refused := True;
  end;
  Check('install: некоректний Signature блоку╓ публ╕кац╕ю до staging',
    Refused and not DirectoryExists(Root + PathDelim + 'install-invalid-signature'));

  RemoveTree(Root);
end;

procedure RunNarInfoSelfTest;
begin
  Failed := 0;
  NarInfoSelfTest;
  if Failed = 0 then
    WriteLn('ус╕ перев╕рки narinfo/Signature пройдено')
  else
  begin
    WriteLn('не пройдено: ', Failed);
    Halt(1);
  end;
end;

procedure HardwareVariantSelfTest;
var
  Root, Variants, OnlyV4, Ambiguous, V1Source, V3Source, V4Source: string;
  AmbiguousV3Source, AmbiguousV1ASource, AmbiguousV1BSource: string;
  V1File, V3File, V4File, V1Hash, V3Hash, SelectedFile, SelectedHash: string;
  AmbiguousV3File, AmbiguousV1AFile, AmbiguousV1BFile: string;
  Dest, Reason, CardText, Err, SignerKeyName, Heading, StoreV4: string;
  SelectedNarInfo, BadNarInfoStore, MissingSignatureStore, TrustedRoot, RejectedDest: string;
  FalsePositiveSignatureStore: string;
  AppSource, AppArchive, AppDest, Store, DependencyId: string;
  AppIconText, Missing, Cycle, DependencyProblem: string;
  SelectedLevel: Byte;
  Card: TCard;
  F: TFileStream;
  Fresh, HasCard, Refused: Boolean;
  J: Integer;

  procedure CheckWithReason(const Name: string; Ok: Boolean; const Detail: string);
  begin
    Check(Name, Ok);
    if (not Ok) and (Detail <> '') then
      WriteLn('      ', Detail);
  end;

  procedure BuildVariant(const LevelName, SourceDir, ArchiveFile: string);
  var
    Text, IconText: string;
    G: TFileStream;
    J: Integer;
  begin
    ForceDirectories(SourceDir);
    Text := 'card=2' + #10 +
      'id=hello' + #10 +
      'version=1.0' + #10 +
      'title=Hello' + #10 +
      'licence=LicenseRef-VOLNOSTI' + #10 +
      'system=1' + #10 +
      'icon=icon.txt' + #10 +
      'hw=' + LevelName + #10;
    IconText := '';
    for J := 1 to CardIconSize do
      IconText := IconText + StringOfChar('.', CardIconSize) + #10;
    WriteFile(IncludeTrailingPathDelimiter(SourceDir) + 'package.card', Text);
    WriteFile(IncludeTrailingPathDelimiter(SourceDir) + 'icon.txt', IconText);
    { В╕дм╕нний payload потр╕бен, щоб самотест м╕г створити два р╕зн╕
      арх╕ви одного hw-класу з однаковою назвою/верс╕╓ю пакета. }
    WriteFile(IncludeTrailingPathDelimiter(SourceDir) + 'variant.txt',
      ExtractFileName(ArchiveFile));
    G := TFileStream.Create(ArchiveFile, fmCreate);
    try
      NarPack(SourceDir, G);
    finally
      G.Free;
    end;
  end;

  procedure WriteVariantNarInfo(const ArchiveFile, ArchiveHash, InfoPath: string);
  var
    G: TFileStream;
    ArchiveSize: Int64;
  begin
    G := TFileStream.Create(ArchiveFile, fmOpenRead or fmShareDenyWrite);
    try
      ArchiveSize := G.Size;
    finally
      G.Free;
    end;
    WriteFile(InfoPath,
      'NarHash: sha256:' + NarInfoHashNixBase32(ArchiveHash) + #10 +
      'NarSize: ' + IntToStr(ArchiveSize) + #10);
  end;

begin
  Root := IncludeTrailingPathDelimiter(GetTempDir) + 'bazar-hw-variants-' + IntToStr(GetProcessID);
  RemoveTree(Root);
  Variants := Root + PathDelim + 'variants';
  OnlyV4 := Root + PathDelim + 'only-v4';
  Ambiguous := Root + PathDelim + 'ambiguous-variants';
  V1Source := Root + PathDelim + 'source-v1';
  V3Source := Root + PathDelim + 'source-v3';
  V4Source := Root + PathDelim + 'source-v4';
  AmbiguousV3Source := Root + PathDelim + 'ambiguous-source-v3';
  AmbiguousV1ASource := Root + PathDelim + 'ambiguous-source-v1-a';
  AmbiguousV1BSource := Root + PathDelim + 'ambiguous-source-v1-b';
  ForceDirectories(Variants);
  ForceDirectories(OnlyV4);
  ForceDirectories(Ambiguous);
  try
    V1File := Variants + PathDelim + 'candidate-v1.nar';
    V3File := Variants + PathDelim + 'candidate-v3.nar';
    V4File := OnlyV4 + PathDelim + 'candidate-v4.nar';
    BuildVariant('v1', V1Source, V1File);
    BuildVariant('v3', V3Source, V3File);
    BuildVariant('v4', V4Source, V4File);

    { Кращий v3 сто╖ть першим; два р╕зн╕ v1 нижч╕ за нього.
      Конфл╕кт v1 все одно ма╓ бути виявлений, незалежно в╕д порядку обходу. }
    AmbiguousV3File := Ambiguous + PathDelim + 'a-v3.nar';
    AmbiguousV1AFile := Ambiguous + PathDelim + 'z-v1-a.nar';
    AmbiguousV1BFile := Ambiguous + PathDelim + 'z-v1-b.nar';
    BuildVariant('v3', AmbiguousV3Source, AmbiguousV3File);
    BuildVariant('v1', AmbiguousV1ASource, AmbiguousV1AFile);
    BuildVariant('v1', AmbiguousV1BSource, AmbiguousV1BFile);

    InspectNarCandidate(V1File, Card, HasCard, V1Hash);
    InspectNarCandidate(V3File, Card, HasCard, V3Hash);
    Check('NAR-хеш зм╕ню╓ться разом з апаратним класом', V1Hash <> V3Hash);

    CheckWithReason('CPU v2 вибира╓ v1 серед v1/v3',
      SelectBestVariant(Variants, 'hello-1.0', 2,
        SelectedFile, SelectedHash, SelectedLevel, Reason) and
      (ExtractFileName(SelectedFile) = 'candidate-v1.nar') and
      (SelectedLevel = 1), Reason);
    CheckWithReason('CPU v3 вибира╓ v3 серед v1/v3',
      SelectBestVariant(Variants, 'hello-1.0', 3,
        SelectedFile, SelectedHash, SelectedLevel, Reason) and
      (ExtractFileName(SelectedFile) = 'candidate-v3.nar') and
      (SelectedLevel = 3), Reason);
    CheckWithReason('CPU v4 вибира╓ найкращий наявний v3, а не шука╓ v4',
      SelectBestVariant(Variants, 'hello-1.0', 4,
        SelectedFile, SelectedHash, SelectedLevel, Reason) and
      (ExtractFileName(SelectedFile) = 'candidate-v3.nar') and
      (SelectedLevel = 3), Reason);
    { Ambiguity is a deliberate ENar rejection; capture it as a passing assertion. }
    Refused := False;
    try
      SelectBestVariant(Ambiguous, 'hello-1.0', 3,
        SelectedFile, SelectedHash, SelectedLevel, Reason);
    except
      on E: ENar do
      begin
        Refused := True;
        Reason := E.Message;
      end;
    end;
    CheckWithReason('р╕зн╕ нижч╕ вар╕анти одного hw-класу теж в╕дхиляються',
      Refused and (Pos('неоднозначн╕ вар╕анти', Reason) > 0), Reason);
    Check('лише v4 на CPU v3 в╕дхиля╓ться з конкретною причиною',
      (not SelectBestVariant(OnlyV4, 'hello-1.0', 3,
        SelectedFile, SelectedHash, SelectedLevel, Reason)) and
      (Pos('x86-64-v4', Reason) > 0));
    StoreV4 := Root + PathDelim + 'store-v3';
    Refused := False;
    try
      InstallNarWithHardware(V4File, StoreV4, '', Dest, '', '', False,
        SignerKeyName, 3, 'hello-1.0');
    except
      on ENar do
        Refused := True;
    end;
    Check('install не публ╕ку╓ v4 на CPU v3',
      Refused and not DirectoryExists(StoreV4));

    if SelectBestVariant(Variants, 'hello-1.0', 3,
      SelectedFile, SelectedHash, SelectedLevel, Reason) then
    begin
      { Metadata for a variant is bound to the selected NAR basename, not
        to the package stem or another CPU level. }
      SelectedNarInfo := ChangeFileExt(SelectedFile, '.narinfo');
      WriteVariantNarInfo(SelectedFile, SelectedHash, SelectedNarInfo);
      Fresh := InstallNarWithHardware(SelectedFile, Root + PathDelim + 'store',
        SelectedHash, Dest, SelectedNarInfo, '', False, SignerKeyName, 3, 'hello-1.0');
      Check('install прийма╓ sidecar narinfo ╕з точними hash ╕ size',
        Fresh and DirectoryExists(Dest) and
        (ExtractFileName(Dest) = 'hello-1.0-' + Copy(SelectedHash, 1, HashChars)));

      { A sidecar for the wrong archive must stop publication before staging. }
      BadNarInfoStore := Root + PathDelim + 'store-bad-narinfo';
      WriteVariantNarInfo(SelectedFile, V1Hash, SelectedNarInfo);
      Refused := False;
      try
        InstallNarWithHardware(SelectedFile, BadNarInfoStore, SelectedHash,
          RejectedDest, SelectedNarInfo, '', False, SignerKeyName, 3, 'hello-1.0');
      except
        on ENar do
          Refused := True;
      end;
      Check('install в╕дхиля╓ narinfo в╕д ╕ншого апаратного вар╕анта',
        Refused and not DirectoryExists(BadNarInfoStore));

      { A field value containing "Signature:" is not a Signature field. }
      FalsePositiveSignatureStore := Root + PathDelim + 'store-false-signature-substring';
      WriteVariantNarInfo(SelectedFile, SelectedHash, SelectedNarInfo);
      WriteFile(SelectedNarInfo, ReadFileText(SelectedNarInfo) +
        'URL: nar/Signature: fake' + #10);
      Fresh := InstallNarWithHardware(SelectedFile, FalsePositiveSignatureStore,
        SelectedHash, RejectedDest, SelectedNarInfo, '', False,
        SignerKeyName, 3, 'hello-1.0');
      Check('install не вважа╓ Signature: усередин╕ URL полем п╕дпису',
        Fresh and DirectoryExists(RejectedDest) and (SignerKeyName = ''));

      { Missing or unsigned sidecars may never bypass --require-signature. }
      TrustedRoot := Root + PathDelim + 'trusted-keys';
      ForceDirectories(TrustedRoot);
      MissingSignatureStore := Root + PathDelim + 'store-missing-sidecar';
      DeleteFile(SelectedNarInfo);
      Refused := False;
      try
        InstallNarWithHardware(SelectedFile, MissingSignatureStore, SelectedHash,
          RejectedDest, '', TrustedRoot, True, SignerKeyName, 3, 'hello-1.0');
      except
        on ENar do
          Refused := True;
      end;
      Check('install --require-signature в╕дхиля╓ вар╕ант без sidecar narinfo',
        Refused and not DirectoryExists(MissingSignatureStore));

      WriteVariantNarInfo(SelectedFile, SelectedHash, SelectedNarInfo);
      MissingSignatureStore := Root + PathDelim + 'store-unsigned-sidecar';
      Refused := False;
      try
        InstallNarWithHardware(SelectedFile, MissingSignatureStore, SelectedHash,
          RejectedDest, SelectedNarInfo, TrustedRoot, True, SignerKeyName, 3, 'hello-1.0');
      except
        on ENar do
          Refused := True;
      end;
      Check('install --require-signature в╕дхиля╓ sidecar без Signature',
        Refused and not DirectoryExists(MissingSignatureStore));
      CheckWithReason('встановлена package.card збер╕га╓ апаратний клас v3',
        CheckCard(Dest, Heading) and
        ReadWhole(IncludeTrailingPathDelimiter(Dest) + 'package.card', CardText) and
        CardParse(CardText, Card, Err) and (Card.HardwareLevel = 3), Err);

      { Перев╕ря╓мо не лише виб╕р кореневого пакета: вже встановлена залежн╕сть
        v3 не може бути непом╕тно використана батьк╕вським пакетом на CPU v2. }
      Store := Root + PathDelim + 'store';
      DependencyId := ExtractFileName(Dest);
      AppSource := Root + PathDelim + 'source-client';
      AppArchive := Root + PathDelim + 'client-1.0.nar';
      AppDest := '';
      ForceDirectories(AppSource);
      AppIconText := '';
      for J := 1 to CardIconSize do
        AppIconText := AppIconText + StringOfChar('.', CardIconSize) + #10;
      CardText := 'card=2' + #10 +
        'id=client' + #10 +
        'version=1.0' + #10 +
        'title=Client' + #10 +
        'licence=LicenseRef-VOLNOSTI' + #10 +
        'system=1' + #10 +
        'icon=icon.txt' + #10 +
        'needs.1=' + DependencyId + #10;
      WriteFile(IncludeTrailingPathDelimiter(AppSource) + 'package.card', CardText);
      WriteFile(IncludeTrailingPathDelimiter(AppSource) + 'icon.txt', AppIconText);
      F := TFileStream.Create(AppArchive, fmCreate);
      try
        NarPack(AppSource, F);
      finally
        F.Free;
      end;

      CheckWithReason('граф залежностей в╕дхиля╓ вже встановлений v3 на CPU v2',
        (not DependencyStatusForCpuLevel(AppSource, 'client-1.0-abcdef0',
          Store, 2, Missing, Cycle, DependencyProblem)) and
        (Pos('x86-64-v3', DependencyProblem) > 0), DependencyProblem);
      CheckWithReason('граф залежностей прийма╓ той самий v3 на CPU v3',
        DependencyStatusForCpuLevel(AppSource, 'client-1.0-abcdef0',
          Store, 3, Missing, Cycle, DependencyProblem), DependencyProblem);

      Refused := False;
      try
        InstallNarWithHardware(AppArchive, Store, '', AppDest, '', '', False,
          SignerKeyName, 2, 'client-1.0');
      except
        on ENar do
          Refused := True;
      end;
      Check('install не публ╕ку╓ батьк╕вський пакет ╕з несум╕сною v3-залежн╕стю',
        Refused and (AppDest <> '') and not DirectoryExists(AppDest));

      Fresh := InstallNarWithHardware(AppArchive, Store, '', AppDest, '', '', False,
        SignerKeyName, 3, 'client-1.0');
      Check('install публ╕ку╓ батьк╕вський пакет, коли його v3-залежн╕сть сум╕сна',
        Fresh and DirectoryExists(AppDest));
    end
    else
      CheckWithReason('install публ╕ку╓ саме вибраний hw-вар╕ант п╕д NAR-хешем', False, Reason);
  finally
    RemoveTree(Root);
  end;
end;

procedure FpcBuildRuntimeSelfTest;
var
  CpuOptions, FpuOptions, FpcVersion, TargetCPU, TargetOS, Err, LogText: string;
  Profile, ProfileV3: TFpcBuildProfile;
  Root, SourceDir, OutputDir, UnitDir, OutputDirV3, UnitDirV3,
    PackageDir, StoreDir, VariantsDir, Dest, SignerKeyName: string;
  CardText, IconText: string;
  PipeSource, PipeOutputDir, PipeUnitDir: string;
  Probed, Selected, Built, SelectedV3, BuiltV3,
    BuildOk, CacheOk, CacheFound, InstalledFound, BuiltLocally,
    PipeBuilt, CeilingRefused: Boolean;
  SelectedLevel: Byte;
  I: Integer;
  SR: TSearchRec;
begin
  Probed := ProbeFpc('fpc', CpuOptions, FpuOptions, FpcVersion,
    TargetCPU, TargetOS, Err);
  if not Probed then
  begin
    if GetEnvironmentVariable('BAZAR_TEST_REQUIRE_FPC') = '1' then
      Check('FPC runtime: обов''язковий probe комп╕лятора усп╕шний', False)
    else
      WriteLn('пропуск: нема╓ FPC для runtime smoke-test (', Err, ')');
    Exit;
  end;
  Check('FPC runtime: fpc -ic/-if/-iW доступн╕', Probed);
  WriteLn('      FPC ', FpcVersion);

  Selected := SelectFpcBuildProfile(CpuOptions, FpuOptions, 1, Profile, Err);
  if not Selected then
  begin
    if GetEnvironmentVariable('BAZAR_TEST_REQUIRE_FPC') = '1' then
      Check('FPC runtime: комп╕лятор оголошу╓ x86-64-v1', False)
    else
      WriteLn('пропуск: цей комп╕лятор не оголошу╓ x86-64-v1 (', Err, ')');
    Exit;
  end;
  Check('FPC runtime: п╕дтверджена ц╕ль x86-64-v1', Selected);

  Root := IncludeTrailingPathDelimiter(GetTempDir) +
    'bazar-fpc-build-smoke-' + IntToStr(GetProcessID);
  RemoveTree(Root);
  SourceDir := IncludeTrailingPathDelimiter(Root) + 'src';
  OutputDir := IncludeTrailingPathDelimiter(Root) + 'bin';
  UnitDir := IncludeTrailingPathDelimiter(Root) + 'units';
  PackageDir := IncludeTrailingPathDelimiter(Root) + 'package-src';
  StoreDir := IncludeTrailingPathDelimiter(Root) + 'store';
  VariantsDir := IncludeTrailingPathDelimiter(Root) + 'variants';
  try
    ForceDirectories(SourceDir);
    WriteFile(IncludeTrailingPathDelimiter(SourceDir) + 'smoke.lpr',
      'program bazar_cpu_build_smoke;' + #10 +
      'begin' + #10 +
      '  WriteLn(''bazar-cpu-build-ok'');' + #10 +
      'end.' + #10);
    Built := CompileFpcProject('fpc', SourceDir, 'smoke.lpr',
      OutputDir, UnitDir, 'smoke', Profile, False, LogText, Err);
    Check('FPC runtime: пробна програма збира╓ться з вибраним -Cp/-Op/-Cf',
      Built and IsRegularFile(IncludeTrailingPathDelimiter(OutputDir) + 'smoke'));
    if not Built then
      WriteLn('      ', Err, #10, LogText);

    { Emit well over a pipe buffer of compiler warnings. The parent must drain
      stdout/stderr while FPC runs, not wait for exit before reading. }
    PipeSource := 'program bazar_cpu_build_pipe_smoke;' + #10;
    for I := 1 to 2048 do
      PipeSource := PipeSource + '{$WARNING bazar-pipe-capture-' +
        IntToStr(I) + '}' + #10;
    PipeSource := PipeSource + 'begin end.' + #10;
    WriteFile(IncludeTrailingPathDelimiter(SourceDir) + 'pipe-output.lpr',
      PipeSource);
    PipeOutputDir := IncludeTrailingPathDelimiter(Root) + 'pipe-bin';
    PipeUnitDir := IncludeTrailingPathDelimiter(Root) + 'pipe-units';
    PipeBuilt := CompileFpcProject('fpc', SourceDir, 'pipe-output.lpr',
      PipeOutputDir, PipeUnitDir, 'pipe-output', Profile, False, LogText, Err);
    Check('FPC runtime: compiler output over 64 KiB is drained without blocking',
      PipeBuilt and (Length(LogText) > 65536));
    if not PipeBuilt or (Length(LogText) <= 65536) then
      WriteLn('      pipe capture: ', IntToStr(Length(LogText)),
        ' bytes; ', Err, #10, LogText);

    { Compile v3 with the FPC's real targets; never execute that artifact on CI. }
    SelectedV3 := SelectFpcBuildProfile(CpuOptions, FpuOptions, 3, ProfileV3, Err);
    Check('FPC runtime: v3 CPU/FPU targets advertised by this compiler',
      SelectedV3);
    if SelectedV3 then
    begin
      OutputDirV3 := IncludeTrailingPathDelimiter(Root) + 'bin-v3';
      UnitDirV3 := IncludeTrailingPathDelimiter(Root) + 'units-v3';
      BuiltV3 := CompileFpcProject('fpc', SourceDir, 'smoke.lpr',
        OutputDirV3, UnitDirV3, 'smoke-v3', ProfileV3, True, LogText, Err);
      Check('FPC runtime: v3 program compiles with -Cp/-Op/-Cf',
        BuiltV3 and IsRegularFile(IncludeTrailingPathDelimiter(OutputDirV3) + 'smoke-v3'));
      if not BuiltV3 then
        WriteLn('      v3 compile: ', Err, #10, LogText);
    end;

    { Повний ланцюг build -> NAR cache -> перев╕рка -> install -> cache hit. }
    ForceDirectories(PackageDir);
    ForceDirectories(VariantsDir);
    CardText := 'card=2' + #10 +
      'id=cpu-build-smoke' + #10 +
      'version=1.0' + #10 +
      'title=CPU Build Smoke' + #10 +
      'licence=LicenseRef-VOLNOSTI' + #10 +
      'system=0.1' + #10 +
      'icon=icon.txt' + #10 +
      'run=smoke-app' + #10 +
      'hw=v1' + #10;
    WriteFile(IncludeTrailingPathDelimiter(PackageDir) + 'package.card', CardText);
    IconText := '';
    for I := 1 to CardIconSize do
      IconText := IconText + StringOfChar('.', CardIconSize) + #10;
    WriteFile(IncludeTrailingPathDelimiter(PackageDir) + 'icon.txt', IconText);
    WriteFile(IncludeTrailingPathDelimiter(PackageDir) + 'smoke.lpr',
      'program bazar_cpu_build_package_smoke;' + #10 +
      'begin' + #10 +
      '  WriteLn(''package-build-ok'');' + #10 +
      'end.' + #10);

    BuildOk := False;
    CacheOk := False;
    try
      InstallVariantOrBuild(VariantsDir, 'cpu-build-smoke-1.0',
        PackageDir, 'smoke.lpr', StoreDir, '', '', False, 1, 'fpc',
        Dest, SignerKeyName, SelectedLevel, BuiltLocally);
      BuildOk := BuiltLocally and (SelectedLevel = 1);
      InstallVariantOrBuild(VariantsDir, 'cpu-build-smoke-1.0',
        PackageDir, 'smoke.lpr', StoreDir, '', '', False, 1, 'fpc',
        Dest, SignerKeyName, SelectedLevel, BuiltLocally);
      CacheOk := BuiltLocally and (SelectedLevel = 1);
    except
      on E: Exception do
        WriteLn('      local build fallback integration: ', E.Message);
    end;
    Check('Bazar install --variants: коли готового вар╕анта нема╓, збира╓ з джерел',
      BuildOk);
    Check('Bazar install --variants: повторний fallback повторно використову╓ кеш',
      CacheOk);

    { The manual ceiling must remain binding for a local-source fallback. }
    WriteFile(IncludeTrailingPathDelimiter(PackageDir) + 'package.card',
      StringReplace(CardText, 'hw=v1', 'hw=v3', []));
    CeilingRefused := False;
    try
      InstallVariantOrBuild(VariantsDir, 'cpu-build-smoke-1.0',
        PackageDir, 'smoke.lpr', StoreDir, '', '', False, 2, 'fpc',
        Dest, SignerKeyName, SelectedLevel, BuiltLocally);
    except
      on E: Exception do
        CeilingRefused := True;
    end;
    Check('локальна зб╕рка не обходить ручну стелю v2 для package.card hw=v3',
      CeilingRefused and (not BuiltLocally));

    Check('Bazar build: не лиша╓ б╕нарник/метадан╕ в каталоз╕ джерел',
      (not FileExists(IncludeTrailingPathDelimiter(PackageDir) + 'smoke-app')) and
      (not FileExists(IncludeTrailingPathDelimiter(PackageDir) + 'bazar-build.meta')));

    CacheFound := False;
    if FindFirst(IncludeTrailingPathDelimiter(StoreDir) +
      '.build-cache' + PathDelim + '*.nar', faAnyFile, SR) = 0 then
    begin
      CacheFound := (SR.Attr and faDirectory) = 0;
      FindClose(SR);
    end;
    Check('Bazar fallback: NAR артефакт лежить у .build-cache', CacheFound);

    InstalledFound := False;
    if FindFirst(IncludeTrailingPathDelimiter(StoreDir) +
      'cpu-build-smoke-1.0-*', faDirectory, SR) = 0 then
    begin
      InstalledFound := (SR.Attr and faDirectory) <> 0;
      FindClose(SR);
    end;
    Check('Bazar fallback: package store ма╓ встановлений пакет', InstalledFound);
  finally
    RemoveTree(Root);
  end;
end;


procedure SelfTest;
var
  Root, A, B, Hi, Evil, NulTarget: string;
  X, Y, Z: string;
begin
  { Run the hardware-variant acceptance checks before legacy NAR boundary tests. }
  HardwareVariantSelfTest;
  FpcBuildRuntimeSelfTest;
  Root := IncludeTrailingPathDelimiter(GetTempDir) + 'bazar-nar-test-' + IntToStr(GetProcessID);
  RemoveTree(Root);
  ForceDirectories(Root + PathDelim + 'a' + PathDelim + 'sub');
  WriteFile(Root + PathDelim + 'a' + PathDelim + 'b.txt', 'прив╕т' + #10);
  WriteFile(Root + PathDelim + 'a' + PathDelim + 'empty', '');
  WriteFile(Root + PathDelim + 'a' + PathDelim + 'sub' + PathDelim + 'z', 'zz');
  WriteFile(Root + PathDelim + 'a' + PathDelim + 'A-first', '1234567');   { 7 байт╕в: перев╕рка доповнення }
{$IFDEF UNIX}
  WriteFile(Root + PathDelim + 'a' + PathDelim + 'run.sh', '#!/bin/sh' + #10);
  fpChmod(Root + PathDelim + 'a' + PathDelim + 'run.sh', &755);
  fpSymlink('b.txt', PChar(Root + '/a/link'));
{$ENDIF}
  try
    { формат на найменшому приклад╕: один файл "hi" }
    WriteFile(Root + PathDelim + 'hi', 'hi');
    Hi := PackToString(Root + PathDelim + 'hi');
    Check('один файл: р╕вно 120 байт╕в ╕ правильна шапка',
          (Length(Hi) = 120) and (Copy(Hi, 1, 24) = Str8(Magic)) and
          (Copy(Hi, 25, 16) = Str8('(')) and (Copy(Hi, 57, 16) = Str8('regular')) and
          (Copy(Hi, 89, 16) = Str8('hi')) and (Copy(Hi, 105, 16) = Str8(')')));

    { детерм╕нован╕сть: ╕нш╕ часов╕ м╕тки не м╕няють жодного байта }
    X := PackToString(Root + PathDelim + 'a');
    FileSetDate(Root + PathDelim + 'a' + PathDelim + 'b.txt', DateTimeToFileDate(EncodeDate(2001, 2, 3)));
    FileSetDate(Root + PathDelim + 'a' + PathDelim + 'sub' + PathDelim + 'z', DateTimeToFileDate(EncodeDate(1999, 9, 9)));
    Y := PackToString(Root + PathDelim + 'a');
    Check('часов╕ м╕тки не впливають на арх╕в', X = Y);

    { круговий шлях: паку╓мо, розпакову╓мо, паку╓мо знову, байти однаков╕ }
    A := Root + PathDelim + 'out1';
    Check('розпакування справжнього арх╕ву вдалось', Unpacks(X, A));
    Z := PackToString(A);
    Check('запакувати розпаковане да╓ т╕ сам╕ байти', X = Z);
    Check('вм╕ст файла збережено',
          FileExists(A + PathDelim + 'b.txt') and (SizeOfFile(A + PathDelim + 'b.txt') = Length('прив╕т' + #10)));
    Check('порожн╕й файл ╕ файл у п╕дпапц╕ на м╕сц╕',
          FileExists(A + PathDelim + 'empty') and FileExists(A + PathDelim + 'sub' + PathDelim + 'z'));
{$IFDEF UNIX}
    Check('б╕т виконання й символьне посилання збережено',
          IsExec(A + '/run.sh') and (not IsExec(A + '/b.txt')) and IsLink(A + '/link') and
          (LinkTarget(A + '/link') = 'b.txt'));
{$ENDIF}

    { недов╕рлив╕сть }
    Check('наявну папку не перезапису╓', not Unpacks(X, A));
    B := Root + PathDelim + 'out2';
    Check('обр╕заний арх╕в в╕дхиля╓ться', not Unpacks(Copy(X, 1, Length(X) - 9), B));
    RemoveTree(B);
    Evil := Str8(Magic) + Str8('(') + Str8('type') + Str8('directory') + Str8('entry') + Str8('(') +
            Str8('name') + Str8('..') + Str8('node') + Str8('(') + Str8('type') + Str8('regular') +
            Str8('contents') + Str8('x') + Str8(')') + Str8(')') + Str8(')');
    Check('╕м''я ".." в арх╕в╕ в╕дхиля╓ться', not Unpacks(Evil, Root + PathDelim + 'out3'));
    Check('файл поза призначенням не створено', not FileExists(Root + PathDelim + 'x'));
    RemoveTree(Root + PathDelim + 'out3');

    { POSIX symlink прийма╓ C-рядок: NUL не можна дозволяти тихо в╕др╕зати. }
    NulTarget := Str8(Magic) + Str8('(') + Str8('type') + Str8('directory') +
      Str8('entry') + Str8('(') + Str8('name') + Str8('link') + Str8('node') +
      Str8('(') + Str8('type') + Str8('symlink') + Str8('target') +
      Str8('safe' + #0 + 'evil') + Str8(')') + Str8(')') + Str8(')') + Str8(')');
    Check('NAR: NUL у ц╕л╕ symlink в╕дхиля╓ться', not Unpacks(NulTarget, Root + PathDelim + 'nul-link'));
    RemoveTree(Root + PathDelim + 'nul-link');
    ArchiveLimitsSelfTest(Root);
  finally
    RemoveTree(Root);
  end;
  InstallSelfTest;
  DependencySelfTest;
  NarInfoSelfTest;
  if Failed = 0 then
    WriteLn('ус╕ перев╕рки пройдено')
  else
  begin
    WriteLn('не пройдено: ', Failed);
    Halt(1);
  end;
end;

{ ---------- команди ---------- }

procedure Usage;
begin
  WriteLn(StdErr, 'bazar install ПАКЕТ.nar [--cpu-level v1..v4] [--root ПАПКА] [--hash ХЕШ]');
  WriteLn(StdErr, 'bazar install --variants ТЕКА ╤М''Я-ВЕРС╤Я [--cpu-level v1..v4] [--source ДЖЕРЕЛА --project ПРО╢КТ.pas] [--fpc КОМП╤ЛЯТОР] [--root ПАПКА]');
  WriteLn(StdErr, 'bazar build ТЕКА_ДЖЕРЕЛ ПРО╢КТ.pas [--cpu-level v1..v4] [--fpc КОМП╤ЛЯТОР] [--root ПАПКА]');
  WriteLn(StdErr, 'без --cpu-level береться сп╕льний п╕дтверджений ISA хоста, ╕накше v1; build: ц╕ль визнача╓ package.card');
  WriteLn(StdErr, 'bazar list [--trust] [--root ПАПКА] | bazar remove ╤М''Я-ВЕРС╤Я-7HEX [--root ПАПКА]');
  WriteLn(StdErr, 'bazar check ПАПКА [--archive ПАКЕТ.nar] | bazar pack ПАПКА ФАЙЛ.nar');
  WriteLn(StdErr, 'bazar unpack ФАЙЛ.nar ПАПКА | bazar gc --dry-run [--root ПАПКА]');
  WriteLn(StdErr, 'bazar test | bazar narinfo-test');
  WriteLn(StdErr, 'bazar hash nix-base32 SHA256HEX');
  Halt(2);
end;

{ Д╕ста╓ значення ключа --name з параметр╕в ╕ забира╓ його; поверта╓ значення або порожн╕й рядок. }
function TakeOption(const Key: string; var Args: TStringList): string;
var
  I: Integer;
begin
  Result := '';
  I := Args.IndexOf(Key);
  if I < 0 then
    Exit;
  if I + 1 >= Args.Count then
    raise ENar.Create('п╕сля ' + Key + ' нема╓ значення');
  Result := Args[I + 1];
  Args.Delete(I + 1);
  Args.Delete(I);
end;

var
  F: TFileStream;
  Args: TStringList;
  I: Integer;
  Root, Hash, Nix32Hash, Archive, Dest, Missing, Cycle, Problem, PackageId: string;
  GcReport, GcError: string;
  NarInfoPath, TrustedKeysDir, SignerKeyName, SignerKeyFingerprint: string;
  CpuLevelText, VariantsDir, SelectedFile, SelectedHash, SelectedNarInfo, Reason: string;
  CpuLevel, SelectedLevel: Byte;
  HasArchive, HasNarInfo, HasTrustedKeys, RequireSignature: Boolean;
  HasCpuLevel, HasVariants, HasTrust, HasDryRun, HasHash, HasRoot: Boolean;
  FpcPath, SourceDir, ProjectFile, HostNote: string;
  HasFpc, HasSource, HasProject, BuiltLocally, HostConfirmed: Boolean;
  BuiltLevel: Byte;
begin
  if ParamCount < 1 then
    Usage;
  Args := TStringList.Create;
  try
    for I := 2 to ParamCount do
      Args.Add(ParamStr(I));
    try
      Root := GetEnvironmentVariable('BAZAR_ROOT');
      if Root = '' then
        Root := '/bazar';
      HasRoot := Args.IndexOf('--root') >= 0;
      Root := TakeOption('--root', Args);
      if HasRoot and (Root = '') then
        raise ENar.Create('п╕сля --root нема╓ шляху');
      if not HasRoot then
      begin
        Root := GetEnvironmentVariable('BAZAR_ROOT');
        if Root = '' then
          Root := '/bazar';
      end;
      HasHash := Args.IndexOf('--hash') >= 0;
      Hash := TakeOption('--hash', Args);
      HasCpuLevel := Args.IndexOf('--cpu-level') >= 0;
      CpuLevelText := TakeOption('--cpu-level', Args);
      CpuLevel := 1;
      if HasCpuLevel and not CardHardwareLevelParse(CpuLevelText, CpuLevel) then
        raise ENar.Create('--cpu-level ма╓ бути v1, v2, v3 або v4');
      HasFpc := Args.IndexOf('--fpc') >= 0;
      FpcPath := TakeOption('--fpc', Args);
      if HasFpc and (FpcPath = '') then
        raise ENar.Create('п╕сля --fpc нема╓ шляху до комп╕лятора');
      HasSource := Args.IndexOf('--source') >= 0;
      SourceDir := TakeOption('--source', Args);
      HasProject := Args.IndexOf('--project') >= 0;
      ProjectFile := TakeOption('--project', Args);
      if HasSource and (SourceDir = '') then
        raise ENar.Create('п╕сля --source нема╓ шляху до теки');
      if HasProject and (ProjectFile = '') then
        raise ENar.Create('п╕сля --project нема╓ файла про╓кту');
      if HasSource <> HasProject then
        raise ENar.Create('--source ╕ --project потр╕бно вказати разом');
      HasVariants := Args.IndexOf('--variants') >= 0;
      VariantsDir := TakeOption('--variants', Args);
      if HasVariants and (VariantsDir = '') then
        raise ENar.Create('п╕сля --variants нема╓ шляху до теки');
      HasNarInfo := Args.IndexOf('--narinfo') >= 0;
      NarInfoPath := TakeOption('--narinfo', Args);
      if HasNarInfo and (NarInfoPath = '') then
        raise ENar.Create('п╕сля --narinfo нема╓ шляху до файла');
      HasTrustedKeys := Args.IndexOf('--trusted-keys') >= 0;
      TrustedKeysDir := TakeOption('--trusted-keys', Args);
      if HasTrustedKeys and (TrustedKeysDir = '') then
        raise ENar.Create('п╕сля --trusted-keys нема╓ шляху до теки');
      RequireSignature := Args.IndexOf('--require-signature') >= 0;
      if RequireSignature then
        Args.Delete(Args.IndexOf('--require-signature'));
      HasTrust := Args.IndexOf('--trust') >= 0;
      if HasTrust then
        Args.Delete(Args.IndexOf('--trust'));
      HasDryRun := Args.IndexOf('--dry-run') >= 0;
      if HasDryRun then
        Args.Delete(Args.IndexOf('--dry-run'));
      if HasTrust and (ParamStr(1) <> 'list') then
        Usage;
      if HasDryRun and (ParamStr(1) <> 'gc') then
        Usage;
      if HasHash and (ParamStr(1) <> 'install') then
        Usage;
      if (ParamStr(1) = 'gc') and not HasDryRun then
        raise ENar.Create('bazar gc дозволено лише з --dry-run; видалення пакет╕в не п╕дтриму╓ться');
      if (HasNarInfo or HasTrustedKeys or RequireSignature or HasVariants) and
         (ParamStr(1) <> 'install') then
        Usage;
      if HasCpuLevel and not ((ParamStr(1) = 'install') or (ParamStr(1) = 'build')) then
        Usage;
      if HasFpc and not ((ParamStr(1) = 'build') or
         ((ParamStr(1) = 'install') and HasVariants)) then
        Usage;
      if (HasSource or HasProject) and
         not ((ParamStr(1) = 'install') and HasVariants) then
        Usage;
      if HasVariants and HasNarInfo then
        raise ENar.Create('для --variants поклад╕ть в╕дпов╕дний файл .narinfo поруч ╕з кожним .nar');
      if HasTrustedKeys and not (HasNarInfo or HasVariants) then
        raise ENar.Create('--trusted-keys потребу╓ --narinfo або --variants з файлами .narinfo');
      if RequireSignature and (not (HasNarInfo or HasVariants) or not HasTrustedKeys) then
        raise ENar.Create('--require-signature потребу╓ narinfo та --trusted-keys');
      HasArchive := Args.IndexOf('--archive') >= 0;
      Archive := TakeOption('--archive', Args);
      if HasArchive and (Archive = '') then
        raise ENar.Create('п╕сля --archive нема╓ шляху до NAR');
      if HasArchive and (ParamStr(1) <> 'check') then
        Usage;
      if ParamStr(1) = 'test' then
        SelfTest
      else if (ParamStr(1) = 'narinfo-test') and (Args.Count = 0) then
        RunNarInfoSelfTest
      else if (ParamStr(1) = 'hash') and (Args.Count = 2) and
              (Args[0] = 'nix-base32') then
      begin
        Nix32Hash := NarInfoHashNixBase32(Args[1]);
        if Nix32Hash = '' then
          raise ENar.Create('SHA-256 ма╓ бути р╕вно 64 hex-символи');
        WriteLn(Nix32Hash);
      end
      else if (ParamStr(1) = 'gc') and HasDryRun and (Args.Count = 0) then
      begin
        if (not BazarManagerGcPreview(Root, GcReport, GcError)) and
           (GcError <> '') then
          raise ENar.Create(GcError);
        WriteLn(GcReport);
      end
      else if (ParamStr(1) = 'build') and (Args.Count = 2) then
      begin
        { Без --cpu-level ц╕ль зб╕рки зада╓ package.card (BuildPackage). }
        if HasCpuLevel then
          BuildPackage(Args[0], Args[1], Root, CpuLevel, 0, FpcPath, '', BuiltLevel)
        else
          BuildPackage(Args[0], Args[1], Root, 0, 0, FpcPath, '', BuiltLevel);
      end
      else if (ParamStr(1) = 'install') and (Args.Count = 1) then
      begin
        if not HasCpuLevel then
        begin
          CpuLevel := HostCpuLevel(HostConfirmed, HostNote);
          if HostConfirmed then
            WriteLn('сп╕льний п╕дтверджений CPU ISA: ', CardHardwareLevelName(CpuLevel))
          else
            WriteLn(HostNote);
        end;
        if HasVariants then
        begin
          InstallVariantOrBuild(VariantsDir, Args[0], SourceDir, ProjectFile,
            Root, Hash, TrustedKeysDir, RequireSignature, CpuLevel, FpcPath,
            Dest, SignerKeyName, SelectedLevel, BuiltLocally);
        end
        else if InstallNarWithHardware(Args[0], Root, Hash, Dest, NarInfoPath,
          TrustedKeysDir, RequireSignature, SignerKeyName, CpuLevel, '') then
          WriteLn('встановлено: ', Dest)
        else
          WriteLn('уже встановлено: ', Dest);
        WriteLn('BAZAR_INSTALLED_PACKAGE_PATH=', Dest);
        if SignerKeyName <> '' then
          WriteLn('п╕дписав: ', SignerKeyName);
      end
      else if (ParamStr(1) = 'trust') and (Args.Count = 1) then
      begin
        Problem := '';
        if not BazarManagerTrust(Args[0], Root, SignerKeyName,
          SignerKeyFingerprint, Problem) then
        begin
          if Problem <> '' then
            raise ENar.Create('trust receipt нед╕йсний: ' + Problem);
          raise ENar.Create('пакет не ма╓ збереженого результату перев╕рки п╕дпису');
        end;
        WriteLn('п╕дписав: ', SignerKeyName);
        WriteLn('в╕дбиток ключа SHA-256: ', SignerKeyFingerprint);
      end
      else if (ParamStr(1) = 'check') and (Args.Count = 1) then
      begin
        if IsLink(Args[0]) or not DirectoryExists(Args[0]) then
          raise ENar.Create('каталог пакета не знайдено або це символьне посилання: ' + Args[0]);
        PackageId := ExtractFileName(ExcludeTrailingPathDelimiter(ExpandFileName(Args[0])));
        if HasArchive then
        begin
          RequirePackageMatchesArchive(Args[0], Archive);
          WriteLn('повний SHA-256 зб╕га╓ться з арх╕вом');
        end
        else
          RequirePackageContentId(Args[0], PackageId);
        if CheckCard(Args[0], Dest) then
          WriteLn('картка д╕йсна: ', Dest)
        else
          WriteLn('картки нема (пакет без значка й в╕кон)');
        if not DependencyStatus(Args[0], PackageId, Root, Missing, Cycle, Problem) then
        begin
          if Problem <> '' then
            raise ENar.Create('не вдалося перев╕рити залежност╕: ' + Problem);
          if Cycle <> '' then
            raise ENar.Create('цикл╕чн╕ залежност╕: ' + Cycle);
          raise ENar.Create('браку╓ залежностей: ' + Missing);
        end;
        WriteLn('залежност╕ задоволено');
      end
      else if (ParamStr(1) = 'list') and (Args.Count = 0) then
        ListBazar(Root, HasTrust)
      else if (ParamStr(1) = 'remove') and (Args.Count = 1) then
      begin
        RemoveInstalled(Args[0], Root);
        WriteLn('видалено: ', Args[0]);
      end
      else if (ParamStr(1) = 'pack') and (Args.Count = 2) then
        PackNarSafely(Args[0], Args[1])
      else if (ParamStr(1) = 'unpack') and (Args.Count = 2) then
      begin
        RequireRegularInputFile(Args[0], 'арх╕в для unpack');
        F := TFileStream.Create(Args[0], fmOpenRead or fmShareDenyWrite);
        try
          UnpackNarSafely(F, Args[1]);
        finally
          F.Free;
        end;
      end
      else
        Usage;
    except
      on E: Exception do
      begin
        WriteLn(StdErr, 'bazar: ', E.Message);
        Halt(1);
      end;
    end;
  finally
    Args.Free;
  end;
end.
