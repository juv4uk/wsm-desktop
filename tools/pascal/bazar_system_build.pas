{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Збірка системи з декларації (ADR 0049, крок 1).

  Кожен пакет декларації збирається з джерел тим самим BuildPackage, що й
  bazar build, і стає каталогом сховища Root/<ім'я-версія>-<7hex>. Коли зібрано
  всі пакети, кожен такий каталог пакується в NAR у OutDir/nar, отримує narinfo
  і рядок в index.txt; наприкінці в OutDir пишуться index.txt і system.manifest
  (покоління, ADR 0036).

  Нічого в OutDir не пишеться, доки не зібрано всі пакети: спершу перевірка
  декларації й джерел, потім збірка (вона пише лише в Root), аж потім
  пакування й запис кешу. Тож невдала збірка не лишає ні напівзаписаного
  кешу, ні system.manifest.

  Порядок пакетів береться з декларації: вона явна, залежності стоять раніше
  за залежних (див. bazar_system_decl).

  Компілятор пакета - з декларації: compiler.N=fpc (усталено) бере RequestedFpc
  (або FPC зі змінної чи PATH), compiler.N=kistochka - KistochkaPath. Кісточка
  вміє лише базову x86-64 (v1), тож пакет із нею при вищому рівні відмовляє з
  причиною, а не збирається потай під інший рівень.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
unit bazar_system_build;

interface

{ Збирає всі пакети декларації DeclPath у сховище Root і пише кеш у OutDir:
  nar/<id>.nar, <nix32>.narinfo, index.txt і system.manifest покоління
  Generation. CpuLevel = 0 означає "не задано": береться system.cpu-level з
  декларації, а коли його немає - апаратний клас із package.card (як bazar
  build без --cpu-level). RequestedFpc = '' бере FPC зі змінної FPC або з PATH.
  KistochkaPath - шлях до Кісточки для пакетів із compiler.N=kistochka.
  Відмова - False + ErrorText; успіх - True і повний кеш в OutDir. }
function BazarSystemBuild(const DeclPath, Root, OutDir, RequestedFpc,
  KistochkaPath: string;
  CpuLevel: Byte; Generation, PreviousGeneration: QWord; HasPrevious: Boolean;
  var ErrorText: string): Boolean;

implementation

uses
  SysUtils, Classes, bazar_system_decl, bazar_system_manifest, bazar_build,
  bazar_manager, bazar_nar, bazar_narinfo, bazar_narinfo_render, vy_card,
  bazar_system_config, bazar_system_interface;

const
  { Скільки hex у скороченому хеші ID пакета - як у bazar install. }
  StoreHashChars = 7;

{ Ім'я-версія пакета з декларації: точний ID (ім'я-версія-7hex) скорочується
  до імені-версії, а ім'я-версія лишається як є. }
function DeclStemOf(const Value: string): string;
begin
  if CardPackageIdValid(Value) then
    DeclStemOf := Copy(Value, 1, Length(Value) - StoreHashChars - 1)
  else
    DeclStemOf := Value;
end;

{ compiler.N: порожньо - усталено fpc. }
function DeclCompilerOf(const Decl: TSystemDecl; Index: LongInt): string;
begin
  if (Length(Decl.Compilers) > Index) and (Decl.Compilers[Index] <> '') then
    DeclCompilerOf := Decl.Compilers[Index]
  else
    DeclCompilerOf := 'fpc';
end;

{ target.N: за відсутності запису єдина усталена ціль - linux. }
function DeclCodeTargetOf(const Decl: TSystemDecl; Index: LongInt): string;
begin
  if (Length(Decl.CodeTargets) > Index) and
     (Decl.CodeTargets[Index] <> '') then
    DeclCodeTargetOf := Decl.CodeTargets[Index]
  else
    DeclCodeTargetOf := 'linux';
end;

type
  { Уже зібраний пакет: його ID, тека в сховищі й hex SHA-256 його NAR. }
  TBuiltPackage = record
    Id: string;
    Dir: string;
    NarHex: string;
  end;

{ Каталог, який BuildPackage поставив у сховище: Root/<ім'я-версія>-<7hex>.
  Префікс відомий з package.card, 7hex - з NAR-хешу. Шукаємо рівно один збіг:
  кілька каталогів з тим самим ім'ям-версією означали б неоднозначне сховище. }
function FindStoreDir(const Root, Stem: string; var Dir: string;
  var ErrorText: string): Boolean;
var
  SR: TSearchRec;
  Prefix, Name, Found: string;
  Matches: LongInt;
begin
  FindStoreDir := False;
  Dir := '';
  ErrorText := '';
  Prefix := Stem + '-';
  Found := '';
  Matches := 0;
  if (Root = '') or not DirectoryExists(Root) then
  begin
    ErrorText := 'сховища немає: ' + Root;
    Exit;
  end;
  if FindFirst(IncludeTrailingPathDelimiter(Root) + '*', faDirectory, SR) = 0 then
  begin
    repeat
      Name := SR.Name;
      if ((SR.Attr and faDirectory) <> 0) and (Name <> '.') and (Name <> '..') and
         (Length(Name) = Length(Prefix) + StoreHashChars) and
         (Copy(Name, 1, Length(Prefix)) = Prefix) then
      begin
        Inc(Matches);
        Found := Name;
      end;
    until FindNext(SR) <> 0;
    FindClose(SR);
  end;
  if Matches = 0 then
  begin
    ErrorText := 'у сховищі ' + Root + ' немає каталогу ' + Stem + '-<7hex>';
    Exit;
  end;
  if Matches > 1 then
  begin
    ErrorText := 'у сховищі ' + Root + ' кілька каталогів ' + Stem + '-<7hex>';
    Exit;
  end;
  Dir := IncludeTrailingPathDelimiter(Root) + Found;
  FindStoreDir := True;
end;

{ Розмір звичайного файла; False + ErrorText, коли це не файл. }
function FileByteSize(const Path: string; var Size: QWord;
  var ErrorText: string): Boolean;
var
  F: TFileStream;
begin
  FileByteSize := False;
  Size := 0;
  ErrorText := '';
  if not IsRegularFile(Path) then
  begin
    ErrorText := 'немає звичайного файла: ' + Path;
    Exit;
  end;
  { У FPC mode немає try..finally (#3417): потік звільняється явно. }
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  Size := QWord(F.Size);
  F.Free;
  FileByteSize := True;
end;

{ Перевірка джерела пакета до збірки: тека існує, package.card розбирається і
  належить саме оголошеному імені-версії. False + ErrorText, коли ні. }
function ValidateSource(const Decl: TSystemDecl; Index: LongInt;
  const KistochkaPath: string; CpuLevel: Byte;
  var ErrorText: string): Boolean;
var
  Card: TCard;
  CardText, Err, Stem, Prefix: string;
  Level: Byte;
begin
  ValidateSource := False;
  ErrorText := '';
  Stem := DeclStemOf(Decl.PackageIds[Index]);
  Prefix := 'package.' + IntToStr(Index + 1) + ' (' + Stem + '): ';
  { compiler.N=kistochka без шляху до Кісточки - відмова до першої збірки:
    тихо підставити FPC замість оголошеного компілятора не можна. }
  if (DeclCompilerOf(Decl, Index) = 'kistochka') and (KistochkaPath = '') then
  begin
    ErrorText := Prefix + 'compiler.' + IntToStr(Index + 1) +
      '=kistochka потребує --kistochka КОМПІЛЯТОР';
    Exit;
  end;
  { Кісточка збирає лише базовий x86-64 (v1): ціль вища - відмова до
    першої збірки, а не посеред неї. }
  if DeclCompilerOf(Decl, Index) = 'kistochka' then
  begin
    Level := CpuLevel;
    if Level = 0 then
      Level := Decl.CpuLevel;
    if Level > 1 then
    begin
      ErrorText := Prefix + 'Кісточка збирає лише базовий x86-64 (v1), а ціль v' +
        IntToStr(LongInt(Level));
      Exit;
    end;
  end;
  if IsLink(Decl.SourceDirs[Index]) or
     not DirectoryExists(Decl.SourceDirs[Index]) then
  begin
    ErrorText := Prefix + 'теку джерел не знайдено або це symlink: ' +
      Decl.SourceDirs[Index];
    Exit;
  end;
  if not ReadWhole(IncludeTrailingPathDelimiter(Decl.SourceDirs[Index]) +
    'package.card', CardText, Err) then
  begin
    ErrorText := Prefix + 'немає package.card у теці джерел ' +
      Decl.SourceDirs[Index];
    Exit;
  end;
  if not CardParse(CardText, Card, Err) then
  begin
    ErrorText := Prefix + 'package.card: ' + Err;
    Exit;
  end;
  if Card.Id + '-' + Card.Version <> Stem then
  begin
    ErrorText := Prefix + 'джерела ' + Decl.SourceDirs[Index] +
      ' належать ' + Card.Id + '-' + Card.Version + ', а в декларації ' + Stem;
    Exit;
  end;
  ValidateSource := True;
end;

function BazarSystemBuild(const DeclPath, Root, OutDir, RequestedFpc,
  KistochkaPath: string;
  CpuLevel: Byte; Generation, PreviousGeneration: QWord; HasPrevious: Boolean;
  var ErrorText: string): Boolean;
var
  DeclText, CardText, Err, IndexText, ManifestText, NarInfoText: string;
  Hw: TSystemHw;
  InfoName, NarPath, CacheDir, Stem, Dir, Id, NarHex, Suffix: string;
  PackageCompiler, PackageDefines: string;
  InterfaceApps, InterfaceActions: TSystemInterfaceNames;
  InterfaceEntries: TSystemInterfaceEntries;
  EmptyConfig: TSystemConfig;
  Decl: TSystemDecl;
  Built: array of TBuiltPackage;
  I: LongInt;
  BuiltLevel, EffectiveCpuLevel: Byte;
  NarSize: QWord;
begin
  BazarSystemBuild := False;
  ErrorText := '';
  IndexText := '';
  if Generation < 1 then
  begin
    ErrorText := 'покоління має бути додатним: generation >= 1';
    Exit;
  end;
  if OutDir = '' then
  begin
    ErrorText := 'не задано теку кешу';
    Exit;
  end;
  if not RequireRegularInputFile(DeclPath, 'декларація системи', Err) then
  begin
    ErrorText := Err;
    Exit;
  end;
  if not ReadWhole(DeclPath, DeclText, Err) then
  begin
    if Err <> '' then
      ErrorText := Err
    else
      ErrorText := 'не вдалося прочитати декларацію: ' + DeclPath;
    Exit;
  end;
  if not BazarSystemDeclParse(DeclText, Decl, Err) then
  begin
    ErrorText := 'декларація: ' + Err;
    Exit;
  end;

  { Крок 0: усі джерела перевіряються до першої компіляції, щоб погана
    декларація не лишала в сховищі половини пакетів. }
  if Length(Decl.SourceDirs) <> Length(Decl.PackageIds) then
  begin
    ErrorText := 'декларація без рецепта збірки: потрібні source.N і project.N ' +
      'на кожен пакет';
    Exit;
  end;
  for I := 0 to Length(Decl.PackageIds) - 1 do
    if not ValidateSource(Decl, I, KistochkaPath, CpuLevel, Err) then
    begin
      ErrorText := Err;
      Exit;
    end;
  { Інтерфейс покоління (ADR 0050, п.4): оголошений набір із декларації. }
  SetLength(InterfaceApps, Length(Decl.InterfaceApps));
  for I := 0 to Length(Decl.InterfaceApps) - 1 do
    InterfaceApps[I] := Decl.InterfaceApps[I];
  SetLength(InterfaceActions, Length(Decl.InterfaceActions));
  for I := 0 to Length(Decl.InterfaceActions) - 1 do
    InterfaceActions[I] := Decl.InterfaceActions[I];
  if not BazarSystemInterfaceMake(Decl.InterfaceDesktop, InterfaceApps,
    InterfaceActions, Decl.InterfaceTheme, Decl.InterfaceLanguage,
    InterfaceEntries, Err) then
  begin
    ErrorText := 'інтерфейс: ' + Err;
    Exit;
  end;
  EmptyConfig.HasConfig := False;
  SetLength(EmptyConfig.Entries, 0);
  EmptyConfig.BlockText := '';
  EmptyConfig.Digest := '';

  EffectiveCpuLevel := CpuLevel;
  if EffectiveCpuLevel = 0 then
    EffectiveCpuLevel := Decl.CpuLevel;

  { Крок 1: збірка. Пише лише в сховище Root, у OutDir - нічого. }
  SetLength(Built, 0);
  for I := 0 to Length(Decl.PackageIds) - 1 do
  begin
    Stem := DeclStemOf(Decl.PackageIds[I]);
    { Компілятор пакета з декларації: kistochka - Кісточка, решта - FPC. }
    if DeclCompilerOf(Decl, I) = 'kistochka' then
    begin
      PackageCompiler := KistochkaPath;
      WriteLn('пакет ', Stem, ': компілятор Кісточка');
    end
    else
      PackageCompiler := RequestedFpc;
    PackageDefines := '';
    if Length(Decl.BuildDefines) <> 0 then
      PackageDefines := Decl.BuildDefines[I];
    if not BuildPackageWithDefinesForTarget(Decl.SourceDirs[I],
      Decl.ProjectFiles[I], Root, EffectiveCpuLevel, 0, PackageCompiler,
      Stem, PackageDefines, DeclCodeTargetOf(Decl, I), BuiltLevel, Err) then
    begin
      ErrorText := 'збірка пакета ' + Stem + ': ' + Err;
      Exit;
    end;
    if not FindStoreDir(Root, Stem, Dir, Err) then
    begin
      ErrorText := 'пакет ' + Stem + ': ' + Err;
      Exit;
    end;
    Id := ExtractFileName(ExcludeTrailingPathDelimiter(Dir));
    NarHex := NarHash(Dir, Err);
    if (NarHex = '') or (Err <> '') then
    begin
      if Err <> '' then
        ErrorText := 'NAR-хеш ' + Id + ': ' + Err
      else
        ErrorText := 'NAR-хеш ' + Id + ' не порахувався';
      Exit;
    end;
    Suffix := Copy(Id, Length(Id) - StoreHashChars + 1, StoreHashChars);
    if Copy(NarHex, 1, StoreHashChars) <> Suffix then
    begin
      ErrorText := 'каталог сховища ' + Id + ' не збігається з NAR-хешем ' +
        NarHex;
      Exit;
    end;
    SetLength(Built, Length(Built) + 1);
    Built[High(Built)].Id := Id;
    Built[High(Built)].Dir := Dir;
    Built[High(Built)].NarHex := NarHex;
  end;

  { Крок 2: кеш. Аж тепер, коли зібрано всі пакети. }
  CacheDir := IncludeTrailingPathDelimiter(OutDir);
  if FileExists(OutDir) and not DirectoryExists(OutDir) then
  begin
    ErrorText := 'тека кешу є файлом: ' + OutDir;
    Exit;
  end;
  if not ForceDirectories(CacheDir + 'nar') then
  begin
    ErrorText := 'не вдалося створити теку кешу: ' + CacheDir + 'nar';
    Exit;
  end;
  for I := 0 to Length(Built) - 1 do
  begin
    Id := Built[I].Id;
    NarPath := CacheDir + 'nar' + PathDelim + Id + '.nar';
    if not PackNarSafely(Built[I].Dir, NarPath, Err) then
    begin
      ErrorText := 'NAR для ' + Id + ': ' + Err;
      Exit;
    end;
    if not FileByteSize(NarPath, NarSize, Err) then
    begin
      ErrorText := Err;
      Exit;
    end;
    NarInfoText := NarInfoRender('/bazar/' + Id, 'nar/' + Id + '.nar', 'none',
      Built[I].NarHex, Built[I].NarHex, NarSize, NarSize, []);
    if NarInfoText = '' then
    begin
      ErrorText := 'narinfo для ' + Id + ' не склався: NAR-хеш або розмір не ' +
        'придатні для narinfo';
      Exit;
    end;
    InfoName := Copy(NarInfoHashNixBase32(Built[I].NarHex), 1, 32) + '.narinfo';
    WriteFile(CacheDir + InfoName, NarInfoText);
    IndexText := IndexText + Id + ' ' + InfoName + #10;
  end;

  WriteFile(CacheDir + 'index.txt', IndexText);
  { Залізо з декларації - в маніфест (ADR 0050 крок 1): блок hw.* із
    hw-digest. Порожній TSystemHw дає маніфест без hw.*, як і раніше.
    Налаштування (config.*) сюди не переносяться: їхня декларація - окремий
    файл із граматикою language/service/user/screen (bazar system manifest
    --config), а setting.* у system.wsm - ключі vy_settings. }
  Hw := BazarSystemHwNone;
  if BazarSystemHwFromDecl(Decl, Hw) then
  begin
    if not BazarSystemHwBlockBuild(Hw, Hw.BlockText, Err) then
    begin
      ErrorText := 'залізо декларації: ' + Err;
      Exit;
    end;
    Hw.Digest := BazarSystemHwBlockDigest(Hw.BlockText);
  end
  else
    Hw := BazarSystemHwNone;
  if not BazarSystemManifestBuildInterface(IndexText, EmptyConfig, Hw,
    InterfaceEntries, Generation, PreviousGeneration, HasPrevious,
    ManifestText, Err) then
  begin
    ErrorText := 'system.manifest: ' + Err;
    Exit;
  end;
  WriteFile(CacheDir + 'system.manifest', ManifestText);
  BazarSystemBuild := True;
end;

end.
