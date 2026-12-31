{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Спільний Bazar manager API.
  Імплементацію без копій перенесено з bazar.pas; CLI та вікно Packages
  користуються одними NAR/hash/dependency/signature операціями.
  Режим fpc: жодних винятків. Кожна операція, що може відмовити, повертає
  False і текст відмови в Err; рядкові функції повертають '' і текст в Err.
}
unit bazar_manager;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

uses
  SysUtils, Classes{$IFDEF UNIX}, BaseUnix{$ENDIF},
  bazar_hex, bazar_nar, bazar_sha256, bazar_dependencies, bazar_narinfo,
  bazar_guix_signature, bazar_trust_store, bazar_trust_bridge,
  { vy_card лишається заради картки (TCard, CardParse); граматику ID пакета
    менеджер бере напряму з vy_package_id. }
  vy_card, vy_package_id;

const
  HashChars = 7;
  MaxPackageMetadataBytes = 1024 * 1024;

type
  TBazarOperationState = (bosFailed, bosChanged, bosUnchanged);

  TBazarInstalledPackage = record
    Id: string;
    Title: string;
    Summary: string;
  end;
  TBazarInstalledPackages = array of TBazarInstalledPackage;

{ Публічний низькорівневий API, який використовує чинний CLI self-test. }
function IsHex(const T: string): Boolean;
function ValidPackageName(const N: string): Boolean;
function CreateStageDir(const Parent, Prefix: string; var Err: string): string;
function ValidInstallId(const Id: string): Boolean;
function RequireRegularInputFile(const Path, Purpose: string;
  var Err: string): Boolean;
function RemoveInstalled(const PackageId, Root: string; var Err: string): Boolean;
function RequirePackageContentId(const Dir, PackageId: string;
  var Err: string): Boolean;
function RequirePackageMatchesArchive(const Dir, ArchiveFile: string;
  var Err: string): Boolean;
function ReadWhole(const Path: string; var Text: string; var Err: string): Boolean;
function CheckCard(const Dir: string; var Title: string; var Err: string): Boolean;
function InspectNarCandidate(const NarFile: string; var Card: TCard;
  var HasCard: Boolean; var ArchiveHash: string; var Err: string): Boolean;
function SelectBestVariant(const VariantsDir, PackageStem: string; CpuLevel: Byte;
  var SelectedFile, SelectedHash: string; var SelectedLevel: Byte;
  var Reason: string; var Err: string): Boolean;
function InstallNarWithHardware(const NarFile, Root, WantHash: string;
  var Dest: string; const NarInfoPath, TrustedKeysDir: string;
  RequireSignature: Boolean; var SignerKeyName: string;
  CpuLevel: Byte; const PackageStemOverride: string;
  var Err: string): Boolean;
function InstallNarWithTrust(const NarFile, Root, WantHash: string;
  var Dest: string; const NarInfoPath, TrustedKeysDir: string;
  RequireSignature: Boolean; var SignerKeyName: string;
  var Err: string): Boolean;
function InstallNar(const NarFile, Root, WantHash: string; var Dest: string;
  var Err: string): Boolean;
function UnpackNarSafely(S: TStream; const DestPath: string;
  var Err: string): Boolean;
function PackNarSafely(const SourceDir, ArchivePath: string;
  var Err: string): Boolean;
function ListBazar(const Root: string; ShowTrust: Boolean;
  var Err: string): Boolean;
function BazarManagerList(const Root: string; var Items: TBazarInstalledPackages;
  var Truncated: Boolean; var ErrorText: string): Boolean;

{ UI-facing wrappers: they convert errors into visible status strings. }
function BazarManagerInstall(const NarFile, Root, WantHash, NarInfoPath,
  TrustedKeysDir: string; RequireSignature: Boolean; CpuLevel: Byte;
  const PackageStemOverride: string; var Dest, SignerName,
  ErrorText: string): TBazarOperationState;
function BazarManagerRemove(const PackageId, Root: string;
  var ErrorText: string): Boolean;
function BazarManagerTrust(const PackageId, Root: string;
  var SignerName, SignerFingerprint, ErrorText: string): Boolean;

function BazarManagerVerify(const PackageDir, Root, ArchivePath: string;
  var Summary, SignerName, SignerFingerprint, ErrorText: string): Boolean;
function BazarManagerGcPreview(const Root: string; var Report,
  ErrorText: string): Boolean;

implementation

{ Normalize the package-store path before any operation which can read, write
  or delete package data. A trailing separator must not hide a symlink root. }
function RequireNoSymlinkPathComponents(const Path, Purpose: string;
  var Err: string): Boolean;
var
  TargetPath, CurrentPath, ParentPath: string;
begin
  Err := '';
  RequireNoSymlinkPathComponents := True;
  if Path = '' then
  begin
    Err := Purpose + ': шлях не задано';
    Exit(False);
  end;
  TargetPath := ExcludeTrailingPathDelimiter(ExpandFileName(Path));
  if TargetPath = '' then
    TargetPath := PathDelim;
  CurrentPath := TargetPath;
  while CurrentPath <> '' do
  begin
    if PathExistsNoFollow(CurrentPath) then
    begin
      if IsLink(CurrentPath) then
      begin
        Err := Purpose + ' не може бути символьним посиланням: ' + CurrentPath;
        Exit(False);
      end;
      if (CurrentPath <> TargetPath) and not DirectoryExists(CurrentPath) then
      begin
        Err := Purpose + ' має компонент, який не є каталогом: ' + CurrentPath;
        Exit(False);
      end;
    end;
    ParentPath := ExtractFileDir(CurrentPath);
    if (ParentPath = '') or (ParentPath = CurrentPath) then
      Break;
    CurrentPath := ParentPath;
  end;
end;

function NormalizeBazarRoot(const Root: string; RequireExisting: Boolean;
  var Err: string): string;
var
  Probe: string;
begin
  Err := '';
  NormalizeBazarRoot := '';
  if Trim(Root) = '' then
  begin
    Err := 'не задано корінь сховища';
    Exit;
  end;
  Probe := ExpandFileName(Root);
  Probe := ExcludeTrailingPathDelimiter(Probe);
  if Probe = '' then
    Probe := PathDelim;
  if not RequireNoSymlinkPathComponents(Probe, 'корінь сховища', Err) then
    Exit;
  if IsLink(Probe) then
  begin
    Err := 'корінь сховища не може бути символьним посиланням';
    Exit;
  end;
  if PathExistsNoFollow(Probe) and not DirectoryExists(Probe) then
  begin
    Err := 'корінь сховища існує, але не є каталогом';
    Exit;
  end;
  if RequireExisting and not DirectoryExists(Probe) then
  begin
    Err := 'каталог сховища не знайдено: ' + Probe;
    Exit;
  end;
  NormalizeBazarRoot := IncludeTrailingPathDelimiter(Probe);
end;

function ValidPackageName(const N: string): Boolean;
var
  I: LongInt;
begin
  ValidPackageName := (N <> '') and (N[1] <> '.');
  for I := 1 to Length(N) do
    if not (N[I] in ['a'..'z', 'A'..'Z', '0'..'9', '.', '_', '+', '-']) then
      ValidPackageName := False;
end;

function IsHex(const T: string): Boolean;
begin
  { Множина й перевірка - в одному місці (bazar_hex), щоб чотири модулі
    Базара не тримали чотири майже однакові цикли. }
  IsHex := IsHexLower(T);
end;

function ValidInstallId(const Id: string): Boolean;
begin
  { Не дублюємо граматику: картка, менеджер і маніфест мають приймати ті самі ID.
    Джерело правила одне - vy_package_id.PackageIdValid. }
  ValidInstallId := PackageIdValid(Id);
end;

{ Архіви відкриваємо лише після lstat-перевірки: FIFO не має права зависити install/unpack. }
function RequireRegularInputFile(const Path, Purpose: string;
  var Err: string): Boolean;
begin
  Err := '';
  RequireRegularInputFile := True;
  if not IsRegularFile(Path) then
  begin
    Err := Purpose + ' має бути звичайним файлом: ' + Path;
    Exit(False);
  end;
end;

{ Видаляє лише точний ID пакета з кореня сховища; назви шляхів із вводу не приймаються. }
function RemoveInstalled(const PackageId, Root: string; var Err: string): Boolean;
var
  StoreRoot, Dest, Dependents, Problem: string;
begin
  Err := '';
  RemoveInstalled := True;
  StoreRoot := NormalizeBazarRoot(Root, True, Err);
  if Err <> '' then
  begin
    RemoveInstalled := False;
    Exit;
  end;
  if not ValidInstallId(PackageId) then
  begin
    Err := 'недопустимий ID пакета: очікується ім''я-версія-7hex';
    RemoveInstalled := False;
    Exit;
  end;
  Dest := StoreRoot + PackageId;
  if IsLink(Dest) then
  begin
    Err := 'відмовлено: запис пакета є символьним посиланням';
    RemoveInstalled := False;
    Exit;
  end;
  if not DirectoryExists(Dest) then
  begin
    Err := 'встановлений пакет не знайдено: ' + PackageId;
    RemoveInstalled := False;
    Exit;
  end;
  if not FindInstalledDependents(PackageId, StoreRoot, Dependents, Problem) then
  begin
    Err := 'не вдалося перевірити зворотні залежності: ' + Problem;
    RemoveInstalled := False;
    Exit;
  end;
  if Dependents <> '' then
  begin
    Err := 'пакет потрібен встановленим пакетам: ' + Dependents;
    RemoveInstalled := False;
    Exit;
  end;
  RemoveTree(Dest);
  if DirectoryExists(Dest) or FileExists(Dest) or IsLink(Dest) then
  begin
    Err := 'не вдалось повністю видалити пакет: ' + PackageId;
    RemoveInstalled := False;
    Exit;
  end;
end;

function InstalledNarHash(const Dir: string; var Err: string): string;
var
  HashErr: string;
begin
  Err := '';
  InstalledNarHash := '';
  if IsLink(Dir) or not DirectoryExists(Dir) then
  begin
    Err := 'шлях встановлення не є звичайним каталогом пакета: ' + Dir;
    Exit;
  end;
  InstalledNarHash := NarHash(Dir, HashErr);
  if HashErr <> '' then
  begin
    InstalledNarHash := '';
    Err := HashErr;
    Exit;
  end;
end;

{ Не довіряємо картці пакета, доки сам каталог не довів відповідність своєму ID. }
function RequirePackageContentId(const Dir, PackageId: string;
  var Err: string): Boolean;
var
  ActualHash: string;
begin
  Err := '';
  RequirePackageContentId := True;
  if not ValidInstallId(PackageId) then
  begin
    Err := 'недопустимий ID пакета для перевірки: ' + PackageId;
    RequirePackageContentId := False;
    Exit;
  end;
  ActualHash := InstalledNarHash(Dir, Err);
  if Err <> '' then
  begin
    RequirePackageContentId := False;
    Exit;
  end;
  if Copy(ActualHash, 1, HashChars) <>
     Copy(PackageId, Length(PackageId) - HashChars + 1, HashChars) then
  begin
    Err := 'хеш вмісту пакета не збігається з ID ' + PackageId;
    RequirePackageContentId := False;
    Exit;
  end;
end;

{ Порівнює встановлений каталог із конкретним архівом за повним SHA-256.
  Архів є еталоном лише тоді, коли його отримано з довіреного джерела. }
function RequirePackageMatchesArchive(const Dir, ArchiveFile: string;
  var Err: string): Boolean;
var
  F: TFileStream;
  PackageId, ArchiveName, ExpectedHash, ActualHash: string;
begin
  Err := '';
  RequirePackageMatchesArchive := True;
  if IsLink(Dir) or not DirectoryExists(Dir) then
  begin
    Err := 'каталог пакета не знайдено або це символьне посилання: ' + Dir;
    RequirePackageMatchesArchive := False;
    Exit;
  end;
  if not RequireRegularInputFile(ArchiveFile, 'архів для повної перевірки', Err) then
  begin
    RequirePackageMatchesArchive := False;
    Exit;
  end;

  PackageId := ExtractFileName(ExcludeTrailingPathDelimiter(ExpandFileName(Dir)));
  if not ValidInstallId(PackageId) then
  begin
    Err := 'недопустимий ID пакета для перевірки: ' + PackageId;
    RequirePackageMatchesArchive := False;
    Exit;
  end;

  ArchiveName := ExtractFileName(ArchiveFile);
  if (Length(ArchiveName) > 4) and
     (LowerCase(Copy(ArchiveName, Length(ArchiveName) - 3, 4)) = '.nar') then
    Delete(ArchiveName, Length(ArchiveName) - 3, 4);
  if not ValidPackageName(ArchiveName) then
  begin
    Err := 'недопустиме ім''я архіву для перевірки: ' + ArchiveName;
    RequirePackageMatchesArchive := False;
    Exit;
  end;

  F := TFileStream.Create(ArchiveFile, fmOpenRead or fmShareDenyWrite);
  ExpectedHash := Sha256Stream(F);
  F.Free;
  ActualHash := InstalledNarHash(Dir, Err);
  if Err <> '' then
  begin
    RequirePackageMatchesArchive := False;
    Exit;
  end;

  if ActualHash <> ExpectedHash then
  begin
    Err := 'повний SHA-256 встановленого пакета не збігається з архівом';
    RequirePackageMatchesArchive := False;
    Exit;
  end;
  if PackageId <> ArchiveName + '-' + Copy(ExpectedHash, 1, HashChars) then
  begin
    Err := 'архів не відповідає імені та ID встановленого пакета: ' + PackageId;
    RequirePackageMatchesArchive := False;
    Exit;
  end;
end;

{ Резервуємо власний staging-каталог атомарним CreateDir.
  Ніколи не прибираємо перед цим каталог, який міг належати іншому процесу. }
function CreateStageDir(const Parent, Prefix: string; var Err: string): string;
var
  Candidate: string;
  I: LongInt;
begin
  Err := '';
  CreateStageDir := '';
  for I := 0 to 999 do
  begin
    Candidate := IncludeTrailingPathDelimiter(Parent) + Prefix + IntToStr(GetProcessID);
    if I > 0 then
      Candidate := Candidate + '-' + IntToStr(I);
{$IFDEF UNIX}
    { Private staging is established atomically; another UID cannot replace
      payload entries while Bazar is unpacking or validating the tree. }
    if fpMkdir(PChar(Candidate), &700) = 0 then
    begin
      CreateStageDir := Candidate;
      Exit;
    end;
{$ELSE}
    if CreateDir(Candidate) then
    begin
      CreateStageDir := Candidate;
      Exit;
    end;
{$ENDIF}
    if not (DirectoryExists(Candidate) or FileExists(Candidate) or IsLink(Candidate)) then
    begin
      Err := 'не вдалось зарезервувати staging-каталог: ' + Candidate;
      Exit;
    end;
  end;
  Err := 'не знайдено вільного staging-каталогу в ' + Parent;
end;

{ True: встановлено щойно; False: уже було (та сама папка за тим самим хешем). Dest повертає шлях. }
{ Читає файл цілком; порожній рядок і False, якщо файла нема. }
function ReadWhole(const Path: string; var Text: string; var Err: string): Boolean;
var
  F: TFileStream;
{$IFDEF UNIX}
  St: Stat;
{$ENDIF}
begin
  Err := '';
  Text := '';
  ReadWhole := False;
{$IFDEF UNIX}
  { lstat distinguishes a missing path from FIFO/device/directory/symlink
    without opening it; non-regular metadata is a hard error, not "missing". }
  if fpLStat(Path, St) <> 0 then
    Exit;
  if not fpS_ISREG(St.st_mode) then
  begin
    Err := 'метадані пакета мають бути звичайним файлом: ' + Path;
    Exit;
  end;
{$ELSE}
  if IsLink(Path) or DirectoryExists(Path) then
  begin
    Err := 'метадані пакета мають бути звичайним файлом: ' + Path;
    Exit;
  end;
  if not FileExists(Path) then
    Exit;
{$ENDIF}
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  if F.Size > MaxPackageMetadataBytes then
  begin
    F.Free;
    Err := 'файл метаданих пакета завеликий (понад 1 MiB): ' + Path;
    Exit;
  end;
  SetLength(Text, F.Size);
  if F.Size > 0 then
    F.ReadBuffer(Text[1], F.Size);
  F.Free;
  ReadWhole := True;
end;

{ Перевіряє картку пакета правилами системи (vy_card). Пакет без картки це пакет без значка й вікон
  (наприклад, системний NAR з Guix): не помилка. Картка, що є, мусить бути правильною разом зі значком.
  True: картка є й дійсна; False: картки нема. Недійсна картка це Err. }
function CheckCard(const Dir: string; var Title: string; var Err: string): Boolean;
var
  Text, CardErr: string;
  Card: TCard;
  Icon: TCardIcon;
begin
  Err := '';
  Title := '';
  CheckCard := ReadWhole(IncludeTrailingPathDelimiter(Dir) + 'package.card',
    Text, Err);
  if Err <> '' then
  begin
    CheckCard := False;
    Exit;
  end;
  if not CheckCard then
    Exit;
  if not CardParse(Text, Card, CardErr) then
  begin
    Err := 'package.card: ' + CardErr;
    CheckCard := False;
    Exit;
  end;
  if not ReadWhole(IncludeTrailingPathDelimiter(Dir) + Card.Icon, Text, Err) then
  begin
    { Файла нема - це відсутній значок; FIFO чи інший не-файл дає власний Err. }
    if Err = '' then
      Err := 'package.card: немає файла значка ' + Card.Icon;
    CheckCard := False;
    Exit;
  end;
  if not CardIconParse(Text, Icon, CardErr) then
  begin
    Err := Card.Icon + ': ' + CardErr;
    CheckCard := False;
    Exit;
  end;
  if Card.Run <> '' then
    if not IsRegularFile(IncludeTrailingPathDelimiter(Dir) + Card.Run) then
    begin
      Err := 'package.card: програма має бути звичайним файлом пакета: ' + Card.Run;
      CheckCard := False;
      Exit;
    end;
  Title := Card.Title + ' ' + Card.Version;
end;

function RequireDependencies(const PackageDir, PackageId, Root: string;
  CpuLevel: Byte; var Err: string): Boolean;
var
  Missing, Cycle, Problem: string;
begin
  Err := '';
  RequireDependencies := True;
  if DependencyStatusForCpuLevel(PackageDir, PackageId, Root, CpuLevel,
    Missing, Cycle, Problem) then
    Exit(True);
  if Problem <> '' then
  begin
    Err := 'не вдалося перевірити залежності: ' + Problem;
    Exit(False);
  end;
  if Cycle <> '' then
  begin
    Err := 'циклічні залежності: ' + Cycle;
    Exit(False);
  end;
  if Missing <> '' then
  begin
    Err := 'не встановлено залежності: ' + Missing;
    Exit(False);
  end;
end;

{ Інспектуємо архів до вибору: NAR мусить відтворюватися байт-у-байт, а картка - бути валідною. }
function InspectNarCandidate(const NarFile: string; var Card: TCard;
  var HasCard: Boolean; var ArchiveHash: string; var Err: string): Boolean;
var
  F: TFileStream;
  Stage, Payload, TreeHash, Heading, Text, CardErr: string;
begin
  Err := '';
  InspectNarCandidate := False;
  Stage := '';
  if IsLink(NarFile) or not IsRegularFile(NarFile) then
  begin
    Err := 'варіант NAR має бути звичайним файлом: ' + NarFile;
    Exit;
  end;
  F := TFileStream.Create(NarFile, fmOpenRead or fmShareDenyWrite);
  ArchiveHash := Sha256Stream(F);
  F.Position := 0;
  Stage := CreateStageDir(GetTempDir, '.bazar-inspect-', Err);
  if Err <> '' then
  begin
    F.Free;
    Exit;
  end;
  Payload := IncludeTrailingPathDelimiter(Stage) + 'payload';
  if not NarUnpack(F, Payload, Err) then
  begin
    RemoveTree(Stage);
    F.Free;
    Exit;
  end;
  if IsLink(Payload) or not DirectoryExists(Payload) then
  begin
    Err := 'варіант NAR не містить звичайного каталогу';
    RemoveTree(Stage);
    F.Free;
    Exit;
  end;
  TreeHash := InstalledNarHash(Payload, Err);
  if Err = '' then
    if TreeHash <> ArchiveHash then
      Err := 'варіант NAR не збігається з його розпакованим вмістом';
  if Err = '' then
  begin
    HasCard := CheckCard(Payload, Heading, Err);
    if Err = '' then
    begin
      if HasCard then
      begin
        if not ReadWhole(IncludeTrailingPathDelimiter(Payload) + 'package.card',
          Text, Err) then
        begin
          if Err = '' then
            Err := 'package.card зник під час інспекції NAR';
        end
        else if not CardParse(Text, Card, CardErr) then
          Err := 'package.card: ' + CardErr;
      end
      else
      begin
        Card.Id := '';
        Card.Version := '';
        Card.HardwareLevel := 1;
      end;
    end;
  end;
  RemoveTree(Stage);
  F.Free;
  if Err = '' then
    InspectNarCandidate := True;
end;

{ Вибирає найвищий hw, не вищий за можливості CPU. Рівні чисельно тотожні WsmCpuLevel: 1..4. }
function SelectBestVariant(const VariantsDir, PackageStem: string; CpuLevel: Byte;
  var SelectedFile, SelectedHash: string; var SelectedLevel: Byte;
  var Reason: string; var Err: string): Boolean;
var
  SR: TSearchRec;
  Dir, Path, Hash: string;
  Card: TCard;
  HasCard, Found, Stop: Boolean;
  CandidateCount: LongInt;
  MinAbove: Byte;
  SeenLevel: array[1..4] of Boolean;
  LevelHashes: array[1..4] of string;
  LevelIndex: Byte;
begin
  Err := '';
  SelectBestVariant := False;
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
    Reason := 'рівень CPU має бути v1..v4';
    Exit;
  end;
  if IsLink(VariantsDir) or not DirectoryExists(VariantsDir) then
  begin
    Reason := 'теку варіантів не знайдено або це символьне посилання: ' + VariantsDir;
    Exit;
  end;
  if not ValidPackageName(PackageStem) then
  begin
    Reason := 'недопустиме ім''я пакета: ' + PackageStem;
    Exit;
  end;
  Dir := IncludeTrailingPathDelimiter(ExpandFileName(VariantsDir));
  CandidateCount := 0;
  MinAbove := 0;
  Found := FindFirst(Dir + '*.nar', faAnyFile, SR) = 0;
  if not Found then
  begin
    Reason := 'у теці варіантів немає файлів *.nar';
    Exit;
  end;
  Stop := False;
  repeat
    if (SR.Name <> '.') and (SR.Name <> '..') then
    begin
      Path := Dir + SR.Name;
      if IsLink(Path) or not IsRegularFile(Path) then
      begin
        Err := 'варіант не є звичайним NAR-файлом: ' + Path;
        Stop := True;
      end
      else if not InspectNarCandidate(Path, Card, HasCard, Hash, Err) then
        Stop := True
      else
      begin
        Inc(CandidateCount);
        if not HasCard then
        begin
          Err := 'варіант не має package.card: ' + Path;
          Stop := True;
        end
        else if Card.Id + '-' + Card.Version <> PackageStem then
        begin
          Err := 'варіант належить іншому пакету: ' +
            Card.Id + '-' + Card.Version + ', очікувався ' + PackageStem;
          Stop := True;
        end
        else if (Card.HardwareLevel < 1) or (Card.HardwareLevel > 4) then
        begin
          Err := 'варіант має недопустимий апаратний клас';
          Stop := True;
        end
        else if SeenLevel[Card.HardwareLevel] then
        begin
          { Виявляємо неоднозначність для ВСІХ рівнів, а не лише для
            найкращого на поточному CPU. Результат не залежить від порядку FindFirst. }
          if LevelHashes[Card.HardwareLevel] <> Hash then
          begin
            Err := 'неоднозначні варіанти ' +
              CardHardwareLevelName(Card.HardwareLevel) + ': різний вміст для одного класу';
            Stop := True;
          end;
        end
        else
        begin
          SeenLevel[Card.HardwareLevel] := True;
          LevelHashes[Card.HardwareLevel] := Hash;
        end;
        if not Stop then
        begin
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
      end;
    end;
    if Stop then
      Break;
  until FindNext(SR) <> 0;
  FindClose(SR);
  if Stop then
    Exit;
  if CandidateCount = 0 then
  begin
    Reason := 'у теці варіантів немає придатних NAR-файлів';
    Exit;
  end;
  if SelectedFile = '' then
  begin
    if MinAbove > 0 then
      Reason := 'для ' + PackageStem + ' немає варіанта, сумісного з ' +
        CardHardwareLevelName(CpuLevel) + '; найнижчий наявний потребує ' +
        CardHardwareLevelName(MinAbove)
    else
      Reason := 'для ' + PackageStem + ' не знайдено сумісного варіанта';
    Exit;
  end;
  SelectBestVariant := True;
end;

function InstallNarWithHardware(const NarFile, Root, WantHash: string;
  var Dest: string; const NarInfoPath, TrustedKeysDir: string;
  RequireSignature: Boolean; var SignerKeyName: string;
  CpuLevel: Byte; const PackageStemOverride: string;
  var Err: string): Boolean;
var
  F: TFileStream;
  StoreRoot, Name, Hash, Tmp, TmpRoot, Want, ExistingHash, Heading, InspectedHash: string;
  NarInfoText, NarInfoError, SignatureError: string;
  SignerKeyFingerprint, TrustError, PackageId: string;
  Card: TCard;
  HasCard: Boolean;
begin
  Err := '';
  InstallNarWithHardware := False;
  SignerKeyName := '';
  SignerKeyFingerprint := '';
  StoreRoot := NormalizeBazarRoot(Root, False, Err);
  if Err <> '' then
    Exit;
  if (CpuLevel < 1) or (CpuLevel > 4) then
  begin
    Err := '--cpu-level має бути v1..v4';
    Exit;
  end;
  if (TrustedKeysDir <> '') and (NarInfoPath = '') then
  begin
    Err := '--trusted-keys потребує --narinfo або .narinfo поруч із NAR';
    Exit;
  end;
  if RequireSignature and ((NarInfoPath = '') or (TrustedKeysDir = '')) then
  begin
    Err := '--require-signature потребує narinfo та --trusted-keys';
    Exit;
  end;

  if not RequireRegularInputFile(NarFile, 'архів пакета', Err) then
    Exit;
  if not InspectNarCandidate(NarFile, Card, HasCard, InspectedHash, Err) then
    Exit;
  if Card.HardwareLevel > CpuLevel then
  begin
    Err := 'пакет потребує ' + CardHardwareLevelName(Card.HardwareLevel) +
      ', машина має лише ' + CardHardwareLevelName(CpuLevel);
    Exit;
  end;

  if PackageStemOverride <> '' then
    Name := PackageStemOverride
  else
  begin
    Name := ExtractFileName(NarFile);
    if (Length(Name) > 4) and (LowerCase(Copy(Name, Length(Name) - 3, 4)) = '.nar') then
      Name := Copy(Name, 1, Length(Name) - 4);
  end;
  if not ValidPackageName(Name) then
  begin
    Err := 'недопустиме ім''я пакета (літери, цифри, . _ + -): ' + Name;
    Exit;
  end;
  if Length(Name) > CardPackageIdMax - HashChars - 1 then
  begin
    Err := 'ім''я пакета завелике: ID перевищить ' +
      IntToStr(CardPackageIdMax) + ' символи';
    Exit;
  end;
  { Fill the intended ID before card identity validation. A rejected install
    still reports its exact destination, but never creates or publishes it. }
  Dest := StoreRoot + Name + '-' + Copy(InspectedHash, 1, HashChars);
  if HasCard and (Card.Id + '-' + Card.Version <> Name) then
  begin
    Err := 'ім''я пакета не збігається з package.card: очікується ' +
      Card.Id + '-' + Card.Version + ', отримано ' + Name;
    Exit;
  end;
  if (not HasCard) and (PackageStemOverride <> '') then
  begin
    Err := 'варіантний NAR зобов''язаний містити package.card';
    Exit;
  end;

  F := TFileStream.Create(NarFile, fmOpenRead or fmShareDenyWrite);
  Hash := Sha256Stream(F);
  if Hash <> InspectedHash then
  begin
    F.Free;
    Err := 'архів змінився після інспекції; повторіть вибір варіанта';
    Exit;
  end;
  if NarInfoPath <> '' then
  begin
    if not ReadWhole(NarInfoPath, NarInfoText, Err) then
    begin
      F.Free;
      if Err = '' then
        Err := 'narinfo не знайдено: ' + NarInfoPath;
      Exit;
    end;
    if not NarInfoMatches(NarInfoText, Hash, QWord(F.Size), NarInfoError) then
    begin
      F.Free;
      Err := 'narinfo не підтверджує архів: ' + NarInfoError;
      Exit;
    end;
    if HasSignatureField(RawByteString(NarInfoText)) then
    begin
      if TrustedKeysDir = '' then
      begin
        F.Free;
        Err := 'narinfo має Signature, але --trusted-keys не задано';
        Exit;
      end;
      if not VerifyGuixNarInfoSignatureWithFingerprint(NarInfoText,
        TrustedKeysDir, SignerKeyName, SignerKeyFingerprint, SignatureError) then
      begin
        F.Free;
        Err := 'підпис narinfo не підтверджено: ' + SignatureError;
        Exit;
      end;
    end
    else if RequireSignature then
    begin
      F.Free;
      Err := 'narinfo не містить обов''язкового поля Signature';
      Exit;
    end;
  end;
  Want := LowerCase(WantHash);
  if Want <> '' then
  begin
    if (Length(Want) < HashChars) or (not IsHex(Want)) then
    begin
      F.Free;
      Err := '--hash має бути щонайменше ' + IntToStr(HashChars) + ' hex-літер';
      Exit;
    end;
    if Copy(Hash, 1, Length(Want)) <> Want then
    begin
      F.Free;
      Err := 'хеш архіву ' + Hash + ' не збігається з очікуваним ' + Want;
      Exit;
    end;
  end;
  Dest := StoreRoot + Name + '-' + Copy(Hash, 1, HashChars);
  if IsLink(Dest) or FileExists(Dest) then
  begin
    F.Free;
    Err := 'шлях встановлення зайнятий не-каталогом пакета: ' + Dest;
    Exit;
  end;
  if DirectoryExists(Dest) then
  begin
    ExistingHash := InstalledNarHash(Dest, Err);
    if Err = '' then
      if ExistingHash <> Hash then
        Err := 'наявний пакет має інший вміст: колізія короткого хеша або змінені файли';
    if Err = '' then
      if not CheckCard(Dest, Heading, Err) then ;
    if Err = '' then
    begin
      PackageId := ExtractFileName(ExcludeTrailingPathDelimiter(Dest));
      RequireDependencies(Dest, PackageId, StoreRoot, CpuLevel, Err);
    end;
    if Err = '' then
      if SignerKeyName <> '' then
        if not WritePackageTrustReceipt(StoreRoot, PackageId, Hash, SignerKeyName,
          SignerKeyFingerprint, TrustError) then
          Err := 'пакет перевірено, але receipt підпису не збережено: ' + TrustError;
    F.Free;
    if Err <> '' then
      Exit;
    { Пакет уже стоїть на місці з тим самим вмістом: це успіх без змін. }
    Exit(False);
  end;
  if not ForceDirectories(StoreRoot) then
  begin
    F.Free;
    Err := 'не вдалось створити сховище ' + Root;
    Exit;
  end;
  TmpRoot := CreateStageDir(StoreRoot, '.bazar-stage-', Err);
  if Err <> '' then
  begin
    F.Free;
    Exit;
  end;
  Tmp := IncludeTrailingPathDelimiter(TmpRoot) + 'payload';
  F.Position := 0;
  if not NarUnpack(F, Tmp, Err) then
  begin
    RemoveTree(TmpRoot);
    F.Free;
    Exit;
  end;
  ExistingHash := InstalledNarHash(Tmp, Err);
  if Err = '' then
    if ExistingHash <> Hash then
      Err := 'розпаковане дерево не збігається з SHA-256 вхідного NAR';
  if Err = '' then
    if not CheckCard(Tmp, Heading, Err) then ;
  if Err = '' then
    RequireDependencies(Tmp, ExtractFileName(ExcludeTrailingPathDelimiter(Dest)),
      StoreRoot, CpuLevel, Err);
  if Err = '' then
  begin
    if RenameFile(Tmp, Dest) then
    begin
      RemoveTree(TmpRoot);
      F.Free;
      if SignerKeyName <> '' then
      begin
        PackageId := ExtractFileName(ExcludeTrailingPathDelimiter(Dest));
        if not WritePackageTrustReceipt(StoreRoot, PackageId, Hash, SignerKeyName,
          SignerKeyFingerprint, TrustError) then
        begin
          Err := 'пакет встановлено, але receipt підпису не збережено: ' + TrustError;
          Exit;
        end;
      end;
      InstallNarWithHardware := True;
      Exit;
    end;
    if IsLink(Dest) or not DirectoryExists(Dest) then
      Err := 'не вдалось поставити пакет на місце: ' + Dest
    else
    begin
      ExistingHash := InstalledNarHash(Dest, Err);
      if Err = '' then
        if ExistingHash <> Hash then
          Err := 'паралельно встановлений пакет має інший вміст: ' + Dest;
      if Err = '' then
        if not CheckCard(Dest, Heading, Err) then ;
      if Err = '' then
      begin
        PackageId := ExtractFileName(ExcludeTrailingPathDelimiter(Dest));
        RequireDependencies(Dest, PackageId, StoreRoot, CpuLevel, Err);
      end;
      if Err = '' then
        if SignerKeyName <> '' then
          if not WritePackageTrustReceipt(StoreRoot, PackageId, Hash, SignerKeyName,
            SignerKeyFingerprint, TrustError) then
            Err := 'пакет уже встановлено, але receipt підпису не збережено: ' + TrustError;
      if Err = '' then
      begin
        RemoveTree(TmpRoot);
        F.Free;
        { Паралельно встановлений пакет має той самий вміст: успіх без змін. }
        Exit(False);
      end;
    end;
  end;
  RemoveTree(TmpRoot);
  F.Free;
end;

{ Зворотна сумісність локальних викликів: базовий клас v1, без змін у старих тестах. }
function InstallNarWithTrust(const NarFile, Root, WantHash: string;
  var Dest: string; const NarInfoPath, TrustedKeysDir: string;
  RequireSignature: Boolean; var SignerKeyName: string;
  var Err: string): Boolean;
begin
  InstallNarWithTrust := InstallNarWithHardware(NarFile, Root, WantHash, Dest,
    NarInfoPath, TrustedKeysDir, RequireSignature, SignerKeyName, 1, '', Err);
end;

function InstallNar(const NarFile, Root, WantHash: string; var Dest: string;
  var Err: string): Boolean;
var
  SignerKeyName: string;
begin
  InstallNar := InstallNarWithTrust(NarFile, Root, WantHash, Dest,
    '', '', False, SignerKeyName, Err);
end;

{ Розпаковуємо в приватний staging-каталог і публікуємо лише повне дерево. }
function UnpackNarSafely(S: TStream; const DestPath: string;
  var Err: string): Boolean;
var
  Dest, Parent, Stage, Payload, ArchiveHash, UnpackedHash: string;
begin
  Err := '';
  UnpackNarSafely := False;
  Dest := ExpandFileName(DestPath);
  if IsLink(Dest) or DirectoryExists(Dest) or FileExists(Dest) then
  begin
    Err := 'призначення вже існує, не перезаписую: ' + Dest;
    Exit;
  end;
  Parent := ExtractFileDir(Dest);
  if Parent = '' then
    Parent := GetCurrentDir;
  if not ForceDirectories(Parent) then
  begin
    Err := 'не вдалось створити батьківський каталог: ' + Parent;
    Exit;
  end;
  Stage := CreateStageDir(Parent, '.bazar-unpack-', Err);
  if Err <> '' then
    Exit;
  Payload := IncludeTrailingPathDelimiter(Stage) + 'payload';
  S.Position := 0;
  ArchiveHash := Sha256Stream(S);
  S.Position := 0;
  if not NarUnpack(S, Payload, Err) then
  begin
    RemoveTree(Stage);
    Exit;
  end;
  if IsLink(Payload) or not DirectoryExists(Payload) then
    Err := 'архів не містить звичайного каталогу верхнього рівня'
  else
  begin
    UnpackedHash := InstalledNarHash(Payload, Err);
    if Err = '' then
      if UnpackedHash <> ArchiveHash then
        Err := 'розпаковане дерево не збігається з SHA-256 вхідного NAR';
  end;
  if Err = '' then
    if IsLink(Dest) or DirectoryExists(Dest) or FileExists(Dest) then
      Err := 'призначення з''явилось під час розпакування: ' + Dest;
  if Err = '' then
    if not RenameFile(Payload, Dest) then
      Err := 'не вдалось опублікувати розпакований каталог: ' + Dest;
  { Payload після успіху вже перейменовано; після відмови тут лишається
    лише наш приватний stage, який безпечно прибрати. }
  RemoveTree(Stage);
  if Err = '' then
    UnpackNarSafely := True;
end;

{ Створює архів окремо й публікує його лише після повного запису. }
function PackNarSafely(const SourceDir, ArchivePath: string;
  var Err: string): Boolean;
var
  Dest, Parent, Stage, Payload: string;
  F: TFileStream;
begin
  Err := '';
  PackNarSafely := False;
  if IsLink(SourceDir) or not DirectoryExists(SourceDir) then
  begin
    Err := 'джерело пакування має бути звичайним каталогом: ' + SourceDir;
    Exit;
  end;
  Dest := ExpandFileName(ArchivePath);
  if IsLink(Dest) or FileExists(Dest) or DirectoryExists(Dest) then
  begin
    Err := 'архів уже існує, не перезаписую: ' + Dest;
    Exit;
  end;
  Parent := ExtractFileDir(Dest);
  if Parent = '' then
    Parent := GetCurrentDir;
  if not ForceDirectories(Parent) then
  begin
    Err := 'не вдалось створити батьківський каталог: ' + Parent;
    Exit;
  end;
  Stage := CreateStageDir(Parent, '.bazar-pack-', Err);
  if Err <> '' then
    Exit;
  Payload := IncludeTrailingPathDelimiter(Stage) + 'payload.nar';
  F := TFileStream.Create(Payload, fmCreate);
  if not NarPack(SourceDir, F, Err) then
  begin
    F.Free;
    RemoveTree(Stage);
    Exit;
  end;
  F.Free;
  if IsLink(Dest) or FileExists(Dest) or DirectoryExists(Dest) then
    Err := 'призначення з''явилось під час пакування: ' + Dest
  else if not RenameFile(Payload, Dest) then
    Err := 'не вдалось опублікувати архів: ' + Dest;
  RemoveTree(Stage);
  if Err = '' then
    PackNarSafely := True;
end;

function ListBazar(const Root: string; ShowTrust: Boolean;
  var Err: string): Boolean;
var
  SR: TSearchRec;
  L: TStringList;
  I: LongInt;
  StoreRoot, PackageDir, SignerKeyName, SignerKeyFingerprint, TrustError: string;
begin
  Err := '';
  ListBazar := False;
  StoreRoot := NormalizeBazarRoot(Root, False, Err);
  if Err <> '' then
    Exit;
  L := TStringList.Create;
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
      WriteLn(L[I], ' - підписав: ', SignerKeyName,
        ' (SHA-256 ключа ', SignerKeyFingerprint, ')')
    else if TrustError <> '' then
      WriteLn(L[I], ' - підпис не підтверджено: ', TrustError)
    else
      WriteLn(L[I], ' - підпис не зафіксовано');
  end;
  L.Free;
  ListBazar := True;
end;


function BazarManagerList(const Root: string; var Items: TBazarInstalledPackages;
  var Truncated: Boolean; var ErrorText: string): Boolean;
const
  PackageListMax = 256;
var
  SR: TSearchRec;
  Names: TStringList;
  I, N: LongInt;
  StoreRoot, Dir, Title, Detail, Err: string;
begin
  SetLength(Items, 0);
  Truncated := False;
  ErrorText := '';
  BazarManagerList := False;
  Names := TStringList.Create;
  StoreRoot := NormalizeBazarRoot(Root, False, Err);
  if Err <> '' then
  begin
    ErrorText := Err;
    Names.Free;
    Exit;
  end;
  if not DirectoryExists(StoreRoot) then
  begin
    Names.Free;
    BazarManagerList := True;
    Exit;
  end;
  if FindFirst(StoreRoot + '*', faDirectory, SR) = 0 then
  begin
    repeat
      { Каталог є пакетом лише тоді, коли його ім'я відповідає спільній граматиці ID. }
      if (SR.Name <> '.') and (SR.Name <> '..') and (SR.Name <> '') and
         (SR.Name[1] <> '.') and ((SR.Attr and faDirectory) <> 0) and
         ValidInstallId(SR.Name) then
      begin
        Dir := StoreRoot + SR.Name;
        if not IsLink(Dir) and DirectoryExists(Dir) then
          Names.Add(SR.Name);
      end;
    until FindNext(SR) <> 0;
    FindClose(SR);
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
    Title := '';
    Err := '';
    if CheckCard(Dir, Title, Err) then
      Detail := 'Картка дійсна: ' + Title
    else if Err <> '' then
      Detail := 'Картка/значок: ' + Err
    else
      Detail := 'Без package.card';
    Items[I].Title := Title;
    Items[I].Summary := Detail;
  end;
  Names.Free;
  BazarManagerList := True;
end;

function BazarManagerInstall(const NarFile, Root, WantHash, NarInfoPath,
  TrustedKeysDir: string; RequireSignature: Boolean; CpuLevel: Byte;
  const PackageStemOverride: string; var Dest, SignerName,
  ErrorText: string): TBazarOperationState;
var
  Fresh: Boolean;
  Err: string;
begin
  Dest := '';
  SignerName := '';
  ErrorText := '';
  Err := '';
  Fresh := InstallNarWithHardware(NarFile, Root, WantHash, Dest,
    NarInfoPath, TrustedKeysDir, RequireSignature, SignerName,
    CpuLevel, PackageStemOverride, Err);
  if Err <> '' then
  begin
    ErrorText := Err;
    BazarManagerInstall := bosFailed;
    Exit;
  end;
  if Fresh then
    BazarManagerInstall := bosChanged
  else
    BazarManagerInstall := bosUnchanged;
end;

function BazarManagerRemove(const PackageId, Root: string;
  var ErrorText: string): Boolean;
var
  Err: string;
begin
  ErrorText := '';
  Err := '';
  BazarManagerRemove := RemoveInstalled(PackageId, Root, Err);
  if Err <> '' then
  begin
    ErrorText := Err;
    BazarManagerRemove := False;
  end;
end;

function BazarManagerTrust(const PackageId, Root: string;
  var SignerName, SignerFingerprint, ErrorText: string): Boolean;
var
  StoreRoot, PackagePath, Err: string;
begin
  BazarManagerTrust := False;
  SignerName := '';
  SignerFingerprint := '';
  ErrorText := '';
  Err := '';
  StoreRoot := NormalizeBazarRoot(Root, True, Err);
  if Err = '' then
  begin
    if not ValidInstallId(PackageId) then
      Err := 'недійсний ID пакета для читання trust receipt'
    else
    begin
      PackagePath := StoreRoot + PackageId;
      if IsLink(PackagePath) or not DirectoryExists(PackagePath) then
        Err := 'встановлений пакет не знайдено або це символьне посилання: ' + PackageId;
    end;
  end;
  if Err <> '' then
  begin
    ErrorText := Err;
    Exit;
  end;
  BazarManagerTrust := ReadPackageTrustReceiptForDir(StoreRoot, PackageId,
    PackagePath, SignerName, SignerFingerprint, ErrorText);
end;


function BazarManagerVerify(const PackageDir, Root, ArchivePath: string;
  var Summary, SignerName, SignerFingerprint, ErrorText: string): Boolean;
var
  StoreRoot, PackagePath, PackageParent, PackageId,
  Heading, Missing, Cycle, Problem, TrustError, Err: string;
begin
  Summary := '';
  SignerName := '';
  SignerFingerprint := '';
  ErrorText := '';
  BazarManagerVerify := False;
  Err := '';
  StoreRoot := NormalizeBazarRoot(Root, True, Err);
  if Err = '' then
  begin
    PackagePath := ExcludeTrailingPathDelimiter(ExpandFileName(PackageDir));
    if IsLink(PackagePath) or not DirectoryExists(PackagePath) then
      Err := 'каталог пакета не знайдено або це символьне посилання: ' + PackageDir
    else
    begin
      PackageParent := IncludeTrailingPathDelimiter(ExtractFileDir(PackagePath));
      if PackageParent <> StoreRoot then
        Err := 'пакет має бути безпосереднім дочірнім каталогом кореня Bazar'
      else
      begin
        PackageId := ExtractFileName(PackagePath);
        if ArchivePath <> '' then
          RequirePackageMatchesArchive(PackagePath, ArchivePath, Err)
        else
          RequirePackageContentId(PackagePath, PackageId, Err);
      end;
    end;
  end;
  if Err = '' then
  begin
    if CheckCard(PackagePath, Heading, Err) then
      Summary := 'Картка дійсна: ' + Heading
    else if Err = '' then
      Summary := 'Пакет без package.card.';
  end;
  if Err = '' then
  begin
    if not DependencyStatus(PackagePath, PackageId, StoreRoot, Missing, Cycle, Problem) then
    begin
      if Problem <> '' then
        Err := 'не вдалося перевірити залежності: ' + Problem
      else if Cycle <> '' then
        Err := 'циклічні залежності: ' + Cycle
      else
        Err := 'бракує залежностей: ' + Missing;
    end;
  end;
  if Err = '' then
  begin
    if ReadPackageTrustReceiptForDir(StoreRoot, PackageId, PackagePath,
      SignerName, SignerFingerprint, TrustError) then
      Summary := Summary + '; підпис підтверджено: ' + SignerName
    else if TrustError <> '' then
      Err := 'запис довіри недійсний: ' + TrustError
    else
      Summary := Summary + '; підпис не зафіксовано';
  end;
  if Err <> '' then
  begin
    ErrorText := Err;
    Exit;
  end;
  Summary := Summary + '; SHA-256 вмісту збігається з ID';
  if ArchivePath <> '' then
    Summary := Summary + ' та з архівом';
  BazarManagerVerify := True;
end;

function BazarManagerGcPreview(const Root: string; var Report,
  ErrorText: string): Boolean;
var
  StoreRoot, Err: string;
begin
  { Немає ратифікованої політики package roots: пакет без reverse dependents
    може бути саме тим пакетом, який людина встановила навмисно. Нічого не
    позначаємо сиротою й нічого не видаляємо, доки критерій не визначений.
    Навіть dry-run спочатку перевіряє той самий root boundary, що й install,
    remove та verify: некоректне або symlink-сховище не є валідною ціллю. }
  Report := '';
  ErrorText := '';
  BazarManagerGcPreview := False;
  Err := '';
  StoreRoot := NormalizeBazarRoot(Root, False, Err);
  if Err <> '' then
  begin
    Report := 'GC не виконано: корінь сховища відхилено.';
    ErrorText := Err;
    Exit;
  end;
  Report := 'Автоматичний GC заблоковано: не визначено явні кореневі пакети. ' +
    'Корінь: ' + StoreRoot + '. ' +
    'Жоден пакет не позначено кандидатом. Жоден файл не змінено.';
end;

end.
