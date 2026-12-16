{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  bazar: простий пакетний менеджер. Сховище /bazar, пакет це папка, у дорозі це архів NAR.

    bazar install ПАКЕТ.nar[.zst] [--cpu-level v1..v4] [--root ПАПКА] [--hash ХЕШ]
                  [--narinfo ФАЙЛ] [--trusted-keys ТЕКА] [--require-signature]
    bazar install --variants ТЕКА ІМ'Я-ВЕРСІЯ [--cpu-level v1..v4] [--source ДЖЕРЕЛА --project ПРОЄКТ.pas]
    bazar list [--root ПАПКА]                            показати встановлене
    bazar remove ІМ'Я-ВЕРСІЯ-7HEX [--root ПАПКА]          видалити встановлене
    bazar check  ПАПКА [--archive ПАКЕТ.nar]              перевірити пакет
    bazar pack   ПАПКА ФАЙЛ.nar                          запакувати папку
    bazar unpack ФАЙЛ.nar[.zst] ПАПКА [--narinfo FILE] [--trusted-keys DIR] [--require-signature]                          розпакувати в нову папку
    bazar test                                           самоперевірка у тимчасовій папці

  Пакет ставиться в ПАПКА/ім'я-версія-хеш, де ім'я-версія це ім'я файла без .nar, а хеш це
  перші 7 hex SHA-256 архіву (як скорочений хеш у git). Той самий архів завжди дає ту саму
  папку; повторне встановлення нічого не міняє. Сховище за замовчуванням /bazar, змінюється
  змінною BAZAR_ROOT або ключем --root. --hash ХЕШ (щонайменше 7 hex) відмовить, якщо хеш
  архіву інший: так перевіряють архів проти запису в кеші.

  У package.card формат card=2 дозволяє needs.N=<ім'я-версія-7hex> і hw=v1..v4.
  Відсутнє hw (зокрема у card=1) означає базовий клас x86-64-v1.
  На install Bazar визначає спільний ISA-рівень усіх CPU з /proc/cpuinfo
  (контракт wsm-cpu-isa/1); --cpu-level може лише знизити верхню межу.
  Для build --cpu-level задає точний клас, який мусить збігатися з package.card.
  --variants автоматично вибирає max(hw) <= підтвердженої спільної межі.
  У теці варіантів кожен .nar мусить мати package.card з однаковим ім'ям і версією;
  відповідний .narinfo можна покласти поруч під тим самим basename.
  Оскільки package.card входить до NAR, апаратний клас автоматично входить до SHA-256 і ID.
  install перевіряє весь
  граф точних залежностей до публікації; check повідомляє відсутні або циклічні залежності.
  Перед читанням package.card команда check звіряє NAR-хеш самого каталогу з його ID.
  З --archive вона додатково звіряє повний SHA-256 каталогу з оригінальним NAR.
  Залежності мають бути вже встановлені в тому самому --root; розв'язувача версій і мережі нема.
  Кожна залежність повторно пакується в NAR і звіряється з 7-hex префіксом каталогу.
  З --narinfo Bazar звіряє NarHash і NarSize з NAR до створення staging-каталогу.
  Якщо є Signature, вона обов'язково перевіряється ключем із --trusted-keys;
  сам ключ із підпису не додається до довіри. --require-signature відхиляє
  narinfo без підпису. Без --narinfo походження архіву не підтверджується.

  Програма це папка, у дорозі це архів тієї самої папки (ADR 0029). Архів не містить
  часових міток, власників і прав, окрім одного біта «виконуваний»: та сама папка
  завжди дає ті самі байти, тож хеш архіву однозначно називає вміст.

  Формат: рядки з 8-байтовою довжиною (little-endian) і доповненням нулями до кратності 8.
  Це той самий NAR, що читає й пише guix: guix hash -S nar і SHA-256 нашого архіву збігаються.

  Розпакування недовірливе: імена з «/», «.», «..» і порожні відхиляються, наявна папка
  призначення не перезаписується, пакет спершу розпаковується в тимчасову папку поруч і лише
  потім перейменовується на місце, тож напіврозпакованого пакета в сховищі не буває.
}
{$mode objfpc}{$H+}
program bazar;

uses
  SysUtils, Classes{$IFDEF UNIX}, BaseUnix{$ENDIF}, bazar_nar, bazar_sha256,
  bazar_cpu_build, bazar_cpu_isa, bazar_dependencies, bazar_narinfo,
  bazar_guix_signature, bazar_trust_store, bazar_zstd, vy_card;

{ ---------- встановлення ---------- }

const
  HashChars = 7;
  MaxPackageMetadataBytes = 1024 * 1024;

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
var
  I: Integer;
begin
  Result := T <> '';
  for I := 1 to Length(T) do
    if not (T[I] in ['0'..'9', 'a'..'f']) then
      Result := False;
end;

function ValidInstallId(const Id: string): Boolean;
begin
  { Не дублюємо граматику: картка й менеджер мають приймати ті самі ID. }
  Result := CardPackageIdValid(Id);
end;

{ Архіви відкриваємо лише після lstat-перевірки: FIFO не має права зависити install/unpack. }
procedure RequireRegularInputFile(const Path, Purpose: string);
begin
  if not IsRegularFile(Path) then
    raise ENar.Create(Purpose + ' має бути звичайним файлом: ' + Path);
end;

{ Видаляє лише точний ID пакета з кореня сховища; назви шляхів із вводу не приймаються. }
procedure RemoveInstalled(const PackageId, Root: string);
var
  Dest, Dependents, Problem: string;
begin
  if not ValidInstallId(PackageId) then
    raise ENar.Create('недопустимий ID пакета: очікується ім''я-версія-7hex');
  Dest := IncludeTrailingPathDelimiter(ExpandFileName(Root)) + PackageId;
  if IsLink(Dest) then
    raise ENar.Create('відмовлено: запис пакета є символьним посиланням');
  if not DirectoryExists(Dest) then
    raise ENar.Create('встановлений пакет не знайдено: ' + PackageId);
  if not FindInstalledDependents(PackageId, Root, Dependents, Problem) then
    raise ENar.Create('не вдалося перевірити зворотні залежності: ' + Problem);
  if Dependents <> '' then
    raise ENar.Create('пакет потрібен встановленим пакетам: ' + Dependents);
  RemoveTree(Dest);
  if DirectoryExists(Dest) or FileExists(Dest) or IsLink(Dest) then
    raise ENar.Create('не вдалось повністю видалити пакет: ' + PackageId);
end;

function InstalledNarHash(const Dir: string): string;
begin
  if IsLink(Dir) or not DirectoryExists(Dir) then
    raise ENar.Create('шлях встановлення не є звичайним каталогом пакета: ' + Dir);
  Result := NarHash(Dir);
end;

{ Не довіряємо картці пакета, доки сам каталог не довів відповідність своєму ID. }
procedure RequirePackageContentId(const Dir, PackageId: string);
var
  ActualHash: string;
begin
  if not ValidInstallId(PackageId) then
    raise ENar.Create('недопустимий ID пакета для перевірки: ' + PackageId);
  ActualHash := InstalledNarHash(Dir);
  if Copy(ActualHash, 1, HashChars) <>
     Copy(PackageId, Length(PackageId) - HashChars + 1, HashChars) then
    raise ENar.Create('хеш вмісту пакета не збігається з ID ' + PackageId);
end;

function CreateStageDir(const Parent, Prefix: string): string; forward;
function IsNarZstdFile(const Path: string): Boolean; forward;
function IsNarArchiveName(const Name: string): Boolean; forward;
function NarArchiveBaseName(const ArchiveFile: string): string; forward;
function NarZstdSidecarPath(const ArchiveFile: string): string; forward;
function NarZstdHasSidecar(const ArchiveFile: string): Boolean; forward;
function MaterializeNarFileBounded(const ArchiveFile: string; out TempRoot: string;
  const Purpose: string; MaxOutputBytes: QWord): string; forward;
function MaterializeNarFile(const ArchiveFile: string; out TempRoot: string;
  const Purpose: string): string; forward;
procedure ResolveZstdNarInfo(const ArchivePath, RequestedNarInfo,
  TrustedKeysDir: string; RequireSignature: Boolean;
  out EffectiveNarInfo, NarInfoText: string; out MaxOutputBytes: QWord); forward;

{ Порівнює встановлений каталог із конкретним архівом за повним SHA-256.
  Архів є еталоном лише тоді, коли його отримано з довіреного джерела. }
procedure RequirePackageMatchesArchive(const Dir, ArchiveFile: string;
  const NarInfoPath, TrustedKeysDir: string = '';
  RequireSignature: Boolean = False);
var
  F: TFileStream;
  PackageId, ArchiveName, ExpectedHash, ActualHash, RawArchive, TempRoot: string;
  EffectiveNarInfo, NarInfoText, NarInfoError: string;
  MaxOutputBytes: QWord;
begin
  if IsLink(Dir) or not DirectoryExists(Dir) then
    raise ENar.Create('каталог пакета не знайдено або це символьне посилання: ' + Dir);
  PackageId := ExtractFileName(ExcludeTrailingPathDelimiter(ExpandFileName(Dir)));
  if not ValidInstallId(PackageId) then
    raise ENar.Create('недопустимий ID пакета для перевірки: ' + PackageId);
  ArchiveName := NarArchiveBaseName(ArchiveFile);
  if not ValidPackageName(ArchiveName) then
    raise ENar.Create('недопустиме ім''я архіву для перевірки: ' + ArchiveName);

  TempRoot := '';
  if IsNarZstdFile(ArchiveFile) then
  begin
    ResolveZstdNarInfo(ArchiveFile, NarInfoPath, TrustedKeysDir,
      RequireSignature, EffectiveNarInfo, NarInfoText, MaxOutputBytes);
    RawArchive := MaterializeNarFileBounded(ArchiveFile, TempRoot,
      'архів для повної перевірки', MaxOutputBytes);
  end
  else
  begin
    if (NarInfoPath <> '') or (TrustedKeysDir <> '') or RequireSignature then
      raise ENar.Create('narinfo і trust-параметри для check підтримуються лише з .nar.zst');
    RequireRegularInputFile(ArchiveFile, 'архів для повної перевірки');
    RawArchive := ArchiveFile;
  end;
  try
    F := TFileStream.Create(RawArchive, fmOpenRead or fmShareDenyWrite);
    try
      ExpectedHash := Sha256Stream(F);
      if IsNarZstdFile(ArchiveFile) and (EffectiveNarInfo <> '') then
        if not NarInfoMatches(NarInfoText, ExpectedHash, QWord(F.Size), NarInfoError) then
          raise ENar.Create('narinfo не підтверджує розпакований NAR: ' + NarInfoError);
    finally
      F.Free;
    end;
  finally
    if TempRoot <> '' then RemoveTree(TempRoot);
  end;

  ActualHash := InstalledNarHash(Dir);
  if ActualHash <> ExpectedHash then
    raise ENar.Create('повний SHA-256 встановленого пакета не збігається з архівом');
  if PackageId <> ArchiveName + '-' + Copy(ExpectedHash, 1, HashChars) then
    raise ENar.Create('архів не відповідає імені та ID встановленого пакета: ' + PackageId);
end;

{ Резервуємо власний staging-каталог атомарним CreateDir.
  Ніколи не прибираємо перед цим каталог, який міг належати іншому процесу. }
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
    if CreateDir(Candidate) then
      Exit(Candidate);
    if not (DirectoryExists(Candidate) or FileExists(Candidate) or IsLink(Candidate)) then
      raise ENar.Create('не вдалось зарезервувати staging-каталог: ' + Candidate);
  end;
  raise ENar.Create('не знайдено вільного staging-каталогу в ' + Parent);
end;


function IsNarZstdFile(const Path: string): Boolean;
var Name: string;
begin
  Name := LowerCase(ExtractFileName(Path));
  Result := (Length(Name) >= 8) and
    (Copy(Name, Length(Name) - 7, 8) = '.nar.zst');
end;

function IsNarArchiveName(const Name: string): Boolean;
var LowerName: string;
begin
  LowerName := LowerCase(Name);
  Result := ((Length(LowerName) >= 4) and
    (Copy(LowerName, Length(LowerName) - 3, 4) = '.nar')) or IsNarZstdFile(LowerName);
end;

function NarArchiveBaseName(const ArchiveFile: string): string;
var Name: string;
begin
  Name := ExtractFileName(ArchiveFile);
  if IsNarZstdFile(Name) then
    Delete(Name, Length(Name) - 7, 8)
  else if (Length(Name) >= 4) and
      (LowerCase(Copy(Name, Length(Name) - 3, 4)) = '.nar') then
    Delete(Name, Length(Name) - 3, 4);
  Result := Name;
end;

function NarZstdSidecarPath(const ArchiveFile: string): string;
begin
  Result := ExtractFilePath(ArchiveFile) + NarArchiveBaseName(ArchiveFile) + '.narinfo';
end;

function NarZstdHasSidecar(const ArchiveFile: string): Boolean;
var Sidecar: string;
begin
  Result := False;
  if not IsNarZstdFile(ArchiveFile) then Exit;
  Sidecar := NarZstdSidecarPath(ArchiveFile);
  if not PathExistsNoFollow(Sidecar) then Exit;
  if not IsRegularFile(Sidecar) then
    raise ENar.Create('сусідній narinfo має бути звичайним файлом: ' + Sidecar);
  Result := True;
end;

function MaterializeNarFileBounded(const ArchiveFile: string; out TempRoot: string;
  const Purpose: string; MaxOutputBytes: QWord): string;
var ActualBytes: QWord; Err: string;
begin
  TempRoot := '';
  RequireRegularInputFile(ArchiveFile, Purpose);
  if not IsNarZstdFile(ArchiveFile) then Exit(ArchiveFile);
  if MaxOutputBytes = 0 then
    raise ENar.Create('межа декомпресії має бути більшою за нуль');
  if MaxOutputBytes > ZstdMaximumOutputBytes then
    MaxOutputBytes := ZstdMaximumOutputBytes;
  TempRoot := CreateStageDir(GetTempDir, '.bazar-zstd-');
{$IFDEF UNIX}
  if fpChmod(PChar(TempRoot), &700) <> 0 then
    raise ENar.Create('не вдалося захистити приватний staging .nar.zst: ' + TempRoot);
{$ENDIF}
  Result := IncludeTrailingPathDelimiter(TempRoot) + 'payload.nar';
  try
    if not ZstdDecompressFile(ArchiveFile, Result, MaxOutputBytes,
      ActualBytes, Err) then
      raise ENar.Create('не вдалося розпакувати .nar.zst: ' + Err);
  except
    RemoveTree(TempRoot);
    TempRoot := '';
    raise;
  end;
end;

function MaterializeNarFile(const ArchiveFile: string; out TempRoot: string;
  const Purpose: string): string;
begin
  Result := MaterializeNarFileBounded(ArchiveFile, TempRoot, Purpose,
    ZstdMaximumOutputBytes);
end;

{ True: встановлено щойно; False: уже було (та сама папка за тим самим хешем). Dest повертає шлях. }
{ Читає файл цілком; порожній рядок і False, якщо файла нема. }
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
    raise ENar.Create('метадані пакета мають бути звичайним файлом: ' + Path);
{$ELSE}
  if IsLink(Path) or DirectoryExists(Path) then
    raise ENar.Create('метадані пакета мають бути звичайним файлом: ' + Path);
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

procedure ResolveZstdNarInfo(const ArchivePath, RequestedNarInfo,
  TrustedKeysDir: string; RequireSignature: Boolean;
  out EffectiveNarInfo, NarInfoText: string; out MaxOutputBytes: QWord);
var DeclaredSize: QWord; Err, SignerKeyName: string;
begin
  EffectiveNarInfo := RequestedNarInfo;
  NarInfoText := '';
  MaxOutputBytes := ZstdMaximumOutputBytes;
  if not IsNarZstdFile(ArchivePath) then Exit;
  if EffectiveNarInfo = '' then
  begin
    if NarZstdHasSidecar(ArchivePath) then
      EffectiveNarInfo := NarZstdSidecarPath(ArchivePath);
  end;
  if EffectiveNarInfo = '' then
  begin
    if RequireSignature or (TrustedKeysDir <> '') then
      raise ENar.Create('для довіри до .nar.zst потрібен --narinfo або сусідній .narinfo');
    Exit;
  end;
  if not ReadWhole(EffectiveNarInfo, NarInfoText) then
    raise ENar.Create('не вдалося прочитати narinfo для .nar.zst: ' + EffectiveNarInfo);
  if not NarInfoDeclaredSize(NarInfoText, DeclaredSize, Err) then
    raise ENar.Create('narinfo не задає безпечний NarSize: ' + Err);
  if (DeclaredSize = 0) or (DeclaredSize > ZstdMaximumOutputBytes) then
    raise ENar.Create('NarSize для .nar.zst має бути в межах 1..64 GiB');
  MaxOutputBytes := DeclaredSize;
  if Pos('Signature:', NarInfoText) > 0 then
  begin
    if TrustedKeysDir = '' then
      raise ENar.Create('narinfo має Signature, але --trusted-keys не задано');
    if not VerifyGuixNarInfoSignature(NarInfoText, TrustedKeysDir,
      SignerKeyName, Err) then
      raise ENar.Create('підпис narinfo не підтверджено до декомпресії: ' + Err);
  end
  else if RequireSignature then
    raise ENar.Create('narinfo не містить обов’язкового поля Signature');
end;

{ Перевіряє картку пакета правилами системи (vy_card). Пакет без картки це пакет без значка й вікон
  (наприклад, системний NAR з Guix): не помилка. Картка, що є, мусить бути правильною разом зі значком.
  True: картка є й дійсна; False: картки нема. Недійсна картка це ENar. }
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
  if not CardParse(Text, Card, Err) then
    raise ENar.Create('package.card: ' + Err);
  if not ReadWhole(IncludeTrailingPathDelimiter(Dir) + Card.Icon, Text) then
    raise ENar.Create('package.card: немає файла значка ' + Card.Icon);
  if not CardIconParse(Text, Icon, Err) then
    raise ENar.Create(Card.Icon + ': ' + Err);
  if Card.Run <> '' then
  begin
    if not IsRegularFile(IncludeTrailingPathDelimiter(Dir) + Card.Run) then
      raise ENar.Create('package.card: програма має бути звичайним файлом пакета: ' + Card.Run);
  end;
  Title := Card.Title + ' ' + Card.Version;
end;

{ Ручний --cpu-level може лише знизити межу, ніколи не оголошує
  можливості, яких немає у перетині flags усіх процесорів. }
function ResolveCpuLevelPolicy(DetectedLevel, RequestedCeiling: Byte;
  HasCeiling: Boolean; out EffectiveLevel: Byte; out Reason: string): Boolean;
begin
  Result := False;
  EffectiveLevel := 0;
  Reason := '';
  if (DetectedLevel < 1) or (DetectedLevel > 4) then
  begin
    Reason := 'спільний ISA-рівень CPU не підтверджений';
    Exit;
  end;
  if not HasCeiling then
  begin
    EffectiveLevel := DetectedLevel;
    Exit(True);
  end;
  if (RequestedCeiling < 1) or (RequestedCeiling > 4) then
  begin
    Reason := '--cpu-level має бути v1..v4';
    Exit;
  end;
  if RequestedCeiling > DetectedLevel then
  begin
    Reason := '--cpu-level v' + IntToStr(RequestedCeiling) +
      ' перевищує спільний підтверджений рівень v' + IntToStr(DetectedLevel);
    Exit;
  end;
  EffectiveLevel := RequestedCeiling;
  Result := True;
end;

function DetectEffectiveCpuLevel(HasCeiling: Boolean;
  RequestedCeiling: Byte): Byte;
var
  Detected: Byte;
  ErrorText, Reason: string;
begin
  if not DetectCpuIsaLevel('/proc/cpuinfo', Detected, ErrorText) then
    raise ENar.Create('не вдалося підтвердити спільний ISA-рівень CPU: ' + ErrorText);
  if not ResolveCpuLevelPolicy(Detected, RequestedCeiling, HasCeiling,
    Result, Reason) then
    raise ENar.Create('відмовлено у виборі CPU-профілю: ' + Reason);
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
    raise ENar.Create('не вдалося перевірити залежності: ' + Problem);
  if Cycle <> '' then
    raise ENar.Create('циклічні залежності: ' + Cycle);
  if Missing <> '' then
    raise ENar.Create('не встановлено залежності: ' + Missing);
end;

{ Інспектуємо архів до вибору: NAR мусить відтворюватися байт-у-байт, а картка — бути валідною. }
procedure InspectNarCandidate(const NarFile: string; out Card: TCard;
  out HasCard: Boolean; out ArchiveHash: string;
  const TrustedKeysDir: string = ''; RequireSignature: Boolean = False);
var
  F: TFileStream;
  Stage, Payload, TreeHash, Heading, Text, Err, RawNarFile, ZstdTempRoot: string;
  EffectiveNarInfo, NarInfoText: string;
  MaxOutputBytes: QWord;
begin
  ZstdTempRoot := '';
  RawNarFile := NarFile;
  if IsNarZstdFile(NarFile) then
  begin
    ResolveZstdNarInfo(NarFile, '', TrustedKeysDir, RequireSignature,
      EffectiveNarInfo, NarInfoText, MaxOutputBytes);
    { A signed sidecar must be authenticated before NarSize is used. }
    RawNarFile := MaterializeNarFileBounded(NarFile, ZstdTempRoot,
      'варіант NAR', MaxOutputBytes);
  end
  else
    RequireRegularInputFile(NarFile, 'варіант NAR');
  F := nil;
  Stage := '';
  try
    F := TFileStream.Create(RawNarFile, fmOpenRead or fmShareDenyWrite);
    ArchiveHash := Sha256Stream(F);
    F.Position := 0;
    Stage := CreateStageDir(GetTempDir, '.bazar-inspect-');
    Payload := IncludeTrailingPathDelimiter(Stage) + 'payload';
    NarUnpack(F, Payload);
    if IsLink(Payload) or not DirectoryExists(Payload) then
      raise ENar.Create('варіант NAR не містить звичайного каталогу');
    TreeHash := InstalledNarHash(Payload);
    if TreeHash <> ArchiveHash then
      raise ENar.Create('варіант NAR не збігається з його розпакованим вмістом');
    HasCard := CheckCard(Payload, Heading);
    if HasCard then
    begin
      if not ReadWhole(IncludeTrailingPathDelimiter(Payload) + 'package.card', Text) then
        raise ENar.Create('package.card зник під час інспекції NAR');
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
    if Stage <> '' then RemoveTree(Stage);
    if F <> nil then F.Free;
    if ZstdTempRoot <> '' then RemoveTree(ZstdTempRoot);
  end;
end;

{ Вибирає найвищий hw, не вищий за можливості CPU. Рівні чисельно тотожні WsmCpuLevel: 1..4. }
function SelectBestVariant(const VariantsDir, PackageStem: string; CpuLevel: Byte;
  out SelectedFile, SelectedHash: string; out SelectedLevel: Byte;
  out Reason: string; const TrustedKeysDir: string = '';
  RequireSignature: Boolean = False): Boolean;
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
  Found := FindFirst(Dir + '*', faAnyFile, SR) = 0;
  if not Found then
  begin
    Reason := 'у теці варіантів немає файлів .nar або .nar.zst';
    Exit;
  end;
  try
    repeat
      if (SR.Name <> '.') and (SR.Name <> '..') and IsNarArchiveName(SR.Name) then
      begin
        Path := Dir + SR.Name;
        if IsLink(Path) or not IsRegularFile(Path) then
          raise ENar.Create('варіант не є звичайним NAR-файлом: ' + Path);
        InspectNarCandidate(Path, Card, HasCard, Hash, TrustedKeysDir, RequireSignature);
        Inc(CandidateCount);
        if not HasCard then
          raise ENar.Create('варіант не має package.card: ' + Path);
        if Card.Id + '-' + Card.Version <> PackageStem then
          raise ENar.Create('варіант належить іншому пакету: ' +
            Card.Id + '-' + Card.Version + ', очікувався ' + PackageStem);
        if (Card.HardwareLevel < 1) or (Card.HardwareLevel > 4) then
          raise ENar.Create('варіант має недопустимий апаратний клас');
        { Виявляємо неоднозначність для ВСІХ рівнів, а не лише для
          найкращого на поточному CPU. Результат не залежить від порядку FindFirst. }
        if SeenLevel[Card.HardwareLevel] then
        begin
          if LevelHashes[Card.HardwareLevel] <> Hash then
            raise ENar.Create('неоднозначні варіанти ' +
              CardHardwareLevelName(Card.HardwareLevel) + ': різний вміст для одного класу');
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
  Result := True;
end;

function InstallRawNarWithHardware(const NarFile, Root, WantHash: string;
  out Dest: string; const NarInfoPath, TrustedKeysDir: string;
  RequireSignature: Boolean; out SignerKeyName: string;
  CpuLevel: Byte; const PackageStemOverride: string): Boolean;
var
  F: TFileStream;
  Name, Hash, Tmp, TmpRoot, Want, ExistingHash, Heading, InspectedHash: string;
  NarInfoText, NarInfoError, SignatureError: string;
  SignerKeyFingerprint, TrustError, PackageId: string;
  Card: TCard;
  HasCard: Boolean;
begin
  SignerKeyName := '';
  SignerKeyFingerprint := '';
  if (CpuLevel < 1) or (CpuLevel > 4) then
    raise ENar.Create('--cpu-level має бути v1..v4');
  if (TrustedKeysDir <> '') and (NarInfoPath = '') then
    raise ENar.Create('--trusted-keys потребує --narinfo або .narinfo поруч із NAR');
  if RequireSignature and ((NarInfoPath = '') or (TrustedKeysDir = '')) then
    raise ENar.Create('--require-signature потребує narinfo та --trusted-keys');

  RequireRegularInputFile(NarFile, 'архів пакета');
  InspectNarCandidate(NarFile, Card, HasCard, InspectedHash);
  if Card.HardwareLevel > CpuLevel then
    raise ENar.Create('пакет потребує ' + CardHardwareLevelName(Card.HardwareLevel) +
      ', машина має лише ' + CardHardwareLevelName(CpuLevel));

  if PackageStemOverride <> '' then
    Name := PackageStemOverride
  else
  begin
    Name := ExtractFileName(NarFile);
    if (Length(Name) > 4) and (LowerCase(Copy(Name, Length(Name) - 3, 4)) = '.nar') then
      Name := Copy(Name, 1, Length(Name) - 4);
  end;
  if not ValidPackageName(Name) then
    raise ENar.Create('недопустиме ім''я пакета (літери, цифри, . _ + -): ' + Name);
  if Length(Name) > CardPackageIdMax - HashChars - 1 then
    raise ENar.Create('ім''я пакета завелике: ID перевищить ' +
      IntToStr(CardPackageIdMax) + ' символи');
  { Fill the intended ID before card identity validation. A rejected install
    still reports its exact destination, but never creates or publishes it. }
  Dest := IncludeTrailingPathDelimiter(Root) + Name + '-' +
    Copy(InspectedHash, 1, HashChars);
  if HasCard and (Card.Id + '-' + Card.Version <> Name) then
    raise ENar.Create('ім''я пакета не збігається з package.card: очікується ' +
      Card.Id + '-' + Card.Version + ', отримано ' + Name);
  if (not HasCard) and (PackageStemOverride <> '') then
    raise ENar.Create('варіантний NAR зобов''язаний містити package.card');

  F := TFileStream.Create(NarFile, fmOpenRead or fmShareDenyWrite);
  try
    Hash := Sha256Stream(F);
    if Hash <> InspectedHash then
      raise ENar.Create('архів змінився після інспекції; повторіть вибір варіанта');
    if NarInfoPath <> '' then
    begin
      if not ReadWhole(NarInfoPath, NarInfoText) then
        raise ENar.Create('narinfo не знайдено: ' + NarInfoPath);
      if not NarInfoMatches(NarInfoText, Hash, QWord(F.Size), NarInfoError) then
        raise ENar.Create('narinfo не підтверджує архів: ' + NarInfoError);
      if Pos('Signature:', NarInfoText) > 0 then
      begin
        if TrustedKeysDir = '' then
          raise ENar.Create('narinfo має Signature, але --trusted-keys не задано');
        if not VerifyGuixNarInfoSignatureWithFingerprint(NarInfoText,
          TrustedKeysDir, SignerKeyName, SignerKeyFingerprint, SignatureError) then
          raise ENar.Create('підпис narinfo не підтверджено: ' + SignatureError);
      end
      else if RequireSignature then
        raise ENar.Create('narinfo не містить обов’язкового поля Signature');
    end;
    Want := LowerCase(WantHash);
    if Want <> '' then
    begin
      if (Length(Want) < HashChars) or (not IsHex(Want)) then
        raise ENar.Create('--hash має бути щонайменше ' + IntToStr(HashChars) + ' hex-літер');
      if Copy(Hash, 1, Length(Want)) <> Want then
        raise ENar.Create('хеш архіву ' + Hash + ' не збігається з очікуваним ' + Want);
    end;
    Dest := IncludeTrailingPathDelimiter(Root) + Name + '-' + Copy(Hash, 1, HashChars);
    if IsLink(Dest) or FileExists(Dest) then
      raise ENar.Create('шлях встановлення зайнятий не-каталогом пакета: ' + Dest);
    if DirectoryExists(Dest) then
    begin
      ExistingHash := InstalledNarHash(Dest);
      if ExistingHash <> Hash then
        raise ENar.Create('наявний пакет має інший вміст: колізія короткого хеша або змінені файли');
      CheckCard(Dest, Heading);
      PackageId := ExtractFileName(ExcludeTrailingPathDelimiter(Dest));
      RequireDependencies(Dest, PackageId, Root, CpuLevel);
      if SignerKeyName <> '' then
        if not WritePackageTrustReceipt(Root, PackageId, Hash, SignerKeyName,
          SignerKeyFingerprint, TrustError) then
          raise ENar.Create('пакет перевірено, але receipt підпису не збережено: ' + TrustError);
      Exit(False);
    end;
    if not ForceDirectories(Root) then
      raise ENar.Create('не вдалось створити сховище ' + Root);
    TmpRoot := CreateStageDir(Root, '.bazar-stage-');
    Tmp := IncludeTrailingPathDelimiter(TmpRoot) + 'payload';
    F.Position := 0;
    try
      NarUnpack(F, Tmp);
      ExistingHash := InstalledNarHash(Tmp);
      if ExistingHash <> Hash then
        raise ENar.Create('розпаковане дерево не збігається з SHA-256 вхідного NAR');
      CheckCard(Tmp, Heading);
      RequireDependencies(Tmp, ExtractFileName(ExcludeTrailingPathDelimiter(Dest)), Root, CpuLevel);
      if not RenameFile(Tmp, Dest) then
      begin
        if IsLink(Dest) or not DirectoryExists(Dest) then
          raise ENar.Create('не вдалось поставити пакет на місце: ' + Dest);
        if InstalledNarHash(Dest) <> Hash then
          raise ENar.Create('паралельно встановлений пакет має інший вміст: ' + Dest);
        CheckCard(Dest, Heading);
        PackageId := ExtractFileName(ExcludeTrailingPathDelimiter(Dest));
        RequireDependencies(Dest, PackageId, Root, CpuLevel);
        if SignerKeyName <> '' then
          if not WritePackageTrustReceipt(Root, PackageId, Hash, SignerKeyName,
            SignerKeyFingerprint, TrustError) then
            raise ENar.Create('пакет уже встановлено, але receipt підпису не збережено: ' + TrustError);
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
    if not WritePackageTrustReceipt(Root, PackageId, Hash, SignerKeyName,
      SignerKeyFingerprint, TrustError) then
      raise ENar.Create('пакет встановлено, але receipt підпису не збережено: ' + TrustError);
  end;
  Result := True;
end;

function InstallNarWithHardware(const NarFile, Root, WantHash: string;
  out Dest: string; const NarInfoPath, TrustedKeysDir: string;
  RequireSignature: Boolean; out SignerKeyName: string;
  CpuLevel: Byte; const PackageStemOverride: string): Boolean;
var EffectiveNarInfo, NarInfoText, TempRoot, RawNarFile, PackageStem: string;
  MaxOutputBytes: QWord;
begin
  if not IsNarZstdFile(NarFile) then
    Exit(InstallRawNarWithHardware(NarFile, Root, WantHash, Dest,
      NarInfoPath, TrustedKeysDir, RequireSignature, SignerKeyName,
      CpuLevel, PackageStemOverride));
  ResolveZstdNarInfo(NarFile, NarInfoPath, TrustedKeysDir, RequireSignature,
    EffectiveNarInfo, NarInfoText, MaxOutputBytes);
  PackageStem := PackageStemOverride;
  if PackageStem = '' then PackageStem := NarArchiveBaseName(NarFile);
  TempRoot := '';
  RawNarFile := MaterializeNarFileBounded(NarFile, TempRoot,
    'архів пакета', MaxOutputBytes);
  try
    Result := InstallRawNarWithHardware(RawNarFile, Root, WantHash, Dest,
      EffectiveNarInfo, TrustedKeysDir, RequireSignature, SignerKeyName,
      CpuLevel, PackageStem);
  finally
    if TempRoot <> '' then RemoveTree(TempRoot);
  end;
end;

{ Зворотна сумісність локальних викликів: базовий клас v1, без змін у старих тестах. }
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

{ Розпаковуємо в приватний staging-каталог і публікуємо лише повне дерево. }
procedure UnpackNarSafely(S: TStream; const DestPath: string);
var
  Dest, Parent, Stage, Payload, ArchiveHash, UnpackedHash: string;
begin
  Dest := ExpandFileName(DestPath);
  if IsLink(Dest) or DirectoryExists(Dest) or FileExists(Dest) then
    raise ENar.Create('призначення вже існує, не перезаписую: ' + Dest);
  Parent := ExtractFileDir(Dest);
  if Parent = '' then
    Parent := GetCurrentDir;
  if not ForceDirectories(Parent) then
    raise ENar.Create('не вдалось створити батьківський каталог: ' + Parent);
  Stage := CreateStageDir(Parent, '.bazar-unpack-');
  Payload := IncludeTrailingPathDelimiter(Stage) + 'payload';
  try
    S.Position := 0;
    ArchiveHash := Sha256Stream(S);
    S.Position := 0;
    NarUnpack(S, Payload);
    if IsLink(Payload) or not DirectoryExists(Payload) then
      raise ENar.Create('архів не містить звичайного каталогу верхнього рівня');
    UnpackedHash := InstalledNarHash(Payload);
    if UnpackedHash <> ArchiveHash then
      raise ENar.Create('розпаковане дерево не збігається з SHA-256 вхідного NAR');
    if IsLink(Dest) or DirectoryExists(Dest) or FileExists(Dest) then
      raise ENar.Create('призначення з''явилось під час розпакування: ' + Dest);
    if not RenameFile(Payload, Dest) then
      raise ENar.Create('не вдалось опублікувати розпакований каталог: ' + Dest);
  finally
    { Payload після успіху вже перейменовано; після помилки тут лишається
      лише наш приватний stage, який безпечно прибрати. }
    RemoveTree(Stage);
  end;
end;

{ Створює архів окремо й публікує його лише після повного запису. }
procedure PackNarSafely(const SourceDir, ArchivePath: string);
var
  Dest, Parent, Stage, Payload: string;
  F: TFileStream;
begin
  if IsLink(SourceDir) or not DirectoryExists(SourceDir) then
    raise ENar.Create('джерело пакування має бути звичайним каталогом: ' + SourceDir);
  Dest := ExpandFileName(ArchivePath);
  if IsLink(Dest) or FileExists(Dest) or DirectoryExists(Dest) then
    raise ENar.Create('архів уже існує, не перезаписую: ' + Dest);
  Parent := ExtractFileDir(Dest);
  if Parent = '' then
    Parent := GetCurrentDir;
  if not ForceDirectories(Parent) then
    raise ENar.Create('не вдалось створити батьківський каталог: ' + Parent);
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
      raise ENar.Create('призначення з''явилось під час пакування: ' + Dest);
    if not RenameFile(Payload, Dest) then
      raise ENar.Create('не вдалось опублікувати архів: ' + Dest);
  finally
    RemoveTree(Stage);
  end;
end;

procedure ListBazar(const Root: string; ShowTrust: Boolean);
var
  SR: TSearchRec;
  L: TStringList;
  I: Integer;
  PackageDir, SignerKeyName, SignerKeyFingerprint, TrustError: string;
begin
  L := TStringList.Create;
  try
    if FindFirst(IncludeTrailingPathDelimiter(Root) + '*', faDirectory, SR) = 0 then
    begin
      repeat
        if (SR.Name <> '.') and (SR.Name <> '..') and (SR.Name[1] <> '.') and ((SR.Attr and faDirectory) <> 0) then
          L.Add(SR.Name);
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
      PackageDir := IncludeTrailingPathDelimiter(Root) + L[I];
      if ReadPackageTrustReceiptForDir(Root, L[I], PackageDir,
        SignerKeyName, SignerKeyFingerprint, TrustError) then
        WriteLn(L[I], ' — підписав: ', SignerKeyName,
          ' (SHA-256 ключа ', SignerKeyFingerprint, ')')
      else if TrustError <> '' then
        WriteLn(L[I], ' — підпис не підтверджено: ', TrustError)
      else
        WriteLn(L[I], ' — підпис не зафіксовано');
    end;
  finally
    L.Free;
  end;
end;

{ ---------- самоперевірка ---------- }

var
  Failed: Integer = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  if Ok then
    WriteLn('ок    ', Name)
  else
  begin
    WriteLn('FAIL  ', Name, Detail);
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
  Hash, Stage, Payload, MetaText, Heading: string;
  F: TFileStream;
begin
  if IsLink(CacheFile) or not IsRegularFile(CacheFile) then
    raise ENar.Create('build cache має бути звичайним NAR-файлом: ' + CacheFile);
  InspectNarCandidate(CacheFile, Card, HasCard, Hash);
  if not HasCard then
    raise ENar.Create('build cache NAR не має package.card: ' + CacheFile);
  if Card.Id + '-' + Card.Version <> PackageStem then
    raise ENar.Create('build cache містить інший пакет: ' +
      Card.Id + '-' + Card.Version);
  if Card.HardwareLevel <> CpuLevel then
    raise ENar.Create('build cache має інший hw-рівень');
  if Card.Run = '' then
    raise ENar.Create('build cache package.card не має run');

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
begin
  BuiltLevel := 0;
  if not DetectCpuIsaLevel('/proc/cpuinfo', DetectedCpuLevel, Err) then
    raise ENar.Create('не вдалося підтвердити ISA поточного CPU: ' + Err);
  FullSourceDir := ExcludeTrailingPathDelimiter(ExpandFileName(SourceDir));
  if (FullSourceDir = '') or IsLink(FullSourceDir) or
     not DirectoryExists(FullSourceDir) then
    raise ENar.Create('теку вихідних кодів не знайдено або це symlink: ' + SourceDir);
  if not ReadWhole(IncludeTrailingPathDelimiter(FullSourceDir) +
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
  WriteLn('спільний CPU ISA з /proc/cpuinfo: v', DetectedCpuLevel,
    '; ціль збірки: v', CpuLevel);
  if Card.HardwareLevel <> CpuLevel then
    raise ENar.Create('package.card hw=' + CardHardwareLevelName(Card.HardwareLevel) +
      ' не збігається з вибраною ціллю ' + CardHardwareLevelName(CpuLevel));
  if Card.Run = '' then
    raise ENar.Create('package.card має оголосити run=ІМ''Я_ВИКОНУВАНОГО_ФАЙЛА');
  if not ReadWhole(IncludeTrailingPathDelimiter(FullSourceDir) + Card.Icon,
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

  SourceHash := NarHash(FullSourceDir);
  PackageStem := Card.Id + '-' + Card.Version;
  if (ExpectedPackageStem <> '') and (PackageStem <> ExpectedPackageStem) then
    raise ENar.Create('джерела належать ' + PackageStem +
      ', очікувався ' + ExpectedPackageStem);
  CacheKey := FpcBuildCacheKey(PackageStem, SourceHash, FpcVersion,
    TargetCPU, TargetOS, Profile);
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
  WriteLn('зібрано: ', PackageStem, ' для ',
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
    HasVariant := SelectBestVariant(VariantsDir, PackageStem, CpuLevel,
      SelectedFile, SelectedHash, SelectedLevel, Reason, TrustedKeysDir,
      RequireSignature);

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

  SelectedNarInfo := NarZstdSidecarPath(SelectedFile);
  if not FileExists(SelectedNarInfo) then
    SelectedNarInfo := '';
  if (WantHash <> '') and
     ((Length(WantHash) < HashChars) or not IsHex(LowerCase(WantHash))) then
    raise ENar.Create('--hash має бути щонайменше 7 hex-літер');
  if (WantHash <> '') and
     (Copy(SelectedHash, 1, Length(WantHash)) <> LowerCase(WantHash)) then
    raise ENar.Create('вибраний варіант не відповідає --hash');
  if InstallNarWithHardware(SelectedFile, Root, SelectedHash, Dest,
    SelectedNarInfo, TrustedKeysDir, RequireSignature, SignerKeyName,
    CpuLevel, PackageStem) then
    WriteLn('встановлено: ', Dest)
  else
    WriteLn('уже встановлено: ', Dest);
  WriteLn('варіант: ', CardHardwareLevelName(SelectedLevel), ' — ',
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
  { FIFO у package.card не є відсутньою карткою і не може бути відкритий. }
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
  Check('check: FIFO замість package.card відхиляється без блокування', Refused);
  RemoveTree(Dir);

  IconText := '';
  for I := 1 to CardIconSize do
    IconText := IconText + StringOfChar('.', CardIconSize) + #10;

  { Значок теж читається як metadata і мусить бути звичайним файлом. }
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
  Check('check: FIFO замість значка відхиляється без блокування', Refused);
  RemoveTree(Dir);

  { run не читається, але також має бути звичайним файлом. }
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
  Check('check: FIFO замість run відхиляється', Refused);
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
  { Захист має працювати і під час створення архіву, а не лише його читання. }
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
    Check('NAR pack: надмірна глибина дерева відхиляється',
          Refused and (M.Size > 0));
  finally
    M.Free;
  end;

  { PackNarSafely не публікує частковий NAR і прибирає власний stage. }
  Dest := Root + PathDelim + 'nar-pack-depth.nar';
  Refused := False;
  try
    PackNarSafely(PackRoot, Dest);
  except
    on ENar do
      Refused := True;
  end;
  Check('bazar pack: надмірна глибина не лишає архіву або staging',
        Refused and (not FileExists(Dest)) and
        (not DirectoryExists(Root + PathDelim + '.bazar-pack-' + IntToStr(GetProcessID))));
  RemoveTree(PackRoot);

{$IFDEF UNIX}
  { FIFO не є звичайним файлом: читання його як файла могло б зависнути. }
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
    Check('NAR pack: FIFO відхиляється замість читання як звичайного файла', Refused);
  finally
    M.Free;
  end;
  RemoveTree(SpecialRoot);

  { Імена, які розпаковувач відхиляє для переносимості, не можна запакувати. }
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
    Check('NAR pack: непереносиме ім''я з backslash відхиляється', Refused);
  finally
    M.Free;
  end;
  RemoveTree(SpecialRoot);

  { Немає права читати вкладений каталог — не можна мовчки хешувати його як порожній. }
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
      Check('NAR pack: помилка читання каталогу відхиляється, а не дає порожній вузол',
            Refused);
    finally
      fpChmod(LockedPath, &700);
      M.Free;
    end;
    RemoveTree(LockedRoot);
  end;
{$ENDIF}

  { Межове значення рівно 1 MiB лишається допустимим з обох боків формату.
    Файловий потік тут навмисний: тестуємо контракт TStream без тимчасового
    мегабайтного буфера TMemoryStream, який приховував би помилки керування
    пам'яттю від самого записувача. }
  TokenPath := Root + PathDelim + 'nar-token-limit.bin';
  Data := StringOfChar('x', NarMaxToken);
  F := TFileStream.Create(TokenPath, fmCreate);
  try
    PutStr(F, Data);
    Check('NAR put: службовий рядок рівно 1 MiB приймається',
          F.Size = NarMaxToken + 8);
  finally
    F.Free;
    DeleteFile(TokenPath);
    Data := '';
  end;

  { Записувач не має створювати службові рядки, які читач не прийме. }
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
    Check('NAR put: службовий рядок понад 1 MiB відхиляється до запису',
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
    Check('NAR: надмірна глибина дерева відхиляється без публікації',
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
    Check('NAR: надмірна кількість вузлів відхиляється без публікації',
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

  Check('залежності: усі відсутні точні ID перелічено',
        (not DependencyStatus(Candidate, CandidateId, Root, Missing, Cycle, Problem)) and
        (Pos(DepId, Missing) > 0) and (Pos('other-1.0-abcdef1', Missing) > 0) and
        (Cycle = '') and (Problem = ''));

  { Побудувати справжній directory-ID: хеш береться з NAR-представлення теки. }
  DepSource := Root + PathDelim + 'dep-content';
  ForceDirectories(DepSource);
  WriteFile(DepSource + PathDelim + 'package.card',
    'card=1' + #10 + 'id=dep' + #10 + 'version=1.0' + #10 +
    'title=Залежність' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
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
    raise ENar.Create('не вдалось підготувати тестову залежність');
  WriteFile(Candidate + PathDelim + 'package.card',
    'card=2' + #10 + 'id=candidate' + #10 + 'version=1.0' + #10 +
    'title=Кандидат' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 + 'needs.1=' + DepId + #10);
  Check('залежності: встановлений точний ID і вміст приймаються',
        DependencyStatus(Candidate, CandidateId, Root, Missing, Cycle, Problem));

  { Каталог має відповідати id/version, записаним у власній картці. }
  MismatchSource := Root + PathDelim + 'identity-mismatch';
  ForceDirectories(MismatchSource);
  WriteFile(MismatchSource + PathDelim + 'package.card',
    'card=1' + #10 + 'id=spoofed' + #10 + 'version=1.0' + #10 +
    'title=Інша ідентичність' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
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
    raise ENar.Create('не вдалось підготувати тест невідповідної ідентичності');
  WriteFile(Candidate + PathDelim + 'package.card',
    'card=2' + #10 + 'id=candidate' + #10 + 'version=1.0' + #10 +
    'title=Кандидат' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 + 'needs.1=' + MismatchId + #10);
  Check('залежності: id/version картки мусять збігатися з точним ID каталогу',
        (not DependencyStatus(Candidate, CandidateId, Root, Missing, Cycle, Problem)) and
        (Pos('ID картки', Problem) > 0) and (Missing = '') and (Cycle = ''));
  WriteFile(Candidate + PathDelim + 'package.card',
    'card=2' + #10 + 'id=candidate' + #10 + 'version=1.0' + #10 +
    'title=Кандидат' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 + 'needs.1=' + DepId + #10);

  { Пакет із синтаксично правильною карткою, але без заявленого значка, не є залежністю. }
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
    raise ENar.Create('не вдалось підготувати залежність без значка');
  WriteFile(Candidate + PathDelim + 'package.card',
    'card=2' + #10 + 'id=candidate' + #10 + 'version=1.0' + #10 +
    'title=Кандидат' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 + 'needs.1=' + InvalidIconId + #10);
  Check('залежності: пакет без заявленого значка відхиляється',
        (not DependencyStatus(Candidate, CandidateId, Root, Missing, Cycle, Problem)) and
        (Pos('значка', Problem) > 0));

  { Так само картка не може оголосити програму, якої в пакеті немає. }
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
    raise ENar.Create('не вдалось підготувати залежність без програми');
  WriteFile(Candidate + PathDelim + 'package.card',
    'card=2' + #10 + 'id=candidate' + #10 + 'version=1.0' + #10 +
    'title=Кандидат' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 + 'needs.1=' + InvalidRunId + #10);
  Check('залежності: пакет без оголошеної програми відхиляється',
        (not DependencyStatus(Candidate, CandidateId, Root, Missing, Cycle, Problem)) and
        (Pos('програми', Problem) > 0));

{$IFDEF UNIX}
  { Спеціальні вузли в metadata не можна відкривати як файли: FIFO зависає
    без writer-а. Перевіряємо обидва шляхи, які раніше читали metadata. }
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
  Check('залежності: FIFO замість значка відхиляється без блокування',
        Refused and (Pos('значка', Problem) > 0) and
        (Pos('не є звичайним файлом', Problem) > 0));
  if not (Refused and (Pos('значка', Problem) > 0) and
      (Pos('не є звичайним файлом', Problem) > 0)) then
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
  Check('залежності: FIFO замість run відхиляється без блокування',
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
  Check('залежності: FIFO замість package.card відхиляється без блокування',
        (not DependencyStatus(Candidate, CandidateId, Root, Missing, Cycle, Problem)) and
        (Problem <> ''));
  Refused := False;
  try
    CheckCard(FifoCardDir, Problem);
  except
    on ENar do
      Refused := True;
  end;
  Check('bazar check: FIFO замість package.card відхиляється без блокування', Refused);

  Refused := False;
  try
    CheckCard(FifoIconDir, Problem);
  except
    on ENar do
      Refused := True;
  end;
  Check('bazar check: FIFO замість значка відхиляється без блокування', Refused);

  Refused := False;
  try
    CheckCard(FifoRunDir, Problem);
  except
    on ENar do
      Refused := True;
  end;
  Check('bazar check: FIFO замість run відхиляється без блокування', Refused);
{$ENDIF}

  { Прибираємо тестові ID до перевірки транзитивного графа. }
  WriteFile(Candidate + PathDelim + 'package.card',
    'card=2' + #10 + 'id=candidate' + #10 + 'version=1.0' + #10 +
    'title=Кандидат' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 + 'needs.1=' + DepId + #10);
  RemoveTree(InvalidIconDir);
  RemoveTree(InvalidRunDir);

  { Транзитивний пакет сам вимагає ще один, якого немає у сховищі. }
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
    raise ENar.Create('не вдалось підготувати транзитивну тестову залежність');
  WriteFile(Candidate + PathDelim + 'package.card',
    'card=2' + #10 + 'id=candidate' + #10 + 'version=1.0' + #10 +
    'title=Кандидат' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 + 'needs.1=' + TransitId + #10);
  Check('залежності: відсутню транзитивну залежність знайдено',
        (not DependencyStatus(Candidate, CandidateId, Root, Missing, Cycle, Problem)) and
        (Pos(GhostId, Missing) > 0) and (Cycle = '') and (Problem = ''));
  WriteFile(Candidate + PathDelim + 'package.card',
    'card=2' + #10 + 'id=candidate' + #10 + 'version=1.0' + #10 +
    'title=Кандидат' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 + 'needs.1=' + DepId + #10);

  CardPath := DepDir + PathDelim + 'package.card';
  DeleteFile(CardPath);
  ForceDirectories(CardPath);
  Check('залежності: каталог замість картки відхиляється',
        (not DependencyStatus(Candidate, CandidateId, Root, Missing, Cycle, Problem)) and
        (Problem <> ''));
  RemoveTree(CardPath);

  WriteFile(DepDir + PathDelim + 'package.card',
    'card=2' + #10 + 'id=dep' + #10 + 'version=1.0' + #10 +
    'title=Залежність' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
    'system=0.1' + #10 + 'icon=icon.txt' + #10 + 'needs.1=' + CandidateId + #10);
  Check('залежності: цикл показано окремо',
        (not DependencyStatus(Candidate, CandidateId, Root, Missing, Cycle, Problem)) and
        (Cycle <> '') and (Problem = ''));

  { Інтеграційний тест: install має відмовити до публікації каталогу. }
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
  Check('install: пакет із відсутньою залежністю не публікується',
        Refused and (Dest <> '') and (not DirectoryExists(Dest)));

  { Навіть коренева картка мусить відповідати імені архіву/каталогу. }
  Src := Root + PathDelim + 'spoof-root';
  ForceDirectories(Src);
  WriteFile(Src + PathDelim + 'package.card',
    'card=1' + #10 + 'id=real-package' + #10 + 'version=1.0' + #10 +
    'title=Підміна кореня' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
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
  Check('install: картка не може видати root-пакет за інший id/version',
        Refused and (Dest <> '') and (not DirectoryExists(Dest)));

  { Позитивний шлях через реальний NAR: залежність встановлено за її точним ID. }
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
  Check('install: пакет із наявною точною залежністю встановлюється',
        Fresh and DirectoryExists(Dest));
  RequiresId := ExtractFileName(ExcludeTrailingPathDelimiter(Dest));
  Check('install: точний хеш наявної залежності збігається',
        DependencyStatus(Dest, RequiresId, InstallRoot, Missing, Cycle, Problem));

  { check не має довіряти зміненій package.card навіть тоді, коли вона синтаксично дійсна.
    Інакше після встановлення можна прибрати needs і приховати залежність. }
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
  Check('check: змінена package.card не може приховати needs', Refused);

  { Зворотний індекс не має довіряти підміненій картці споживача. }
  Refused := False;
  try
    RemoveInstalled(DepId, InstallRoot);
  except
    on ENar do
      Refused := True;
  end;
  Check('remove: підміна package.card не приховує зворотну залежність',
        Refused and DirectoryExists(InstallRoot + PathDelim + DepId));

  WriteFile(CardPath, OriginalCard);

  { Вилучення картки не перетворює пакет із пошкодженим ID на legacy-пакет. }
  if not DeleteFile(CardPath) then
    raise ENar.Create('не вдалося прибрати тестову package.card');
  Refused := False;
  try
    RemoveInstalled(DepId, InstallRoot);
  except
    on ENar do
      Refused := True;
  end;
  Check('remove: видалена package.card не приховує зворотну залежність',
        Refused and DirectoryExists(InstallRoot + PathDelim + DepId));
  WriteFile(CardPath, OriginalCard);

{$IFDEF UNIX}
  { Посилання на теку може не мати faDirectory; сканер мусить побачити його через lstat. }
  LinkPath := InstallRoot + PathDelim + 'shadow-package';
  if fpSymlink(PChar(Dest), PChar(LinkPath)) <> 0 then
    raise ENar.Create('не вдалося створити тестове посилання на пакет');
  Refused := (not FindInstalledDependents(DepId, InstallRoot, Dependents, Problem)) and
             (Problem <> '');
  Check('remove: зворотна перевірка відхиляє symlink-запис сховища', Refused);
  if not DeleteFile(LinkPath) then
    raise ENar.Create('не вдалося прибрати тестове посилання на пакет');
{$ENDIF}

  { Зміна файлів у вже встановленій залежності не повинна лишатися непомітною. }
  DepDir := InstallRoot + PathDelim + DepId;
  WriteFile(DepDir + PathDelim + 'payload', 'tampered after install');
  Check('залежності: змінений вміст відхиляється, навіть коли каталог існує',
        (not DependencyStatus(Dest, RequiresId, InstallRoot, Missing, Cycle, Problem)) and
        (Pos('хеш вмісту', Problem) > 0));
  Refused := False;
  try
    InstallNar(Archive, InstallRoot, '', Dest);
  except
    on ENar do
      Refused := True;
  end;
  Check('install: не приймає пакет із підміаною встановленою залежністю', Refused);

  { Повертаємо тестову залежність у контрольний стан перед перевіркою remove. }
  WriteFile(DepDir + PathDelim + 'payload', 'dependency');
  Check('залежності: відновлений payload знову проходить перевірку',
        DependencyStatus(Dest, RequiresId, InstallRoot, Missing, Cycle, Problem));

  { Не можна видалити залежність, поки її потребує встановлений пакет. }
  Refused := False;
  try
    RemoveInstalled(DepId, InstallRoot);
  except
    on ENar do
      Refused := True;
  end;
  Check('remove: залежність захищено від видалення', Refused and DirectoryExists(DepDir));

  { Спочатку видаляємо споживача, а тоді стає можливим видалити залежність. }
  RemoveInstalled(RequiresId, InstallRoot);
  Check('remove: залежний пакет видалено', not DirectoryExists(Dest));
  RemoveInstalled(DepId, InstallRoot);
  Check('remove: більше не потрібна залежність видалена', not DirectoryExists(DepDir));

  RemoveTree(Root);
end;

procedure InstallSelfTest;
var
  Root, Src, ReorderedSrc, NarF, Dest, Dest2, Full, BazarRoot, Outside, ForeignStage, AtomicOut, AtomicStage, Heading: string;
  PackOut, PackExisting, PackStage, PackedHash, ExpectedHash: string;
  LongSource, LongArchive, LongName, LongRoot, LongDest: string;
  TooLongSource, TooLongArchive, TooLongName, TooLongRoot, TooLongDest: string;
  NulTarget, ArchiveLink, ArchiveFifo, RejectedRoot, FifoPath: string;
  F: TFileStream;
  Fresh, Refused: Boolean;
  Icon: TCardIcon;
  Row: Integer;
begin
  Check('sha256 порожнього рядка',
        Sha256String('') = 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855');
  Check('sha256 «abc»',
        Sha256String('abc') = 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
  Check('sha256 довгого вхідного (кордон блока 55/56/64 байти)',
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
  WriteFile(Src + PathDelim + 'README', 'привіт з /bazar');
  NarF := Root + PathDelim + 'hello-1.0.nar';
  PackOut := Root + PathDelim + 'packed.nar';
  PackStage := Root + PathDelim + '.bazar-pack-' + IntToStr(GetProcessID);
  PackNarSafely(Src, PackOut);

{$IFDEF UNIX}
  { install must reject archive path indirection/special nodes before opening. }
  ArchiveLink := Root + PathDelim + 'archive-link.nar';
  if fpSymlink(PChar(PackOut), PChar(ArchiveLink)) <> 0 then
    raise ENar.Create('не вдалося створити symlink архіву для self-test');
  RejectedRoot := Root + PathDelim + 'install-symlink-archive';
  Refused := False;
  try
    InstallNarWithTrust(ArchiveLink, RejectedRoot, '', Dest, '', '', False, Full);
  except
    on ENar do
      Refused := True;
  end;
  Check('install: symlink замість NAR відхиляється до відкриття',
        Refused and not DirectoryExists(RejectedRoot));

  Refused := False;
  try
    RequirePackageMatchesArchive(Src, ArchiveLink);
  except
    on ENar do
      Refused := True;
  end;
  Check('check --archive: symlink замість NAR відхиляється до відкриття', Refused);
  fpUnlink(PChar(ArchiveLink));

  ArchiveFifo := Root + PathDelim + 'archive-fifo.nar';
  if fpMkFifo(PChar(ArchiveFifo), &600) <> 0 then
    raise ENar.Create('не вдалося створити FIFO архіву для self-test');
  RejectedRoot := Root + PathDelim + 'install-fifo-archive';
  Refused := False;
  try
    InstallNarWithTrust(ArchiveFifo, RejectedRoot, '', Dest, '', '', False, Full);
  except
    on ENar do
      Refused := True;
  end;
  Check('install: FIFO замість NAR відхиляється без блокування',
        Refused and not DirectoryExists(RejectedRoot));

  Refused := False;
  try
    RequirePackageMatchesArchive(Src, ArchiveFifo);
  except
    on ENar do
      Refused := True;
  end;
  Check('check --archive: FIFO замість NAR відхиляється без блокування', Refused);
  fpUnlink(PChar(ArchiveFifo));
{$ENDIF}

  F := TFileStream.Create(PackOut, fmOpenRead or fmShareDenyWrite);
  try
    PackedHash := Sha256Stream(F);
  finally
    F.Free;
  end;
  ExpectedHash := Sha256String(PackToString(Src));
  Check('pack: опублікований архів повний і байт-у-байт детермінований',
        (PackedHash = ExpectedHash) and (not DirectoryExists(PackStage)));
  Check('NAR hash: потоковий SHA-256 збігається з еталонними байтами',
        NarHash(Src) = ExpectedHash);

  { Однакове дерево, створене в іншому порядку, має ті самі NAR-байти. }
  ReorderedSrc := Root + PathDelim + 'hello-reordered';
  ForceDirectories(ReorderedSrc);
  WriteFile(ReorderedSrc + PathDelim + 'README', 'привіт з /bazar');
  ForceDirectories(ReorderedSrc + PathDelim + 'bin');
  WriteFile(ReorderedSrc + PathDelim + 'bin' + PathDelim + 'hello', 'echo hello');
  Check('NAR: порядок створення файлів не впливає на байти архіву',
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
  Check('pack: наявний архів не перезаписується',
        Refused and (ReadFileText(PackExisting) = 'preserve-existing-archive'));

  PackOut := Root + PathDelim + 'failed.nar';
  Refused := False;
  try
    PackNarSafely(Root + PathDelim + 'missing-source', PackOut);
  except
    on ENar do
      Refused := True;
  end;
  Check('pack: хибне джерело не залишає архіву або staging',
        Refused and (not FileExists(PackOut)) and (not DirectoryExists(PackStage)));

  { Найдовший допустимий package basename дає ID рівно CardPackageIdMax. }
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
  Check('install: ID рівно 103 символи приймається й має спільну граматику',
        Fresh and (Length(ExtractFileName(LongDest)) = CardPackageIdMax) and
        CardPackageIdValid(ExtractFileName(LongDest)) and DirectoryExists(LongDest));
  RemoveInstalled(ExtractFileName(LongDest), LongRoot);
  Check('remove: пакет граничної довжини залишається видалимим', not DirectoryExists(LongDest));

  { Один зайвий байт у basename робив би ID неканонічним та невидалимим. }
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
  Check('install: ID понад 103 символи відхиляється до створення сховища',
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
    Check('install: зайнятий staging-ID не очищає чужий каталог',
          FileExists(ForeignStage + PathDelim + 'keep'));
    RemoveTree(ForeignStage);
    Check('install: пакет у папці ім''я-версія-7hex хеша архіву',
          Fresh and (ExtractFileName(Dest) = 'hello-1.0-' + Copy(Full, 1, 7)) and
          FileExists(Dest + PathDelim + 'README') and FileExists(Dest + PathDelim + 'bin' + PathDelim + 'hello'));
    Check('install: повторне встановлення нічого не міняє',
          (not InstallNar(NarF, Root + PathDelim + 'bazar', Copy(Full, 1, 12), Dest2)) and (Dest2 = Dest));
    Refused := False;
    try
      RequirePackageMatchesArchive(Dest, NarF);
    except
      on ENar do
        Refused := True;
    end;
    Check('check --archive: повний SHA-256 збігається з оригінальним NAR', not Refused);

{$IFDEF UNIX}
    { FIFO на вході check/unpack треба відхилити до TFileStream.Create. }
    FifoPath := Root + PathDelim + 'archive-input.pipe';
    if fpMkFifo(PChar(FifoPath), &600) <> 0 then
      raise ENar.Create('не вдалося створити FIFO архіву для self-test');

    Refused := False;
    try
      RequirePackageMatchesArchive(Dest, FifoPath);
    except
      on ENar do
        Refused := True;
    end;
    Check('check --archive: FIFO відхиляється до відкриття', Refused);

    Refused := False;
    try
      RequireRegularInputFile(FifoPath, 'архів для unpack');
    except
      on ENar do
        Refused := True;
    end;
    Check('unpack: FIFO відхиляється до відкриття', Refused);
    if fpUnlink(PChar(FifoPath)) <> 0 then
      raise ENar.Create('не вдалося прибрати FIFO архіву після self-test');
{$ENDIF}

    WriteFile(Dest + PathDelim + 'README', 'modified after installation');
    Refused := False;
    try
      RequirePackageMatchesArchive(Dest, NarF);
    except
      on ENar do
        Refused := True;
    end;
    Check('check --archive: повний SHA-256 виявляє змінений вміст', Refused);
    Refused := False;
    try
      InstallNar(NarF, Root + PathDelim + 'bazar', '', Dest2);
    except
      on ENar do
        Refused := True;
    end;
    Check('install: змінений каталог не приймається як той самий пакет', Refused);
    WriteFile(Dest + PathDelim + 'README', 'привіт з /bazar');

    Check('install: власний staging-каталог прибрано після встановлення',
          not DirectoryExists(BazarRoot + PathDelim + '.bazar-stage-' + IntToStr(GetProcessID) + '-1'));

    Refused := False;
    try
      InstallNar(NarF, Root + PathDelim + 'bazar2', 'deadbeef', Dest2);
    except
      on ENar do
        Refused := True;
    end;
    Check('install: чужий --hash відхиляється до розпакування, сховище не створюється',
          Refused and (not DirectoryExists(Root + PathDelim + 'bazar2')));

    WriteFile(Root + PathDelim + 'broken.nar', Copy(PackToString(Src), 1, 100));
    Refused := False;
    try
      InstallNar(Root + PathDelim + 'broken.nar', Root + PathDelim + 'bazar3', '', Dest2);
    except
      on ENar do
        Refused := True;
    end;
    Check('install: пошкоджений архів відхиляється й не лишає напіврозпакованого',
          Refused and (not DirectoryExists(Dest2)));

    { unpack публікує тільки повний каталог і прибирає stage після помилки. }
    AtomicOut := Root + PathDelim + 'atomic-unpack';
    F := TFileStream.Create(NarF, fmOpenRead or fmShareDenyWrite);
    try
      UnpackNarSafely(F, AtomicOut);
    finally
      F.Free;
    end;
    Check('unpack: повний каталог з''явився лише після успішної розпаковки',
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
    Check('unpack: пошкоджений NAR не лишає часткового каталогу або stage',
          Refused and (not DirectoryExists(AtomicOut)) and
          (not FileExists(AtomicOut)) and (not DirectoryExists(AtomicStage)));

    { Некоректна symlink-ціль мусить пройти через той самий атомарний cleanup. }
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
    Check('unpack: NUL у symlink відхиляється без залишку каталогу або stage',
          Refused and (not DirectoryExists(AtomicOut)) and
          (not FileExists(AtomicOut)) and (not DirectoryExists(AtomicStage)));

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
    Check('unpack: наявне призначення не перезаписується',
          Refused and FileExists(Outside + PathDelim + 'keep'));

    Refused := False;
    try
      InstallNar(Root + PathDelim + '..bad.nar', Root + PathDelim + 'bazar4', '', Dest2);
    except
      on ENar do
        Refused := True;
    end;
    Check('install: ім''я пакета з крапки на початку відхиляється', Refused);

    { картка пакета: правила системи при встановленні }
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
    Check('install: картка без файла значка відхиляється й не лишає пакета',
          Refused and (not DirectoryExists(Dest2)));

    WriteFile(Src + PathDelim + 'icon.txt', StringOfChar('.', 32) + #10);   { один рядок замість 32 }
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
    Check('install: значок не 32x32 відхиляється', Refused and (not DirectoryExists(Dest2)));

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
    Check('install: пакет з дійсною карткою й значком ставиться',
          InstallNar(NarF, Root + PathDelim + 'bazar5', '', Dest2) and
          FileExists(Dest2 + PathDelim + 'package.card'));
    Check('check: дійсна картка дає заголовок «Картка 1.0»',
          CheckCard(Dest2, Heading) and (Heading = 'Картка 1.0'));

    { Метадані не повинні виводити читача за межі пакета через symlink. }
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
      raise ENar.Create('не вдалося створити symlink package.card у самотесті');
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
    Check('install: symlink package.card поза пакетом відхиляється',
          Refused and (not DirectoryExists(Dest2)));

    Src := Root + PathDelim + 'icon-link-1.0';
    ForceDirectories(Src);
    WriteFile(Src + PathDelim + 'package.card',
      'card=1' + #10 + 'id=icon-link' + #10 + 'version=1.0' + #10 + 'title=Картка' + #10 +
      'licence=LicenseRef-VOLNOSTI' + #10 + 'system=0.1' + #10 + 'icon=icon.txt' + #10);
    WriteFile(Outside + PathDelim + 'outside-icon.txt', Heading);
    if fpSymlink(PChar(Outside + PathDelim + 'outside-icon.txt'),
                 PChar(Src + PathDelim + 'icon.txt')) <> 0 then
      raise ENar.Create('не вдалося створити symlink значка у самотесті');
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
    Check('install: symlink значка поза пакетом відхиляється',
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
      raise ENar.Create('не вдалося створити symlink WASM у самотесті');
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
    Check('install: symlink WASM-модуля поза пакетом відхиляється',
          Refused and (not DirectoryExists(Dest2)));
{$ENDIF}

    { Не читаємо метадані необмеженого розміру в пам'ять. }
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
    Check('check: метадані понад 1 MiB відхиляються до читання', Refused);

{$IFDEF UNIX}
    Check('remove: тестовий пакет справді містить символьне посилання',
          IsLink(Dest + PathDelim + 'outside-link'));
{$ENDIF}
    { Видаляємо лише пакет за його точним ім'ям-хешем. }
    RemoveInstalled(ExtractFileName(Dest), BazarRoot);
    Check('remove: каталог пакета видалено, корінь сховища збережено',
          (not DirectoryExists(Dest)) and DirectoryExists(BazarRoot));
{$IFDEF UNIX}
    Check('remove: символьне посилання видалено без видалення його зовнішньої цілі',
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
    Check('remove: шлях traversal відхиляється', Refused and FileExists(Outside + PathDelim + 'keep'));

    Refused := False;
    try
      RemoveInstalled('hello-0123456', BazarRoot);
    except
      on ENar do
        Refused := True;
    end;
    Check('remove: ID без сегмента версії відхиляється', Refused);

    Refused := False;
    try
      RemoveInstalled('hello-1.0-fffffff', BazarRoot);
    except
      on ENar do
        Refused := True;
    end;
    Check('remove: невстановлений ID відхиляється', Refused and DirectoryExists(BazarRoot));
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
  Check('narinfo: Nix32 hash із реального Guix narinfo кодується точно',
    NarInfoHashNixBase32('40cb870afc170adee79fb535cfcc1270ee03a9e0cbdfa576f2e1e6039c163290') =
      '141j2sf07rp1y9vabpybw2lh7vkh2b6cyddmkzkxw2hpzh58gjs0');

  Check('signature gate: коректний NarHash/NarSize приймається',
    NarInfoMatches(InfoText, Hash, ArchiveSize, ErrorText));
{$IFDEF UNIX}
  { The standalone file API must reject FIFO before opening it. }
  FifoPath := Root + PathDelim + 'fifo.narinfo';
  if fpMkFifo(PChar(FifoPath), &600) <> 0 then
    raise ENar.Create('не вдалося створити FIFO narinfo для самотесту');
  Check('narinfo API: FIFO відхиляється до відкриття',
    not VerifyNarInfoFile(FifoPath, Hash, ArchiveSize, ErrorText));
  fpUnlink(PChar(FifoPath));
{$ENDIF}

  InstallRoot := Root + PathDelim + 'install-good';
  Check('install: unsigned narinfo дозволений лише коли Signature не вимагається',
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
  Check('install: підміна NarHash блокує публікацію до staging',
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
  Check('install: підміна NarSize блокує публікацію до staging',
    Refused and not DirectoryExists(Root + PathDelim + 'install-bad-size'));

  TrustedRoot := Root + PathDelim + 'trusted-keys';
  if not CreateDir(TrustedRoot) then
    raise ENar.Create('не вдалося створити тестовий каталог довіри');

  WriteFile(InfoPath, InfoText);
  Refused := False;
  try
    InstallNarWithTrust(Archive, Root + PathDelim + 'install-signature-required',
      '', Dest, InfoPath, TrustedRoot, True, SignerKeyName);
  except
    on ENar do
      Refused := True;
  end;
  Check('install: --require-signature відхиляє narinfo без Signature',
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
  Check('install: Signature не ігнорується без каталогу довірених ключів',
    Refused and not DirectoryExists(Root + PathDelim + 'install-untrusted-signature'));

  Refused := False;
  try
    InstallNarWithTrust(Archive, Root + PathDelim + 'install-invalid-signature',
      '', Dest, InfoPath, TrustedRoot, False, SignerKeyName);
  except
    on ENar do
      Refused := True;
  end;
  Check('install: некоректний Signature блокує публікацію до staging',
    Refused and not DirectoryExists(Root + PathDelim + 'install-invalid-signature'));

  RemoveTree(Root);
end;

procedure RunNarInfoSelfTest;
begin
  Failed := 0;
  NarInfoSelfTest;
  if Failed = 0 then
    WriteLn('усі перевірки narinfo/Signature пройдено')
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
    { Відмінний payload потрібен, щоб самотест міг створити два різні
      архіви одного hw-класу з однаковою назвою/версією пакета. }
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

    { Кращий v3 стоїть першим; два різні v1 нижчі за нього.
      Конфлікт v1 все одно має бути виявлений, незалежно від порядку обходу. }
    AmbiguousV3File := Ambiguous + PathDelim + 'a-v3.nar';
    AmbiguousV1AFile := Ambiguous + PathDelim + 'z-v1-a.nar';
    AmbiguousV1BFile := Ambiguous + PathDelim + 'z-v1-b.nar';
    BuildVariant('v3', AmbiguousV3Source, AmbiguousV3File);
    BuildVariant('v1', AmbiguousV1ASource, AmbiguousV1AFile);
    BuildVariant('v1', AmbiguousV1BSource, AmbiguousV1BFile);

    InspectNarCandidate(V1File, Card, HasCard, V1Hash);
    InspectNarCandidate(V3File, Card, HasCard, V3Hash);
    Check('NAR-хеш змінюється разом з апаратним класом', V1Hash <> V3Hash);

    CheckWithReason('CPU v2 вибирає v1 серед v1/v3',
      SelectBestVariant(Variants, 'hello-1.0', 2,
        SelectedFile, SelectedHash, SelectedLevel, Reason) and
      (ExtractFileName(SelectedFile) = 'candidate-v1.nar') and
      (SelectedLevel = 1), Reason);
    CheckWithReason('CPU v3 вибирає v3 серед v1/v3',
      SelectBestVariant(Variants, 'hello-1.0', 3,
        SelectedFile, SelectedHash, SelectedLevel, Reason) and
      (ExtractFileName(SelectedFile) = 'candidate-v3.nar') and
      (SelectedLevel = 3), Reason);
    CheckWithReason('CPU v4 вибирає найкращий наявний v3, а не шукає v4',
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
    CheckWithReason('різні нижчі варіанти одного hw-класу теж відхиляються',
      Refused and (Pos('неоднозначні варіанти', Reason) > 0), Reason);
    Check('лише v4 на CPU v3 відхиляється з конкретною причиною',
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
    Check('install не публікує v4 на CPU v3',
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
      Check('install приймає sidecar narinfo із точними hash і size',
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
      Check('install відхиляє narinfo від іншого апаратного варіанта',
        Refused and not DirectoryExists(BadNarInfoStore));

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
      Check('install --require-signature відхиляє варіант без sidecar narinfo',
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
      Check('install --require-signature відхиляє sidecar без Signature',
        Refused and not DirectoryExists(MissingSignatureStore));
      CheckWithReason('встановлена package.card зберігає апаратний клас v3',
        CheckCard(Dest, Heading) and
        ReadWhole(IncludeTrailingPathDelimiter(Dest) + 'package.card', CardText) and
        CardParse(CardText, Card, Err) and (Card.HardwareLevel = 3), Err);

      { Перевіряємо не лише вибір кореневого пакета: вже встановлена залежність
        v3 не може бути непомітно використана батьківським пакетом на CPU v2. }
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

      CheckWithReason('граф залежностей відхиляє вже встановлений v3 на CPU v2',
        (not DependencyStatusForCpuLevel(AppSource, 'client-1.0-abcdef0',
          Store, 2, Missing, Cycle, DependencyProblem)) and
        (Pos('x86-64-v3', DependencyProblem) > 0), DependencyProblem);
      CheckWithReason('граф залежностей приймає той самий v3 на CPU v3',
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
      Check('install не публікує батьківський пакет із несумісною v3-залежністю',
        Refused and (AppDest <> '') and not DirectoryExists(AppDest));

      Fresh := InstallNarWithHardware(AppArchive, Store, '', AppDest, '', '', False,
        SignerKeyName, 3, 'client-1.0');
      Check('install публікує батьківський пакет, коли його v3-залежність сумісна',
        Fresh and DirectoryExists(AppDest));
    end
    else
      CheckWithReason('install публікує саме вибраний hw-варіант під NAR-хешем', False, Reason);
  finally
    RemoveTree(Root);
  end;
end;

procedure CpuIsaEvidenceSelfTest;
const
  V4Flags = 'sse2 lm cx16 lahf_lm popcnt pni ssse3 sse4_1 sse4_2 avx avx2 ' +
    'bmi1 bmi2 f16c fma abm movbe xsave avx512f avx512bw avx512cd ' +
    'avx512dq avx512vl';
var
  CpuInfo, Mixed, MissingFlags, MissingProcessor, WithoutXsave: string;
  Level: Byte;
  Err: string;
  Ok: Boolean;
begin
  CpuInfo := 'processor : 0' + #10 + 'flags : ' + V4Flags + #10#10 +
    'processor : 1' + #10 + 'flags : ' + V4Flags + #10;
  Ok := DetectCpuIsaLevelFromText(CpuInfo, Level, Err);
  Check('wsm-cpu-isa/1: Linux kernel flags xsave без osxsave дають v4',
    Ok and (Level = 4));

  Mixed := 'processor : 0' + #10 + 'flags : ' + V4Flags + #10#10 +
    'processor : 1' + #10 + 'flags : ' +
    'sse2 lm cx16 lahf_lm popcnt pni ssse3 sse4_1 sse4_2 avx bmi1 bmi2 f16c fma abm movbe xsave' + #10;
  Ok := DetectCpuIsaLevelFromText(Mixed, Level, Err);
  Check('wsm-cpu-isa/1: перетин усіх CPU знижує v3 без AVX2 до v2',
    Ok and (Level = 2));

  Mixed := 'processor : 0' + #10 + 'flags : ' + V4Flags + #10#10 +
    'processor : 1' + #10 + 'flags : ' +
    'sse2 lm cx16 lahf_lm popcnt pni ssse3 sse4_1 avx avx2 bmi1 bmi2 f16c fma abm movbe xsave' + #10;
  Ok := DetectCpuIsaLevelFromText(Mixed, Level, Err);
  Check('wsm-cpu-isa/1: відсутній SSE4.2 знижує рівень до v1',
    Ok and (Level = 1));

  MissingProcessor := 'flags : sse2 lm' + #10#10 +
    'flags : sse2 lm' + #10;
  Ok := DetectCpuIsaLevelFromText(MissingProcessor, Level, Err);
  Check('wsm-cpu-isa/1: кілька блоків без processor дають unknown',
    (not Ok) and (Level = 0));

  MissingProcessor := 'flags : sse2 lm' + #10;
  Ok := DetectCpuIsaLevelFromText(MissingProcessor, Level, Err);
  Check('wsm-cpu-isa/1: один альтернативний блок без processor приймається',
    Ok and (Level = 1));

  MissingFlags := 'processor : 0' + #10 + 'flags : ' + V4Flags + #10#10 +
    'processor : 1' + #10 + 'model name : synthetic CPU' + #10;
  Ok := DetectCpuIsaLevelFromText(MissingFlags, Level, Err);
  Check('wsm-cpu-isa/1: відсутні flags в одному CPU дають unknown',
    (not Ok) and (Level = 0));

  Mixed := 'processor : 0' + #10 + 'flags : ' + V4Flags + #10#10 +
    'flags : ' + V4Flags + #10;
  Ok := DetectCpuIsaLevelFromText(Mixed, Level, Err);
  Check('wsm-cpu-isa/1: неповний CPU-блок відхиляється',
    (not Ok) and (Level = 0));

  WithoutXsave := 'processor : 0' + #10 +
    'flags : sse2 lm cx16 lahf_lm popcnt pni ssse3 sse4_1 sse4_2 avx avx2 ' +
    'bmi1 bmi2 f16c fma abm movbe' + #10;
  Ok := DetectCpuIsaLevelFromText(WithoutXsave, Level, Err);
  Check('wsm-cpu-isa/1: AVX без xsave не доводить v3',
    Ok and (Level = 2));

  CpuInfo := 'processor : 0' + #10 + 'flags : sse2 lm' + #10#10 +
    'processor : 1' + #10 + 'flags : sse2 lm' + #10;
  Ok := DetectCpuIsaLevelFromText(CpuInfo, Level, Err);
  Check('wsm-cpu-isa/1: явний спільний baseline дає рівно v1',
    Ok and (Level = 1));

  Ok := DetectCpuIsaLevelFromText('', Level, Err);
  Check('wsm-cpu-isa/1: порожнє джерело дає unknown',
    (not Ok) and (Level = 0));

  Check('CPU policy: без обмеження бере спільний рівень v3',
    ResolveCpuLevelPolicy(3, 0, False, Level, Err) and (Level = 3));
  Check('CPU policy: ручна межа безпечно знижує v3 до v2',
    ResolveCpuLevelPolicy(3, 2, True, Level, Err) and (Level = 2));
  Check('CPU policy: ручна межа v4 не може підвищити v3',
    (not ResolveCpuLevelPolicy(3, 4, True, Level, Err)) and (Err <> ''));
  Check('CPU policy: невідомий рівень відхиляється',
    not ResolveCpuLevelPolicy(0, 0, False, Level, Err));
  Check('CPU policy: некоректна межа v5 відхиляється',
    not ResolveCpuLevelPolicy(3, 5, True, Level, Err));
end;

procedure CpuBuildProfileSelfTest;
var
  P1, P2, P3, P4: TFpcBuildProfile;
  Cpu32, Fpu32, Cpu33, Fpu33: string;
  Err, Key1, Key2, Key3: string;
  Ok, Refused: Boolean;
begin
  Cpu32 := 'ATHLON64 COREI COREAVX COREAVX2';
  Fpu32 := 'SSE64 SSE3 SSSE3 SSE41 SSE42 AVX AVX2';

  Ok := SelectFpcBuildProfile(Cpu32, Fpu32, 1, P1, Err);
  Check('FPC 3.2.x: v1 використовує лише підтверджені ATHLON64/SSE64',
    Ok and (P1.CpuTarget = 'ATHLON64') and
    (P1.OptimizationTarget = 'ATHLON64') and (P1.FpuTarget = 'SSE64'));

  Ok := SelectFpcBuildProfile(Cpu32, Fpu32, 2, P2, Err);
  Check('FPC 3.2.x: v2 використовує COREI/SSE42',
    Ok and (P2.CpuTarget = 'COREI') and (P2.FpuTarget = 'SSE42'));

  Ok := SelectFpcBuildProfile(Cpu32, Fpu32, 3, P3, Err);
  Check('FPC 3.2.x: v3 використовує COREAVX2/AVX2',
    Ok and (P3.CpuTarget = 'COREAVX2') and (P3.FpuTarget = 'AVX2'));

  Ok := SelectFpcBuildProfile(Cpu32, Fpu32, 4, P4, Err);
  Check('FPC 3.2.x: v4 відхиляється, якщо цілі не оголошені', not Ok);

  Cpu33 := 'X86-64 X86-64-V1 X86-64-V2 X86-64-V3 X86-64-V4';
  Fpu33 := 'X86-64-V1 X86-64-V2 X86-64-V3 X86-64-V4';
  Ok := SelectFpcBuildProfile(Cpu33, Fpu33, 1, P1, Err);
  Check('новий FPC: v1 має окремі CPU та FPU цілі X86-64-V1',
    Ok and (P1.CpuTarget = 'X86-64-V1') and
    (P1.OptimizationTarget = 'X86-64-V1') and (P1.FpuTarget = 'X86-64-V1'));

  Ok := SelectFpcBuildProfile(Cpu33, Fpu33, 2, P2, Err);
  Check('новий FPC: v2 має окремі CPU та FPU цілі X86-64-V2',
    Ok and (P2.CpuTarget = 'X86-64-V2') and
    (P2.OptimizationTarget = 'X86-64-V2') and (P2.FpuTarget = 'X86-64-V2'));

  Ok := SelectFpcBuildProfile(Cpu33, Fpu33, 3, P3, Err);
  Check('новий FPC: v3 має окремі CPU та FPU цілі X86-64-V3',
    Ok and (P3.CpuTarget = 'X86-64-V3') and
    (P3.OptimizationTarget = 'X86-64-V3') and (P3.FpuTarget = 'X86-64-V3'));

  Ok := SelectFpcBuildProfile(Cpu33, Fpu33, 4, P4, Err);
  Check('новий FPC: v4 має окремі CPU та FPU цілі X86-64-V4',
    Ok and (P4.CpuTarget = 'X86-64-V4') and
    (P4.OptimizationTarget = 'X86-64-V4') and (P4.FpuTarget = 'X86-64-V4'));

  Key1 := FpcBuildCacheKey('demo-1.0', StringOfChar('a', 64), '3.2.2',
    'x86_64', 'linux', P1);
  Key2 := FpcBuildCacheKey('demo-1.0', StringOfChar('a', 64), '3.2.2',
    'x86_64', 'linux', P2);
  Key3 := FpcBuildCacheKey('demo-1.0', StringOfChar('a', 64), '3.2.2',
    'x86_64', 'linux', P3);
  Check('cache key відрізняється між v1, v2 і v3',
    (Key1 <> Key2) and (Key2 <> Key3) and (Key1 <> Key3));
  Check('cache key враховує точну версію FPC',
    Key1 <> FpcBuildCacheKey('demo-1.0', StringOfChar('a', 64), '3.3.1',
      'x86_64', 'linux', P1));
  Check('cache key враховує target OS',
    Key1 <> FpcBuildCacheKey('demo-1.0', StringOfChar('a', 64), '3.2.2',
      'x86_64', 'freebsd', P1));
  Check('cache key враховує target CPU',
    Key1 <> FpcBuildCacheKey('demo-1.0', StringOfChar('a', 64), '3.2.2',
      'aarch64', 'linux', P1));

  Check('неповний список FPU не дозволяє збірку v3',
    not SelectFpcBuildProfile(Cpu33, 'X86-64-V1 X86-64-V2', 3, P4, Err));

  Refused := False;
  try
    FpcBuildCacheKey('demo-1.0', 'not-a-sha256', '3.2.2',
      'x86_64', 'linux', P1);
  except
    on Exception do
      Refused := True;
  end;
  Check('cache key відхиляє неповний source SHA-256', Refused);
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
      Check('FPC runtime: обов''язковий probe компілятора успішний', False)
    else
      WriteLn('пропуск: немає FPC для runtime smoke-test (', Err, ')');
    Exit;
  end;
  Check('FPC runtime: fpc -ic/-if/-iW доступні', Probed);
  WriteLn('      FPC ', FpcVersion);

  Selected := SelectFpcBuildProfile(CpuOptions, FpuOptions, 1, Profile, Err);
  if not Selected then
  begin
    if GetEnvironmentVariable('BAZAR_TEST_REQUIRE_FPC') = '1' then
      Check('FPC runtime: компілятор оголошує x86-64-v1', False)
    else
      WriteLn('пропуск: цей компілятор не оголошує x86-64-v1 (', Err, ')');
    Exit;
  end;
  Check('FPC runtime: підтверджена ціль x86-64-v1', Selected);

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
    Check('FPC runtime: пробна програма збирається з вибраним -Cp/-Op/-Cf',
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

    { Повний ланцюг build -> NAR cache -> перевірка -> install -> cache hit. }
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
    Check('Bazar install --variants: коли готового варіанта немає, збирає з джерел',
      BuildOk);
    Check('Bazar install --variants: повторний fallback повторно використовує кеш',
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
    Check('локальна збірка не обходить ручну стелю v2 для package.card hw=v3',
      CeilingRefused and (not BuiltLocally));

    Check('Bazar build: не лишає бінарник/метадані в каталозі джерел',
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
    Check('Bazar fallback: package store має встановлений пакет', InstalledFound);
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
  CpuIsaEvidenceSelfTest;
  CpuBuildProfileSelfTest;
  FpcBuildRuntimeSelfTest;
  Root := IncludeTrailingPathDelimiter(GetTempDir) + 'bazar-nar-test-' + IntToStr(GetProcessID);
  RemoveTree(Root);
  ForceDirectories(Root + PathDelim + 'a' + PathDelim + 'sub');
  WriteFile(Root + PathDelim + 'a' + PathDelim + 'b.txt', 'привіт' + #10);
  WriteFile(Root + PathDelim + 'a' + PathDelim + 'empty', '');
  WriteFile(Root + PathDelim + 'a' + PathDelim + 'sub' + PathDelim + 'z', 'zz');
  WriteFile(Root + PathDelim + 'a' + PathDelim + 'A-first', '1234567');   { 7 байтів: перевірка доповнення }
{$IFDEF UNIX}
  WriteFile(Root + PathDelim + 'a' + PathDelim + 'run.sh', '#!/bin/sh' + #10);
  fpChmod(Root + PathDelim + 'a' + PathDelim + 'run.sh', &755);
  fpSymlink('b.txt', PChar(Root + '/a/link'));
{$ENDIF}
  try
    { формат на найменшому прикладі: один файл «hi» }
    WriteFile(Root + PathDelim + 'hi', 'hi');
    Hi := PackToString(Root + PathDelim + 'hi');
    Check('один файл: рівно 120 байтів і правильна шапка',
          (Length(Hi) = 120) and (Copy(Hi, 1, 24) = Str8(Magic)) and
          (Copy(Hi, 25, 16) = Str8('(')) and (Copy(Hi, 57, 16) = Str8('regular')) and
          (Copy(Hi, 89, 16) = Str8('hi')) and (Copy(Hi, 105, 16) = Str8(')')));

    { детермінованість: інші часові мітки не міняють жодного байта }
    X := PackToString(Root + PathDelim + 'a');
    FileSetDate(Root + PathDelim + 'a' + PathDelim + 'b.txt', DateTimeToFileDate(EncodeDate(2001, 2, 3)));
    FileSetDate(Root + PathDelim + 'a' + PathDelim + 'sub' + PathDelim + 'z', DateTimeToFileDate(EncodeDate(1999, 9, 9)));
    Y := PackToString(Root + PathDelim + 'a');
    Check('часові мітки не впливають на архів', X = Y);

    { круговий шлях: пакуємо, розпаковуємо, пакуємо знову, байти однакові }
    A := Root + PathDelim + 'out1';
    Check('розпакування справжнього архіву вдалось', Unpacks(X, A));
    Z := PackToString(A);
    Check('запакувати розпаковане дає ті самі байти', X = Z);
    Check('вміст файла збережено',
          FileExists(A + PathDelim + 'b.txt') and (SizeOfFile(A + PathDelim + 'b.txt') = Length('привіт' + #10)));
    Check('порожній файл і файл у підпапці на місці',
          FileExists(A + PathDelim + 'empty') and FileExists(A + PathDelim + 'sub' + PathDelim + 'z'));
{$IFDEF UNIX}
    Check('біт виконання й символьне посилання збережено',
          IsExec(A + '/run.sh') and (not IsExec(A + '/b.txt')) and IsLink(A + '/link') and
          (LinkTarget(A + '/link') = 'b.txt'));
{$ENDIF}

    { недовірливість }
    Check('наявну папку не перезаписує', not Unpacks(X, A));
    B := Root + PathDelim + 'out2';
    Check('обрізаний архів відхиляється', not Unpacks(Copy(X, 1, Length(X) - 9), B));
    RemoveTree(B);
    Evil := Str8(Magic) + Str8('(') + Str8('type') + Str8('directory') + Str8('entry') + Str8('(') +
            Str8('name') + Str8('..') + Str8('node') + Str8('(') + Str8('type') + Str8('regular') +
            Str8('contents') + Str8('x') + Str8(')') + Str8(')') + Str8(')');
    Check('ім''я «..» в архіві відхиляється', not Unpacks(Evil, Root + PathDelim + 'out3'));
    Check('файл поза призначенням не створено', not FileExists(Root + PathDelim + 'x'));
    RemoveTree(Root + PathDelim + 'out3');

    { POSIX symlink приймає C-рядок: NUL не можна дозволяти тихо відрізати. }
    NulTarget := Str8(Magic) + Str8('(') + Str8('type') + Str8('directory') +
      Str8('entry') + Str8('(') + Str8('name') + Str8('link') + Str8('node') +
      Str8('(') + Str8('type') + Str8('symlink') + Str8('target') +
      Str8('safe' + #0 + 'evil') + Str8(')') + Str8(')') + Str8(')') + Str8(')');
    Check('NAR: NUL у цілі symlink відхиляється', not Unpacks(NulTarget, Root + PathDelim + 'nul-link'));
    RemoveTree(Root + PathDelim + 'nul-link');
    ArchiveLimitsSelfTest(Root);
  finally
    RemoveTree(Root);
  end;
  InstallSelfTest;
  DependencySelfTest;
  NarInfoSelfTest;
  if Failed = 0 then
    WriteLn('усі перевірки пройдено')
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
  WriteLn(StdErr, 'bazar install --variants ТЕКА ІМ''Я-ВЕРСІЯ [--cpu-level v1..v4] [--root ПАПКА]');
  WriteLn(StdErr, 'bazar build ТЕКА_ДЖЕРЕЛ ПРОЄКТ.pas [--cpu-level v1..v4] [--fpc КОМПІЛЯТОР] [--root ПАПКА]');
  WriteLn(StdErr, 'install: --cpu-level лише знижує спільну межу wsm-cpu-isa/1; build: задає ціль package.card');
  WriteLn(StdErr, 'bazar list [--trust] [--root ПАПКА] | bazar trust ID | bazar remove ІМ''Я-ВЕРСІЯ-7HEX [--root ПАПКА]');
  WriteLn(StdErr, 'bazar check ПАПКА [--archive ПАКЕТ.nar[.zst]] | bazar pack ПАПКА ФАЙЛ.nar');
  WriteLn(StdErr, 'bazar unpack ФАЙЛ.nar ПАПКА | bazar test | bazar narinfo-test');
  Halt(2);
end;

{ Дістає значення ключа --name з параметрів і забирає його; повертає значення або порожній рядок. }
function TakeOption(const Key: string; var Args: TStringList): string;
var
  I: Integer;
begin
  Result := '';
  I := Args.IndexOf(Key);
  if I < 0 then
    Exit;
  if I + 1 >= Args.Count then
    raise ENar.Create('після ' + Key + ' немає значення');
  Result := Args[I + 1];
  Args.Delete(I + 1);
  Args.Delete(I);
end;

var
  F: TFileStream;
  Args: TStringList;
  I: Integer;
  Root, Hash, Archive, Dest, Missing, Cycle, Problem, PackageId: string;
  NarInfoPath, TrustedKeysDir, SignerKeyName, SignerKeyFingerprint, FpcPath: string;
  SourceDir, ProjectFile: string;
  TempRoot, RawArchive, EffectiveNarInfo, NarInfoText, ArchiveHash, NarInfoError: string;
  MaxOutputBytes: QWord;
  CpuLevelText, VariantsDir, SelectedFile, SelectedHash, SelectedNarInfo, Reason: string;
  CpuLevel, SelectedLevel: Byte;
  HasArchive, HasNarInfo, HasNarInfoSource, HasTrustedKeys, RequireSignature: Boolean;
  HasCpuLevel, HasVariants, HasFpc, HasSource, HasProject, HasTrust: Boolean;
  BuiltLocally: Boolean;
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
      Root := TakeOption('--root', Args);
      if Root = '' then
      begin
        Root := GetEnvironmentVariable('BAZAR_ROOT');
        if Root = '' then
          Root := '/bazar';
      end;
      Hash := TakeOption('--hash', Args);
      HasCpuLevel := Args.IndexOf('--cpu-level') >= 0;
      CpuLevelText := TakeOption('--cpu-level', Args);
      CpuLevel := 0;
      if HasCpuLevel and not CardHardwareLevelParse(CpuLevelText, CpuLevel) then
        raise ENar.Create('--cpu-level має бути v1, v2, v3 або v4');
      if (ParamStr(1) = 'build') and not HasCpuLevel then
        CpuLevel := 0; { BuildPackage takes the target from package.card. }
      HasFpc := Args.IndexOf('--fpc') >= 0;
      FpcPath := TakeOption('--fpc', Args);
      if HasFpc and (FpcPath = '') then
        raise ENar.Create('після --fpc немає шляху до компілятора');
      HasSource := Args.IndexOf('--source') >= 0;
      SourceDir := TakeOption('--source', Args);
      HasProject := Args.IndexOf('--project') >= 0;
      ProjectFile := TakeOption('--project', Args);
      if HasSource and (SourceDir = '') then
        raise ENar.Create('після --source немає шляху до теки');
      if HasProject and (ProjectFile = '') then
        raise ENar.Create('після --project немає файла проєкту');
      if HasSource <> HasProject then
        raise ENar.Create('--source і --project потрібно вказати разом');
      HasVariants := Args.IndexOf('--variants') >= 0;
      VariantsDir := TakeOption('--variants', Args);
      if HasVariants and (VariantsDir = '') then
        raise ENar.Create('після --variants немає шляху до теки');
      HasNarInfo := Args.IndexOf('--narinfo') >= 0;
      NarInfoPath := TakeOption('--narinfo', Args);
      if HasNarInfo and (NarInfoPath = '') then
        raise ENar.Create('після --narinfo немає шляху до файла');
      HasTrustedKeys := Args.IndexOf('--trusted-keys') >= 0;
      TrustedKeysDir := TakeOption('--trusted-keys', Args);
      if HasTrustedKeys and (TrustedKeysDir = '') then
        raise ENar.Create('після --trusted-keys немає шляху до теки');
      RequireSignature := Args.IndexOf('--require-signature') >= 0;
      if RequireSignature then
        Args.Delete(Args.IndexOf('--require-signature'));
      HasTrust := Args.IndexOf('--trust') >= 0;
      if HasTrust then
        Args.Delete(Args.IndexOf('--trust'));
      if HasTrust and (ParamStr(1) <> 'list') then
        Usage;
       HasArchive := Args.IndexOf('--archive') >= 0;
       Archive := TakeOption('--archive', Args);
       if HasArchive and (Archive = '') then
         raise ENar.Create('після --archive немає шляху до NAR');
       if HasArchive and (ParamStr(1) <> 'check') then Usage;

       HasNarInfoSource := HasNarInfo or HasVariants;
       if (ParamStr(1) = 'install') and not HasVariants and
          (Args.Count = 1) and IsNarZstdFile(Args[0]) and
          (NarInfoPath = '') and NarZstdHasSidecar(Args[0]) then
         HasNarInfoSource := True;
       if (ParamStr(1) = 'unpack') and (Args.Count = 2) and
          IsNarZstdFile(Args[0]) and (NarInfoPath = '') and
          NarZstdHasSidecar(Args[0]) then
         HasNarInfoSource := True;
       if (ParamStr(1) = 'check') and HasArchive and IsNarZstdFile(Archive) and
          (NarInfoPath = '') and NarZstdHasSidecar(Archive) then
         HasNarInfoSource := True;
       if HasVariants and (ParamStr(1) <> 'install') then Usage;
       if (HasNarInfo or HasTrustedKeys or RequireSignature) and
          not ((ParamStr(1) = 'install') or
            ((ParamStr(1) = 'unpack') and (Args.Count = 2) and IsNarZstdFile(Args[0])) or
            ((ParamStr(1) = 'check') and HasArchive and IsNarZstdFile(Archive))) then
         Usage;
      if HasCpuLevel and not ((ParamStr(1) = 'install') or
         (ParamStr(1) = 'build')) then
        Usage;
      if HasFpc and not ((ParamStr(1) = 'build') or
         ((ParamStr(1) = 'install') and HasVariants)) then
        Usage;
      if (HasSource or HasProject) and
         not ((ParamStr(1) = 'install') and HasVariants) then
        Usage;
      if (ParamStr(1) = 'build') and (Hash <> '') then
        raise ENar.Create('bazar build не приймає --hash');
      if HasVariants and HasNarInfo then
        raise ENar.Create('для --variants покладіть відповідний файл .narinfo поруч із кожним .nar');
      if HasTrustedKeys and not HasNarInfoSource then
        raise ENar.Create('--trusted-keys потребує --narinfo або --variants з файлами .narinfo');
      if RequireSignature and (not HasNarInfoSource or not HasTrustedKeys) then
        raise ENar.Create('--require-signature потребує narinfo та --trusted-keys');
      if ParamStr(1) = 'test' then
        SelfTest
      else if (ParamStr(1) = 'narinfo-test') and (Args.Count = 0) then
        RunNarInfoSelfTest
      else if (ParamStr(1) = 'build') and (Args.Count = 2) then
        BuildPackage(Args[0], Args[1], Root, CpuLevel, 0, FpcPath, '', BuiltLevel)
      else if (ParamStr(1) = 'install') and (Args.Count = 1) then
      begin
        CpuLevel := DetectEffectiveCpuLevel(HasCpuLevel, CpuLevel);
        WriteLn('спільний підтверджений CPU ISA: ', CardHardwareLevelName(CpuLevel));
        if HasVariants then
        begin
          InstallVariantOrBuild(VariantsDir, Args[0], SourceDir, ProjectFile,
            Root, Hash, TrustedKeysDir, RequireSignature, CpuLevel, FpcPath,
            Dest, SignerKeyName, SelectedLevel, BuiltLocally);
          if BuiltLocally then
            WriteLn('локально зібрано й встановлено: ', Dest);
        end
        else if InstallNarWithHardware(Args[0], Root, Hash, Dest, NarInfoPath,
          TrustedKeysDir, RequireSignature, SignerKeyName, CpuLevel, '') then
          WriteLn('встановлено: ', Dest)
        else
          WriteLn('уже встановлено: ', Dest);
        if SignerKeyName <> '' then
          WriteLn('підписав: ', SignerKeyName);
      end
      else if (ParamStr(1) = 'trust') and (Args.Count = 1) then
      begin
        if not ValidInstallId(Args[0]) then
          raise ENar.Create('недопустимий ID пакета для читання trust receipt');
        Dest := IncludeTrailingPathDelimiter(Root) + Args[0];
        Problem := '';
        if not ReadPackageTrustReceiptForDir(Root, Args[0], Dest,
          SignerKeyName, SignerKeyFingerprint, Problem) then
        begin
          if Problem <> '' then
            raise ENar.Create('trust receipt недійсний: ' + Problem);
          raise ENar.Create('пакет не має збереженого результату перевірки підпису');
        end;
        WriteLn('підписав: ', SignerKeyName);
        WriteLn('відбиток ключа SHA-256: ', SignerKeyFingerprint);
      end
      else if (ParamStr(1) = 'check') and (Args.Count = 1) then
      begin
        if IsLink(Args[0]) or not DirectoryExists(Args[0]) then
          raise ENar.Create('каталог пакета не знайдено або це символьне посилання: ' + Args[0]);
        PackageId := ExtractFileName(ExcludeTrailingPathDelimiter(ExpandFileName(Args[0])));
        if HasArchive then
        begin
          RequirePackageMatchesArchive(Args[0], Archive, NarInfoPath, TrustedKeysDir, RequireSignature);
          WriteLn('повний SHA-256 збігається з архівом');
        end
        else
          RequirePackageContentId(Args[0], PackageId);
        if CheckCard(Args[0], Dest) then
          WriteLn('картка дійсна: ', Dest)
        else
          WriteLn('картки нема (пакет без значка й вікон)');
        if not DependencyStatus(Args[0], PackageId, Root, Missing, Cycle, Problem) then
        begin
          if Problem <> '' then
            raise ENar.Create('не вдалося перевірити залежності: ' + Problem);
          if Cycle <> '' then
            raise ENar.Create('циклічні залежності: ' + Cycle);
          raise ENar.Create('бракує залежностей: ' + Missing);
        end;
        WriteLn('залежності задоволено');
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
         if IsNarZstdFile(Args[0]) then
         begin
           ResolveZstdNarInfo(Args[0], NarInfoPath, TrustedKeysDir,
             RequireSignature, EffectiveNarInfo, NarInfoText, MaxOutputBytes);
           TempRoot := '';
           RawArchive := MaterializeNarFileBounded(Args[0], TempRoot,
             'архів для unpack', MaxOutputBytes);
           try
             if EffectiveNarInfo <> '' then
             begin
               F := TFileStream.Create(RawArchive, fmOpenRead or fmShareDenyWrite);
               try
                 ArchiveHash := Sha256Stream(F);
                 if not NarInfoMatches(NarInfoText, ArchiveHash, QWord(F.Size), NarInfoError) then
                   raise ENar.Create('narinfo не підтверджує розпакований NAR: ' + NarInfoError);
               finally
                 F.Free;
               end;
             end;
             F := TFileStream.Create(RawArchive, fmOpenRead or fmShareDenyWrite);
             try
               UnpackNarSafely(F, Args[1]);
             finally
               F.Free;
             end;
           finally
             if TempRoot <> '' then RemoveTree(TempRoot);
           end;
         end
         else
         begin
           if HasNarInfo or HasTrustedKeys or RequireSignature then Usage;
           RequireRegularInputFile(Args[0], 'архів для unpack');
           F := TFileStream.Create(Args[0], fmOpenRead or fmShareDenyWrite);
           try
             UnpackNarSafely(F, Args[1]);
           finally
             F.Free;
           end;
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
