{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{
  Сп╕льний Bazar manager API.
  ╤мплементац╕ю без коп╕й перенесено з bazar.pas; CLI та в╕кно Packages
  користуються одними NAR/hash/dependency/signature операц╕ями.
}
unit bazar_manager;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8U}{$ENDIF}

interface

uses
  SysUtils, Classes{$IFDEF UNIX}, BaseUnix{$ENDIF},
  bazar_hex, bazar_nar, bazar_sha256, bazar_dependencies, bazar_narinfo,
  bazar_guix_signature, bazar_trust_store, bazar_trust_bridge,
  { vy_card лиша╓ться заради картки (TCard, CardParse); граматику ID пакета
    менеджер бере напряму з vy_package_id. }
  vy_card, vy_package_id;

const
  HashChars = 7;
  MaxPackageMetadataBytes = 1024 * 1024;

type
  TBazarOperationState = (bosFailed, bosChanged, bosUnchanged);

  TBazarInstalledPackage = record
    Id: string;
    { Internal inventory text uses the official KOI8-U code page, CP21866. }
    Title: RawByteString;
    Summary: RawByteString;
  end;
  TBazarInstalledPackages = array of TBazarInstalledPackage;

{ Публ╕чний низькор╕вневий API, який використову╓ чинний CLI self-test. }
function IsHex(const T: string): Boolean;
function ValidPackageName(const N: string): Boolean;
function CreateStageDir(const Parent, Prefix: string): string;
function ValidInstallId(const Id: string): Boolean;
procedure RequireRegularInputFile(const Path, Purpose: string);
procedure RemoveInstalled(const PackageId, Root: string);
procedure RequirePackageContentId(const Dir, PackageId: string);
procedure RequirePackageMatchesArchive(const Dir, ArchiveFile: string);
function ReadWhole(const Path: string; out Text: string): Boolean;
function CheckCard(const Dir: string; out Title: string): Boolean;
procedure InspectNarCandidate(const NarFile: string; out Card: TCard;
  out HasCard: Boolean; out ArchiveHash: string);
function SelectBestVariant(const VariantsDir, PackageStem: string; CpuLevel: Byte;
  out SelectedFile, SelectedHash: string; out SelectedLevel: Byte;
  out Reason: string): Boolean;
function InstallNarWithHardware(const NarFile, Root, WantHash: string;
  out Dest: string; const NarInfoPath, TrustedKeysDir: string;
  RequireSignature: Boolean; out SignerKeyName: string;
  CpuLevel: Byte; const PackageStemOverride: string): Boolean;
function InstallNarWithTrust(const NarFile, Root, WantHash: string;
  out Dest: string; const NarInfoPath, TrustedKeysDir: string;
  RequireSignature: Boolean; out SignerKeyName: string): Boolean;
function InstallNar(const NarFile, Root, WantHash: string; out Dest: string): Boolean;
procedure UnpackNarSafely(S: TStream; const DestPath: string);
procedure PackNarSafely(const SourceDir, ArchivePath: string);
procedure ListBazar(const Root: string; ShowTrust: Boolean);
function BazarManagerList(const Root: string; out Items: TBazarInstalledPackages;
  out Truncated: Boolean; out ErrorText: string): Boolean;

{ UI-facing wrappers: they convert exceptions into visible status strings. }
function BazarManagerInstall(const NarFile, Root, WantHash, NarInfoPath,
  TrustedKeysDir: string; RequireSignature: Boolean; CpuLevel: Byte;
  const PackageStemOverride: string; out Dest, SignerName,
  ErrorText: string): TBazarOperationState;
function BazarManagerRemove(const PackageId, Root: string;
  out ErrorText: string): Boolean;
function BazarManagerTrust(const PackageId, Root: string;
  out SignerName, SignerFingerprint, ErrorText: string): Boolean;

function BazarManagerVerify(const PackageDir, Root, ArchivePath: string;
  out Summary, SignerName, SignerFingerprint, ErrorText: string): Boolean;
function BazarManagerGcPreview(const Root: string; out Report,
  ErrorText: string): Boolean;

implementation

uses
  cpkoi8_u, fpwidestring;

type
  TKoi8UString = type AnsiString(21866);

function Utf8FromCodePoints(const Values: array of Word): UTF8String;
var
  UnicodeValue: UnicodeString;
  I: LongInt;
begin
  SetLength(UnicodeValue, Length(Values));
  for I := 0 to High(Values) do
    UnicodeValue[I + 1] := WideChar(Values[I]);
  Result := UTF8Encode(UnicodeValue);
end;

function TryEncodeKoi8U(const Value: UTF8String; out Encoded: TKoi8UString): Boolean;
var
  UnicodeValue: UnicodeString;
  Utf8Value: UTF8String;
  Koi8UValue: TKoi8UString;
begin
  Encoded := '';
  Result := False;
  try
    UnicodeValue := UnicodeString(Value);
    Utf8Value := UTF8Encode(UnicodeValue);
    Koi8UValue := Utf8Value;
    if UnicodeString(Koi8UValue) <> UnicodeValue then
      Exit;
    Encoded := Koi8UValue;
    Result := StringCodePage(Encoded) = 21866;
    if not Result then
      Encoded := '';
  except
    on E: Exception do
    begin
      Encoded := '';
      Result := False;
    end;
  end;
end;

function BazarKoi8UToUtf8(const Text: TKoi8UString): UTF8String;
var
  UnicodeValue: UnicodeString;
begin
  if Text = '' then
    Exit('');
  if StringCodePage(Text) <> 21866 then
    raise ENar.Create('Bazar text is not tagged KOI8-U/CP21866');
  UnicodeValue := UnicodeString(Text);
  Result := UTF8Encode(UnicodeValue);
end;


{ Normalize the package-store path before any operation which can read, write
  or delete package data. A trailing separator must not hide a symlink root. }
procedure RequireNoSymlinkPathComponents(const Path, Purpose: string);
var
  TargetPath, CurrentPath, ParentPath: string;
begin
  if Path = '' then
    raise ENar.Create(Purpose + ': шлях не задано');
  TargetPath := ExcludeTrailingPathDelimiter(ExpandFileName(Path));
  if TargetPath = '' then
    TargetPath := PathDelim;
  CurrentPath := TargetPath;
  while CurrentPath <> '' do
  begin
    if PathExistsNoFollow(CurrentPath) then
    begin
      if IsLink(CurrentPath) then
        raise ENar.Create(Purpose +
          ' не може бути символьним посиланням: ' + CurrentPath);
      if (CurrentPath <> TargetPath) and not DirectoryExists(CurrentPath) then
        raise ENar.Create(Purpose +
          ' ма╓ компонент, який не ╓ каталогом: ' + CurrentPath);
    end;
    ParentPath := ExtractFileDir(CurrentPath);
    if (ParentPath = '') or (ParentPath = CurrentPath) then
      Break;
    CurrentPath := ParentPath;
  end;
end;

function NormalizeBazarRoot(const Root: string; RequireExisting: Boolean): string;
var
  Probe: string;
begin
  if Trim(Root) = '' then
    raise ENar.Create('не задано кор╕нь сховища');
  Probe := ExpandFileName(Root);
  Probe := ExcludeTrailingPathDelimiter(Probe);
  if Probe = '' then
    Probe := PathDelim;
  RequireNoSymlinkPathComponents(Probe, 'кор╕нь сховища');
  if IsLink(Probe) then
    raise ENar.Create('кор╕нь сховища не може бути символьним посиланням');
  if PathExistsNoFollow(Probe) and not DirectoryExists(Probe) then
    raise ENar.Create('кор╕нь сховища ╕сну╓, але не ╓ каталогом');
  if RequireExisting and not DirectoryExists(Probe) then
    raise ENar.Create('каталог сховища не знайдено: ' + Probe);
  Result := IncludeTrailingPathDelimiter(Probe);
end;

function ValidPackageName(const N: string): Boolean;
var
  I: Integer;
begin
  Result := (N <> '') and (N[1] <> '.');
  for I := 1 to Length(N) do
    if not (N[I] in ['a'..'z', 'A'..'Z', '0'..'9', '.', '_', '+', '-']) then
      Result := False;
end;

function IsHex(const T: string): Boolean;
begin
  { Множина й перев╕рка - в одному м╕сц╕ (bazar_hex), щоб чотири модул╕
    Базара не тримали чотири майже однаков╕ цикли. }
  Result := IsHexLower(T);
end;

function ValidInstallId(const Id: string): Boolean;
begin
  { Не дублю╓мо граматику: картка, менеджер ╕ ман╕фест мають приймати т╕ сам╕ ID.
    Джерело правила одне - vy_package_id.PackageIdValid. }
  Result := PackageIdValid(Id);
end;

{ Арх╕ви в╕дкрива╓мо лише п╕сля lstat-перев╕рки: FIFO не ма╓ права зависити install/unpack. }
procedure RequireRegularInputFile(const Path, Purpose: string);
begin
  if not IsRegularFile(Path) then
    raise ENar.Create(Purpose + ' ма╓ бути звичайним файлом: ' + Path);
end;

{ Видаля╓ лише точний ID пакета з кореня сховища; назви шлях╕в ╕з вводу не приймаються. }
procedure RemoveInstalled(const PackageId, Root: string);
var
  StoreRoot, Dest, Dependents, Problem: string;
begin
  StoreRoot := NormalizeBazarRoot(Root, True);
  if not ValidInstallId(PackageId) then
    raise ENar.Create('недопустимий ID пакета: оч╕ку╓ться ╕м''я-верс╕я-7hex');
  Dest := StoreRoot + PackageId;
  if IsLink(Dest) then
    raise ENar.Create('в╕дмовлено: запис пакета ╓ символьним посиланням');
  if not DirectoryExists(Dest) then
    raise ENar.Create('встановлений пакет не знайдено: ' + PackageId);
  if not FindInstalledDependents(PackageId, StoreRoot, Dependents, Problem) then
    raise ENar.Create('не вдалося перев╕рити зворотн╕ залежност╕: ' + Problem);
  if Dependents <> '' then
    raise ENar.Create('пакет потр╕бен встановленим пакетам: ' + Dependents);
  RemoveTree(Dest);
  if DirectoryExists(Dest) or FileExists(Dest) or IsLink(Dest) then
    raise ENar.Create('не вдалось повн╕стю видалити пакет: ' + PackageId);
end;

function InstalledNarHash(const Dir: string): string;
begin
  if IsLink(Dir) or not DirectoryExists(Dir) then
    raise ENar.Create('шлях встановлення не ╓ звичайним каталогом пакета: ' + Dir);
  Result := NarHash(Dir);
end;

{ Не дов╕ря╓мо картц╕ пакета, доки сам каталог не дов╕в в╕дпов╕дн╕сть сво╓му ID. }
procedure RequirePackageContentId(const Dir, PackageId: string);
var
  ActualHash: string;
begin
  if not ValidInstallId(PackageId) then
    raise ENar.Create('недопустимий ID пакета для перев╕рки: ' + PackageId);
  ActualHash := InstalledNarHash(Dir);
  if Copy(ActualHash, 1, HashChars) <>
     Copy(PackageId, Length(PackageId) - HashChars + 1, HashChars) then
    raise ENar.Create('хеш вм╕сту пакета не зб╕га╓ться з ID ' + PackageId);
end;

{ Пор╕вню╓ встановлений каталог ╕з конкретним арх╕вом за повним SHA-256.
  Арх╕в ╓ еталоном лише тод╕, коли його отримано з дов╕реного джерела. }
procedure RequirePackageMatchesArchive(const Dir, ArchiveFile: string);
var
  F: TFileStream;
  PackageId, ArchiveName, ExpectedHash, ActualHash: string;
begin
  if IsLink(Dir) or not DirectoryExists(Dir) then
    raise ENar.Create('каталог пакета не знайдено або це символьне посилання: ' + Dir);
  RequireRegularInputFile(ArchiveFile, 'арх╕в для повно╖ перев╕рки');

  PackageId := ExtractFileName(ExcludeTrailingPathDelimiter(ExpandFileName(Dir)));
  if not ValidInstallId(PackageId) then
    raise ENar.Create('недопустимий ID пакета для перев╕рки: ' + PackageId);

  ArchiveName := ExtractFileName(ArchiveFile);
  if (Length(ArchiveName) > 4) and
     (LowerCase(Copy(ArchiveName, Length(ArchiveName) - 3, 4)) = '.nar') then
    Delete(ArchiveName, Length(ArchiveName) - 3, 4);
  if not ValidPackageName(ArchiveName) then
    raise ENar.Create('недопустиме ╕м''я арх╕ву для перев╕рки: ' + ArchiveName);

  F := TFileStream.Create(ArchiveFile, fmOpenRead or fmShareDenyWrite);
  try
    ExpectedHash := Sha256Stream(F);
  finally
    F.Free;
  end;
  ActualHash := InstalledNarHash(Dir);

  if ActualHash <> ExpectedHash then
    raise ENar.Create('повний SHA-256 встановленого пакета не зб╕га╓ться з арх╕вом');
  if PackageId <> ArchiveName + '-' + Copy(ExpectedHash, 1, HashChars) then
    raise ENar.Create('арх╕в не в╕дпов╕да╓ ╕мен╕ та ID встановленого пакета: ' + PackageId);
end;

{ Резерву╓мо власний staging-каталог атомарним CreateDir.
  Н╕коли не прибира╓мо перед цим каталог, який м╕г належати ╕ншому процесу. }
function CreateStageDir(const Parent, Prefix: string): string;
var
  Candidate: string;
  I: LongInt;
begin
  for I := 0 to 999 do
  begin
    Candidate := IncludeTrailingPathDelimiter(Parent) + Prefix + IntToStr(GetProcessID);
    if I > 0 then
      Candidate := Candidate + '-' + IntToStr(I);
{$IFDEF UNIX}
    { Private staging is established atomically; another UID cannot replace
      payload entries while Bazar is unpacking or validating the tree. }
    if fpMkdir(PChar(Candidate), &700) = 0 then
      Exit(Candidate);
{$ELSE}
    if CreateDir(Candidate) then
      Exit(Candidate);
{$ENDIF}
    if not (DirectoryExists(Candidate) or FileExists(Candidate) or IsLink(Candidate)) then
      raise ENar.Create('не вдалось зарезервувати staging-каталог: ' + Candidate);
  end;
  raise ENar.Create('не знайдено в╕льного staging-каталогу в ' + Parent);
end;

{ True: встановлено щойно; False: уже було (та сама папка за тим самим хешем). Dest поверта╓ шлях. }
{ Чита╓ файл ц╕лком; порожн╕й рядок ╕ False, якщо файла нема. }
function ReadWhole(const Path: string; out Text: string): Boolean;
var
  F: TFileStream;
{$IFDEF UNIX}
  St: Stat;
{$ENDIF}
begin
  Text := '';
{$IFDEF UNIX}
  { lstat distinguishes a missing path from FIFO/device/directory/symlink
    without opening it; non-regular metadata is a hard error, not "missing". }
  if fpLStat(Path, St) <> 0 then
    Exit(False);
  if not fpS_ISREG(St.st_mode) then
    raise ENar.Create('метадан╕ пакета мають бути звичайним файлом: ' + Path);
{$ELSE}
  if IsLink(Path) or DirectoryExists(Path) then
    raise ENar.Create('метадан╕ пакета мають бути звичайним файлом: ' + Path);
  if not FileExists(Path) then
    Exit(False);
{$ENDIF}
  Result := True;
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  try
    if F.Size > MaxPackageMetadataBytes then
      raise ENar.Create('файл метаданих пакета завеликий (понад 1 MiB): ' + Path);
    SetLength(Text, F.Size);
    if F.Size > 0 then
      F.ReadBuffer(Text[1], F.Size);
  finally
    F.Free;
  end;
end;

{ Перев╕ря╓ картку пакета правилами системи (vy_card). Пакет без картки це пакет без значка й в╕кон
  (наприклад, системний NAR з Guix): не помилка. Картка, що ╓, мусить бути правильною разом з╕ значком.
  True: картка ╓ й д╕йсна; False: картки нема. Нед╕йсна картка це ENar. }
function CheckCard(const Dir: string; out Title: string): Boolean;
var
  Text, Err: string;
  Card: TCard;
  Icon: TCardIcon;
begin
  Title := '';
  Result := ReadWhole(IncludeTrailingPathDelimiter(Dir) + 'package.card', Text);
  if not Result then
    Exit;
  { package.card is an external UTF-8 format; set its code page at this boundary. }
  SetCodePage(Text, 65001, False);
  if not CardParse(Text, Card, Err) then
    raise ENar.Create('package.card: ' + Err);
  if not ReadWhole(IncludeTrailingPathDelimiter(Dir) + Card.Icon, Text) then
    raise ENar.Create('package.card: нема╓ файла значка ' + Card.Icon);
  if not CardIconParse(Text, Icon, Err) then
    raise ENar.Create(Card.Icon + ': ' + Err);
  if Card.Run <> '' then
  begin
    if not IsRegularFile(IncludeTrailingPathDelimiter(Dir) + Card.Run) then
      raise ENar.Create('package.card: програма ма╓ бути звичайним файлом пакета: ' + Card.Run);
  end;
  Title := Card.Title + ' ' + Card.Version;
end;

procedure RequireDependencies(const PackageDir, PackageId, Root: string;
  CpuLevel: Byte);
var
  Missing, Cycle, Problem: string;
begin
  if DependencyStatusForCpuLevel(PackageDir, PackageId, Root, CpuLevel,
    Missing, Cycle, Problem) then
    Exit;
  if Problem <> '' then
    raise ENar.Create('не вдалося перев╕рити залежност╕: ' + Problem);
  if Cycle <> '' then
    raise ENar.Create('цикл╕чн╕ залежност╕: ' + Cycle);
  if Missing <> '' then
    raise ENar.Create('не встановлено залежност╕: ' + Missing);
end;

{ ╤нспекту╓мо арх╕в до вибору: NAR мусить в╕дтворюватися байт-у-байт, а картка - бути вал╕дною. }
procedure InspectNarCandidate(const NarFile: string; out Card: TCard;
  out HasCard: Boolean; out ArchiveHash: string);
var
  F: TFileStream;
  Stage, Payload, TreeHash, Heading, Text, Err: string;
begin
  if IsLink(NarFile) or not IsRegularFile(NarFile) then
    raise ENar.Create('вар╕ант NAR ма╓ бути звичайним файлом: ' + NarFile);
  F := TFileStream.Create(NarFile, fmOpenRead or fmShareDenyWrite);
  Stage := '';
  try
    ArchiveHash := Sha256Stream(F);
    F.Position := 0;
    Stage := CreateStageDir(GetTempDir, '.bazar-inspect-');
    Payload := IncludeTrailingPathDelimiter(Stage) + 'payload';
    NarUnpack(F, Payload);
    if IsLink(Payload) or not DirectoryExists(Payload) then
      raise ENar.Create('вар╕ант NAR не м╕стить звичайного каталогу');
    TreeHash := InstalledNarHash(Payload);
    if TreeHash <> ArchiveHash then
      raise ENar.Create('вар╕ант NAR не зб╕га╓ться з його розпакованим вм╕стом');
    HasCard := CheckCard(Payload, Heading);
    if HasCard then
    begin
      if not ReadWhole(IncludeTrailingPathDelimiter(Payload) + 'package.card', Text) then
        raise ENar.Create('package.card зник п╕д час ╕нспекц╕╖ NAR');
      if not CardParse(Text, Card, Err) then
        raise ENar.Create('package.card: ' + Err);
    end
    else
    begin
      Card.Id := '';
      Card.Version := '';
      Card.HardwareLevel := 1;
    end;
  finally
    if Stage <> '' then
      RemoveTree(Stage);
    F.Free;
  end;
end;

{ Вибира╓ найвищий hw, не вищий за можливост╕ CPU. Р╕вн╕ чисельно тотожн╕ WsmCpuLevel: 1..4. }
function SelectBestVariant(const VariantsDir, PackageStem: string; CpuLevel: Byte;
  out SelectedFile, SelectedHash: string; out SelectedLevel: Byte;
  out Reason: string): Boolean;
var
  SR: TSearchRec;
  Dir, Path, Hash: string;
  Card: TCard;
  HasCard, Found: Boolean;
  CandidateCount: LongInt;
  MinAbove: Byte;
  SeenLevel: array[1..4] of Boolean;
  LevelHashes: array[1..4] of string;
  LevelIndex: Byte;
begin
  Result := False;
  SelectedFile := '';
  SelectedHash := '';
  SelectedLevel := 0;
  Reason := '';
  for LevelIndex := Low(SeenLevel) to High(SeenLevel) do
  begin
    SeenLevel[LevelIndex] := False;
    LevelHashes[LevelIndex] := '';
  end;
  if (CpuLevel < 1) or (CpuLevel > 4) then
  begin
    Reason := 'р╕вень CPU ма╓ бути v1..v4';
    Exit;
  end;
  if IsLink(VariantsDir) or not DirectoryExists(VariantsDir) then
  begin
    Reason := 'теку вар╕ант╕в не знайдено або це символьне посилання: ' + VariantsDir;
    Exit;
  end;
  if not ValidPackageName(PackageStem) then
  begin
    Reason := 'недопустиме ╕м''я пакета: ' + PackageStem;
    Exit;
  end;
  Dir := IncludeTrailingPathDelimiter(ExpandFileName(VariantsDir));
  CandidateCount := 0;
  MinAbove := 0;
  Found := FindFirst(Dir + '*.nar', faAnyFile, SR) = 0;
  if not Found then
  begin
    Reason := 'у тец╕ вар╕ант╕в нема╓ файл╕в *.nar';
    Exit;
  end;
  try
    repeat
      if (SR.Name <> '.') and (SR.Name <> '..') then
      begin
        Path := Dir + SR.Name;
        if IsLink(Path) or not IsRegularFile(Path) then
          raise ENar.Create('вар╕ант не ╓ звичайним NAR-файлом: ' + Path);
        InspectNarCandidate(Path, Card, HasCard, Hash);
        Inc(CandidateCount);
        if not HasCard then
          raise ENar.Create('вар╕ант не ма╓ package.card: ' + Path);
        if Card.Id + '-' + Card.Version <> PackageStem then
          raise ENar.Create('вар╕ант належить ╕ншому пакету: ' +
            Card.Id + '-' + Card.Version + ', оч╕кувався ' + PackageStem);
        if (Card.HardwareLevel < 1) or (Card.HardwareLevel > 4) then
          raise ENar.Create('вар╕ант ма╓ недопустимий апаратний клас');
        { Виявля╓мо неоднозначн╕сть для ВС╤Х р╕вн╕в, а не лише для
          найкращого на поточному CPU. Результат не залежить в╕д порядку FindFirst. }
        if SeenLevel[Card.HardwareLevel] then
        begin
          if LevelHashes[Card.HardwareLevel] <> Hash then
            raise ENar.Create('неоднозначн╕ вар╕анти ' +
              CardHardwareLevelName(Card.HardwareLevel) + ': р╕зний вм╕ст для одного класу');
        end
        else
        begin
          SeenLevel[Card.HardwareLevel] := True;
          LevelHashes[Card.HardwareLevel] := Hash;
        end;
        if Card.HardwareLevel > CpuLevel then
        begin
          if (MinAbove = 0) or (Card.HardwareLevel < MinAbove) then
            MinAbove := Card.HardwareLevel;
        end
        else if Card.HardwareLevel > SelectedLevel then
        begin
          SelectedFile := Path;
          SelectedHash := Hash;
          SelectedLevel := Card.HardwareLevel;
        end;
      end;
    until FindNext(SR) <> 0;
  finally
    FindClose(SR);
  end;
  if CandidateCount = 0 then
  begin
    Reason := 'у тец╕ вар╕ант╕в нема╓ придатних NAR-файл╕в';
    Exit;
  end;
  if SelectedFile = '' then
  begin
    if MinAbove > 0 then
      Reason := 'для ' + PackageStem + ' нема╓ вар╕анта, сум╕сного з ' +
        CardHardwareLevelName(CpuLevel) + '; найнижчий наявний потребу╓ ' +
        CardHardwareLevelName(MinAbove)
    else
      Reason := 'для ' + PackageStem + ' не знайдено сум╕сного вар╕анта';
    Exit;
  end;
  Result := True;
end;

function InstallNarWithHardware(const NarFile, Root, WantHash: string;
  out Dest: string; const NarInfoPath, TrustedKeysDir: string;
  RequireSignature: Boolean; out SignerKeyName: string;
  CpuLevel: Byte; const PackageStemOverride: string): Boolean;
var
  F: TFileStream;
  StoreRoot, Name, Hash, Tmp, TmpRoot, Want, ExistingHash, Heading, InspectedHash: string;
  NarInfoText, NarInfoError, SignatureError: string;
  SignerKeyFingerprint, TrustError, PackageId: string;
  Card: TCard;
  HasCard: Boolean;
begin
  SignerKeyName := '';
  SignerKeyFingerprint := '';
  StoreRoot := NormalizeBazarRoot(Root, False);
  if (CpuLevel < 1) or (CpuLevel > 4) then
    raise ENar.Create('--cpu-level ма╓ бути v1..v4');
  if (TrustedKeysDir <> '') and (NarInfoPath = '') then
    raise ENar.Create('--trusted-keys потребу╓ --narinfo або .narinfo поруч ╕з NAR');
  if RequireSignature and ((NarInfoPath = '') or (TrustedKeysDir = '')) then
    raise ENar.Create('--require-signature потребу╓ narinfo та --trusted-keys');

  RequireRegularInputFile(NarFile, 'арх╕в пакета');
  InspectNarCandidate(NarFile, Card, HasCard, InspectedHash);
  if Card.HardwareLevel > CpuLevel then
    raise ENar.Create('пакет потребу╓ ' + CardHardwareLevelName(Card.HardwareLevel) +
      ', машина ма╓ лише ' + CardHardwareLevelName(CpuLevel));

  if PackageStemOverride <> '' then
    Name := PackageStemOverride
  else
  begin
    Name := ExtractFileName(NarFile);
    if (Length(Name) > 4) and (LowerCase(Copy(Name, Length(Name) - 3, 4)) = '.nar') then
      Name := Copy(Name, 1, Length(Name) - 4);
  end;
  if not ValidPackageName(Name) then
    raise ENar.Create('недопустиме ╕м''я пакета (л╕тери, цифри, . _ + -): ' + Name);
  if Length(Name) > CardPackageIdMax - HashChars - 1 then
    raise ENar.Create('╕м''я пакета завелике: ID перевищить ' +
      IntToStr(CardPackageIdMax) + ' символи');
  { Fill the intended ID before card identity validation. A rejected install
    still reports its exact destination, but never creates or publishes it. }
  Dest := StoreRoot + Name + '-' +
    Copy(InspectedHash, 1, HashChars);
  if HasCard and (Card.Id + '-' + Card.Version <> Name) then
    raise ENar.Create('╕м''я пакета не зб╕га╓ться з package.card: оч╕ку╓ться ' +
      Card.Id + '-' + Card.Version + ', отримано ' + Name);
  if (not HasCard) and (PackageStemOverride <> '') then
    raise ENar.Create('вар╕антний NAR зобов''язаний м╕стити package.card');

  F := TFileStream.Create(NarFile, fmOpenRead or fmShareDenyWrite);
  try
    Hash := Sha256Stream(F);
    if Hash <> InspectedHash then
      raise ENar.Create('арх╕в зм╕нився п╕сля ╕нспекц╕╖; повтор╕ть виб╕р вар╕анта');
    if NarInfoPath <> '' then
    begin
      if not ReadWhole(NarInfoPath, NarInfoText) then
        raise ENar.Create('narinfo не знайдено: ' + NarInfoPath);
      if not NarInfoMatches(NarInfoText, Hash, QWord(F.Size), NarInfoError) then
        raise ENar.Create('narinfo не п╕дтверджу╓ арх╕в: ' + NarInfoError);
      if HasSignatureField(RawByteString(NarInfoText)) then
      begin
        if TrustedKeysDir = '' then
          raise ENar.Create('narinfo ма╓ Signature, але --trusted-keys не задано');
        if not VerifyGuixNarInfoSignatureWithFingerprint(NarInfoText,
          TrustedKeysDir, SignerKeyName, SignerKeyFingerprint, SignatureError) then
          raise ENar.Create('п╕дпис narinfo не п╕дтверджено: ' + SignatureError);
      end
      else if RequireSignature then
        raise ENar.Create('narinfo не м╕стить обов''язкового поля Signature');
    end;
    Want := LowerCase(WantHash);
    if Want <> '' then
    begin
      if (Length(Want) < HashChars) or (not IsHex(Want)) then
        raise ENar.Create('--hash ма╓ бути щонайменше ' + IntToStr(HashChars) + ' hex-л╕тер');
      if Copy(Hash, 1, Length(Want)) <> Want then
        raise ENar.Create('хеш арх╕ву ' + Hash + ' не зб╕га╓ться з оч╕куваним ' + Want);
    end;
    Dest := StoreRoot + Name + '-' + Copy(Hash, 1, HashChars);
    if IsLink(Dest) or FileExists(Dest) then
      raise ENar.Create('шлях встановлення зайнятий не-каталогом пакета: ' + Dest);
    if DirectoryExists(Dest) then
    begin
      ExistingHash := InstalledNarHash(Dest);
      if ExistingHash <> Hash then
        raise ENar.Create('наявний пакет ма╓ ╕нший вм╕ст: кол╕з╕я короткого хеша або зм╕нен╕ файли');
      CheckCard(Dest, Heading);
      PackageId := ExtractFileName(ExcludeTrailingPathDelimiter(Dest));
      RequireDependencies(Dest, PackageId, StoreRoot, CpuLevel);
      if SignerKeyName <> '' then
        if not WritePackageTrustReceipt(StoreRoot, PackageId, Hash, SignerKeyName,
          SignerKeyFingerprint, TrustError) then
          raise ENar.Create('пакет перев╕рено, але receipt п╕дпису не збережено: ' + TrustError);
      Exit(False);
    end;
    if not ForceDirectories(StoreRoot) then
      raise ENar.Create('не вдалось створити сховище ' + Root);
    TmpRoot := CreateStageDir(StoreRoot, '.bazar-stage-');
    Tmp := IncludeTrailingPathDelimiter(TmpRoot) + 'payload';
    F.Position := 0;
    try
      NarUnpack(F, Tmp);
      ExistingHash := InstalledNarHash(Tmp);
      if ExistingHash <> Hash then
        raise ENar.Create('розпаковане дерево не зб╕га╓ться з SHA-256 вх╕дного NAR');
      CheckCard(Tmp, Heading);
      RequireDependencies(Tmp, ExtractFileName(ExcludeTrailingPathDelimiter(Dest)), StoreRoot, CpuLevel);
      if not RenameFile(Tmp, Dest) then
      begin
        if IsLink(Dest) or not DirectoryExists(Dest) then
          raise ENar.Create('не вдалось поставити пакет на м╕сце: ' + Dest);
        if InstalledNarHash(Dest) <> Hash then
          raise ENar.Create('паралельно встановлений пакет ма╓ ╕нший вм╕ст: ' + Dest);
        CheckCard(Dest, Heading);
        PackageId := ExtractFileName(ExcludeTrailingPathDelimiter(Dest));
        RequireDependencies(Dest, PackageId, StoreRoot, CpuLevel);
        if SignerKeyName <> '' then
          if not WritePackageTrustReceipt(StoreRoot, PackageId, Hash, SignerKeyName,
            SignerKeyFingerprint, TrustError) then
            raise ENar.Create('пакет уже встановлено, але receipt п╕дпису не збережено: ' + TrustError);
        RemoveTree(TmpRoot);
        Exit(False);
      end;
      RemoveTree(TmpRoot);
    except
      RemoveTree(TmpRoot);
      raise;
    end;
  finally
    F.Free;
  end;
  if SignerKeyName <> '' then
  begin
    PackageId := ExtractFileName(ExcludeTrailingPathDelimiter(Dest));
    if not WritePackageTrustReceipt(StoreRoot, PackageId, Hash, SignerKeyName,
      SignerKeyFingerprint, TrustError) then
      raise ENar.Create('пакет встановлено, але receipt п╕дпису не збережено: ' + TrustError);
  end;
  Result := True;
end;

{ Зворотна сум╕сн╕сть локальних виклик╕в: базовий клас v1, без зм╕н у старих тестах. }
function InstallNarWithTrust(const NarFile, Root, WantHash: string;
  out Dest: string; const NarInfoPath, TrustedKeysDir: string;
  RequireSignature: Boolean; out SignerKeyName: string): Boolean;
begin
  Result := InstallNarWithHardware(NarFile, Root, WantHash, Dest,
    NarInfoPath, TrustedKeysDir, RequireSignature, SignerKeyName, 1, '');
end;

function InstallNar(const NarFile, Root, WantHash: string; out Dest: string): Boolean;
var
  SignerKeyName: string;
begin
  Result := InstallNarWithTrust(NarFile, Root, WantHash, Dest,
    '', '', False, SignerKeyName);
end;

{ Розпакову╓мо в приватний staging-каталог ╕ публ╕ку╓мо лише повне дерево. }
procedure UnpackNarSafely(S: TStream; const DestPath: string);
var
  Dest, Parent, Stage, Payload, ArchiveHash, UnpackedHash: string;
begin
  Dest := ExpandFileName(DestPath);
  if IsLink(Dest) or DirectoryExists(Dest) or FileExists(Dest) then
    raise ENar.Create('призначення вже ╕сну╓, не перезаписую: ' + Dest);
  Parent := ExtractFileDir(Dest);
  if Parent = '' then
    Parent := GetCurrentDir;
  if not ForceDirectories(Parent) then
    raise ENar.Create('не вдалось створити батьк╕вський каталог: ' + Parent);
  Stage := CreateStageDir(Parent, '.bazar-unpack-');
  Payload := IncludeTrailingPathDelimiter(Stage) + 'payload';
  try
    S.Position := 0;
    ArchiveHash := Sha256Stream(S);
    S.Position := 0;
    NarUnpack(S, Payload);
    if IsLink(Payload) or not DirectoryExists(Payload) then
      raise ENar.Create('арх╕в не м╕стить звичайного каталогу верхнього р╕вня');
    UnpackedHash := InstalledNarHash(Payload);
    if UnpackedHash <> ArchiveHash then
      raise ENar.Create('розпаковане дерево не зб╕га╓ться з SHA-256 вх╕дного NAR');
    if IsLink(Dest) or DirectoryExists(Dest) or FileExists(Dest) then
      raise ENar.Create('призначення з''явилось п╕д час розпакування: ' + Dest);
    if not RenameFile(Payload, Dest) then
      raise ENar.Create('не вдалось опубл╕кувати розпакований каталог: ' + Dest);
  finally
    { Payload п╕сля усп╕ху вже перейменовано; п╕сля помилки тут лиша╓ться
      лише наш приватний stage, який безпечно прибрати. }
    RemoveTree(Stage);
  end;
end;

{ Створю╓ арх╕в окремо й публ╕ку╓ його лише п╕сля повного запису. }
procedure PackNarSafely(const SourceDir, ArchivePath: string);
var
  Dest, Parent, Stage, Payload: string;
  F: TFileStream;
begin
  if IsLink(SourceDir) or not DirectoryExists(SourceDir) then
    raise ENar.Create('джерело пакування ма╓ бути звичайним каталогом: ' + SourceDir);
  Dest := ExpandFileName(ArchivePath);
  if IsLink(Dest) or FileExists(Dest) or DirectoryExists(Dest) then
    raise ENar.Create('арх╕в уже ╕сну╓, не перезаписую: ' + Dest);
  Parent := ExtractFileDir(Dest);
  if Parent = '' then
    Parent := GetCurrentDir;
  if not ForceDirectories(Parent) then
    raise ENar.Create('не вдалось створити батьк╕вський каталог: ' + Parent);
  Stage := CreateStageDir(Parent, '.bazar-pack-');
  Payload := IncludeTrailingPathDelimiter(Stage) + 'payload.nar';
  try
    F := TFileStream.Create(Payload, fmCreate);
    try
      NarPack(SourceDir, F);
    finally
      F.Free;
    end;
    if IsLink(Dest) or FileExists(Dest) or DirectoryExists(Dest) then
      raise ENar.Create('призначення з''явилось п╕д час пакування: ' + Dest);
    if not RenameFile(Payload, Dest) then
      raise ENar.Create('не вдалось опубл╕кувати арх╕в: ' + Dest);
  finally
    RemoveTree(Stage);
  end;
end;

procedure ListBazar(const Root: string; ShowTrust: Boolean);
var
  SR: TSearchRec;
  L: TStringList;
  I: Integer;
  StoreRoot, PackageDir, SignerKeyName, SignerKeyFingerprint, TrustError: string;
begin
  StoreRoot := NormalizeBazarRoot(Root, False);
  L := TStringList.Create;
  try
    if DirectoryExists(StoreRoot) and
       (FindFirst(StoreRoot + '*', faDirectory, SR) = 0) then
    begin
      repeat
        if (SR.Name <> '.') and (SR.Name <> '..') and (SR.Name <> '') and
           (SR.Name[1] <> '.') and ((SR.Attr and faDirectory) <> 0) and
           ValidInstallId(SR.Name) then
        begin
          PackageDir := StoreRoot + SR.Name;
          if not IsLink(PackageDir) and DirectoryExists(PackageDir) then
            L.Add(SR.Name);
        end;
      until FindNext(SR) <> 0;
      FindClose(SR);
    end;
    L.Sort;
    for I := 0 to L.Count - 1 do
    begin
      if not ShowTrust then
      begin
        WriteLn(L[I]);
        Continue;
      end;
      PackageDir := StoreRoot + L[I];
      if ReadPackageTrustReceiptForDir(StoreRoot, L[I], PackageDir,
        SignerKeyName, SignerKeyFingerprint, TrustError) then
        WriteLn(L[I], ' - п╕дписав: ', SignerKeyName,
          ' (SHA-256 ключа ', SignerKeyFingerprint, ')')
      else if TrustError <> '' then
        WriteLn(L[I], ' - п╕дпис не п╕дтверджено: ', TrustError)
      else
        WriteLn(L[I], ' - п╕дпис не заф╕ксовано');
    end;
  finally
    L.Free;
  end;
end;


function BazarManagerList(const Root: string; out Items: TBazarInstalledPackages;
  out Truncated: Boolean; out ErrorText: string): Boolean;
const
  PackageListMax = 256;
var
  SR: TSearchRec;
  Names: TStringList;
  I, N: LongInt;
  StoreRoot, Dir, Utf8Title: string;
  CardTitleUtf8, Detail: UTF8String;
  Title, Summary: TKoi8UString;
begin
  SetLength(Items, 0);
  Truncated := False;
  ErrorText := '';
  Result := False;
  Names := TStringList.Create;
  try
    try
      StoreRoot := NormalizeBazarRoot(Root, False);
      if not DirectoryExists(StoreRoot) then
      begin
        Result := True;
        Exit;
      end;
      if FindFirst(StoreRoot + '*', faDirectory, SR) = 0 then
      begin
        try
          repeat
            { Каталог ╓ пакетом лише тод╕, коли його ╕м'я в╕дпов╕да╓ сп╕льн╕й граматиц╕ ID. }
            if (SR.Name <> '.') and (SR.Name <> '..') and (SR.Name <> '') and
               (SR.Name[1] <> '.') and ((SR.Attr and faDirectory) <> 0) and
               ValidInstallId(SR.Name) then
            begin
              Dir := StoreRoot + SR.Name;
              if not IsLink(Dir) and DirectoryExists(Dir) then
                Names.Add(SR.Name);
            end;
          until FindNext(SR) <> 0;
        finally
          FindClose(SR);
        end;
      end;
      Names.Sort;
      N := Names.Count;
      if N > PackageListMax then
      begin
        N := PackageListMax;
        Truncated := True;
      end;
      SetLength(Items, N);
      for I := 0 to N - 1 do
      begin
        Items[I].Id := Names[I];
        Dir := StoreRoot + Names[I];
        Utf8Title := '';
        Title := '';
        Summary := '';
        try
          if CheckCard(Dir, Utf8Title) then
          begin
            SetCodePage(Utf8Title, 65001, False);
            CardTitleUtf8 := Utf8Title;
            if not TryEncodeKoi8U(CardTitleUtf8, Title) then
              raise ENar.Create('KOI8-U cannot represent every package title character');
            Detail := Utf8FromCodePoints([$041A, $0430, $0440, $0442, $043A, $0430, $0020,
              $0434, $0456, $0439, $0441, $043D, $0430, $003A, $0020]) +
              BazarKoi8UToUtf8(Title);
          end
          else
            Detail := Utf8FromCodePoints([$041D, $0435, $043C, $0430, $0454, $0020]) +
              'package.card';
        except
          on E: Exception do
          begin
            Title := '';
            Detail := Utf8FromCodePoints([$041A, $0430, $0440, $0442, $043A, $0430, $002F,
              $0437, $043D, $0430, $0447, $043E, $043A, $003A, $0020,
              $043F, $043E, $043C, $0438, $043B, $043A, $0430]) +
              UTF8String(E.Message);
          end;
        end;
        if not TryEncodeKoi8U(Detail, Summary) then
          Summary := 'KOI8-U summary unavailable';
        Items[I].Title := Title;
        Items[I].Summary := Summary;
      end;
      Result := True;
    except
      on E: Exception do
      begin
        ErrorText := E.Message;
        Result := False;
      end;
    end;
  finally
    Names.Free;
  end;
end;

function BazarManagerInstall(const NarFile, Root, WantHash, NarInfoPath,
  TrustedKeysDir: string; RequireSignature: Boolean; CpuLevel: Byte;
  const PackageStemOverride: string; out Dest, SignerName,
  ErrorText: string): TBazarOperationState;
var
  Fresh: Boolean;
begin
  Dest := '';
  SignerName := '';
  ErrorText := '';
  try
    Fresh := InstallNarWithHardware(NarFile, Root, WantHash, Dest,
      NarInfoPath, TrustedKeysDir, RequireSignature, SignerName,
      CpuLevel, PackageStemOverride);
    if Fresh then
      Result := bosChanged
    else
      Result := bosUnchanged;
  except
    on E: Exception do
    begin
      ErrorText := E.Message;
      Result := bosFailed;
    end;
  end;
end;

function BazarManagerRemove(const PackageId, Root: string;
  out ErrorText: string): Boolean;
begin
  ErrorText := '';
  try
    RemoveInstalled(PackageId, Root);
    Result := True;
  except
    on E: Exception do
    begin
      ErrorText := E.Message;
      Result := False;
    end;
  end;
end;

function BazarManagerTrust(const PackageId, Root: string;
  out SignerName, SignerFingerprint, ErrorText: string): Boolean;
var
  StoreRoot, PackagePath: string;
begin
  Result := False;
  SignerName := '';
  SignerFingerprint := '';
  ErrorText := '';
  try
    StoreRoot := NormalizeBazarRoot(Root, True);
    if not ValidInstallId(PackageId) then
      raise ENar.Create('нед╕йсний ID пакета для читання trust receipt');
    PackagePath := StoreRoot + PackageId;
    if IsLink(PackagePath) or not DirectoryExists(PackagePath) then
      raise ENar.Create('встановлений пакет не знайдено або це символьне посилання: ' + PackageId);
    Result := ReadPackageTrustReceiptForDir(StoreRoot, PackageId, PackagePath,
      SignerName, SignerFingerprint, ErrorText);
  except
    on E: Exception do
    begin
      SignerName := '';
      SignerFingerprint := '';
      ErrorText := E.Message;
      Result := False;
    end;
  end;
end;


function BazarManagerVerify(const PackageDir, Root, ArchivePath: string;
  out Summary, SignerName, SignerFingerprint, ErrorText: string): Boolean;
var
  StoreRoot, PackagePath, PackageParent, PackageId,
  Heading, Missing, Cycle, Problem, TrustError: string;
begin
  Summary := '';
  SignerName := '';
  SignerFingerprint := '';
  ErrorText := '';
  try
    StoreRoot := NormalizeBazarRoot(Root, True);
    PackagePath := ExcludeTrailingPathDelimiter(ExpandFileName(PackageDir));
    if IsLink(PackagePath) or not DirectoryExists(PackagePath) then
      raise ENar.Create('каталог пакета не знайдено або це символьне посилання: ' + PackageDir);
    PackageParent := IncludeTrailingPathDelimiter(ExtractFileDir(PackagePath));
    if PackageParent <> StoreRoot then
      raise ENar.Create('пакет ма╓ бути безпосередн╕м доч╕рн╕м каталогом кореня Bazar');
    PackageId := ExtractFileName(PackagePath);
    if ArchivePath <> '' then
      RequirePackageMatchesArchive(PackagePath, ArchivePath)
    else
      RequirePackageContentId(PackagePath, PackageId);

    if CheckCard(PackagePath, Heading) then
      Summary := 'Картка д╕йсна: ' + Heading
    else
      Summary := 'Пакет без package.card.';
    if not DependencyStatus(PackagePath, PackageId, StoreRoot, Missing, Cycle, Problem) then
    begin
      if Problem <> '' then
        raise ENar.Create('не вдалося перев╕рити залежност╕: ' + Problem);
      if Cycle <> '' then
        raise ENar.Create('цикл╕чн╕ залежност╕: ' + Cycle);
      raise ENar.Create('браку╓ залежностей: ' + Missing);
    end;

    if ReadPackageTrustReceiptForDir(StoreRoot, PackageId, PackagePath,
      SignerName, SignerFingerprint, TrustError) then
      Summary := Summary + '; п╕дпис п╕дтверджено: ' + SignerName
    else if TrustError <> '' then
      raise ENar.Create('запис дов╕ри нед╕йсний: ' + TrustError)
    else
      Summary := Summary + '; п╕дпис не заф╕ксовано';
    Summary := Summary + '; SHA-256 вм╕сту зб╕га╓ться з ID';
    if ArchivePath <> '' then
      Summary := Summary + ' та з арх╕вом';
    Result := True;
  except
    on E: Exception do
    begin
      ErrorText := E.Message;
      Result := False;
    end;
  end;
end;

function BazarManagerGcPreview(const Root: string; out Report,
  ErrorText: string): Boolean;
var
  StoreRoot: string;
begin
  { Нема╓ ратиф╕ковано╖ пол╕тики package roots: пакет без reverse dependents
    може бути саме тим пакетом, який людина встановила навмисно. Н╕чого не
    познача╓мо сиротою й н╕чого не видаля╓мо, доки критер╕й не визначений.
    Нав╕ть dry-run спочатку перев╕ря╓ той самий root boundary, що й install,
    remove та verify: некоректне або symlink-сховище не ╓ вал╕дною ц╕ллю. }
  Report := '';
  ErrorText := '';
  Result := False;
  try
    StoreRoot := NormalizeBazarRoot(Root, False);
    Report := 'Автоматичний GC заблоковано: не визначено явн╕ коренев╕ пакети. ' +
      'Кор╕нь: ' + StoreRoot + '. ' +
      'Жоден пакет не позначено кандидатом. Жоден файл не зм╕нено.';
  except
    on E: Exception do
    begin
      Report := 'GC не виконано: кор╕нь сховища в╕дхилено.';
      ErrorText := E.Message;
    end;
  end;
end;

end.
