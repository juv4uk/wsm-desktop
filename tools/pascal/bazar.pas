{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  bazar: простий пакетний менеджер. Сховище /bazar, пакет це папка, у дорозі це архів NAR.

    bazar install ПАКЕТ.nar [--root ПАПКА] [--hash ХЕШ]
                  [--narinfo ФАЙЛ] [--trusted-keys ТЕКА] [--require-signature]
    bazar install --cpu-level vN ШЛЯХ1/ПАКЕТ.nar ШЛЯХ2/ПАКЕТ.nar ...
    bazar list [--root ПАПКА]                            показати встановлене
    bazar remove ІМ'Я-ВЕРСІЯ-7HEX [--root ПАПКА]          видалити встановлене
    bazar check  ПАПКА [--archive ПАКЕТ.nar]              перевірити пакет
    bazar pack   ПАПКА ФАЙЛ.nar                          запакувати папку
    bazar unpack ФАЙЛ.nar ПАПКА                          розпакувати в нову папку
    bazar test                                           самоперевірка у тимчасовій папці

  Пакет ставиться в ПАПКА/ім'я-версія-хеш, де ім'я-версія це ім'я файла без .nar, а хеш це
  перші 7 hex SHA-256 архіву (як скорочений хеш у git). Той самий архів завжди дає ту саму
  папку; повторне встановлення нічого не міняє. Сховище за замовчуванням /bazar, змінюється
  змінною BAZAR_ROOT або ключем --root. --hash ХЕШ (щонайменше 7 hex) відмовить, якщо хеш
  архіву інший: так перевіряють архів проти запису в кеші.

  У package.card формат card=2 дозволяє needs.N=<ім'я-версія-7hex>, а card=3 додає hw=v1..v4.
  install перевіряє весь граф точних залежностей до публікації; check повідомляє відсутні або циклічні залежності.
  Перед читанням package.card команда check звіряє NAR-хеш самого каталогу з його ID.
  З --archive вона додатково звіряє повний SHA-256 каталогу з оригінальним NAR.
  Залежності мають бути вже встановлені в тому самому --root; розв'язувача версій і мережі нема.
  Кожна залежність повторно пакується в NAR і звіряється з 7-hex префіксом каталогу.
  З --narinfo Bazar звіряє NarHash і NarSize з NAR до створення staging-каталогу.
  Якщо є Signature, вона обов'язково перевіряється ключем із --trusted-keys;
  сам ключ із підпису не додається до довіри. --require-signature відхиляє
  narinfo без підпису. Без --narinfo походження архіву не підтверджується.
  --cpu-level приймає локальні NAR одного id-version (однакова базова назва файла,
  різні каталоги), перевіряє кожен NAR і вибирає найвищий hw, що не перевищує CPU.
  Режим навмисно не приймає --hash/--narinfo: доказ походження належить конкретному
  архіву; вибраний підписаний NAR встановлюється звичайною командою install.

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
  SysUtils, Classes{$IFDEF UNIX}, BaseUnix{$ENDIF}, bazar_nar, bazar_sha256, bazar_dependencies, bazar_narinfo, bazar_guix_signature, bazar_hardware, vy_card;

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

{ Порівнює встановлений каталог із конкретним архівом за повним SHA-256.
  Архів є еталоном лише тоді, коли його отримано з довіреного джерела. }
procedure RequirePackageMatchesArchive(const Dir, ArchiveFile: string);
var
  F: TFileStream;
  PackageId, ArchiveName, ExpectedHash, ActualHash: string;
begin
  if IsLink(Dir) or not DirectoryExists(Dir) then
    raise ENar.Create('каталог пакета не знайдено або це символьне посилання: ' + Dir);
  if IsLink(ArchiveFile) or not FileExists(ArchiveFile) then
    raise ENar.Create('архів для повної перевірки не знайдено або це символьне посилання: ' + ArchiveFile);

  PackageId := ExtractFileName(ExcludeTrailingPathDelimiter(ExpandFileName(Dir)));
  if not ValidInstallId(PackageId) then
    raise ENar.Create('недопустимий ID пакета для перевірки: ' + PackageId);

  ArchiveName := ExtractFileName(ArchiveFile);
  if (Length(ArchiveName) > 4) and
     (LowerCase(Copy(ArchiveName, Length(ArchiveName) - 3, 4)) = '.nar') then
    Delete(ArchiveName, Length(ArchiveName) - 3, 4);
  if not ValidPackageName(ArchiveName) then
    raise ENar.Create('недопустиме ім''я архіву для перевірки: ' + ArchiveName);

  F := TFileStream.Create(ArchiveFile, fmOpenRead or fmShareDenyWrite);
  try
    ExpectedHash := Sha256Stream(F);
  finally
    F.Free;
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

procedure RequireDependencies(const PackageDir, PackageId, Root: string);
var
  Missing, Cycle, Problem: string;
begin
  if DependencyStatus(PackageDir, PackageId, Root, Missing, Cycle, Problem) then
    Exit;
  if Problem <> '' then
    raise ENar.Create('не вдалося перевірити залежності: ' + Problem);
  if Cycle <> '' then
    raise ENar.Create('циклічні залежності: ' + Cycle);
  if Missing <> '' then
    raise ENar.Create('не встановлено залежності: ' + Missing);
end;

function InstallNarWithTrust(const NarFile, Root, WantHash: string;
  out Dest: string; const NarInfoPath, TrustedKeysDir: string;
  RequireSignature: Boolean; out SignerKeyName: string): Boolean;
var
  F: TFileStream;
  M: TMemoryStream;
  Name, Hash, Tmp, TmpRoot, Want, ExistingHash, Heading: string;
  NarInfoText, NarInfoError, SignatureError: string;
begin
  SignerKeyName := '';
  if (TrustedKeysDir <> '') and (NarInfoPath = '') then
    raise ENar.Create('--trusted-keys потребує --narinfo');
  if RequireSignature and ((NarInfoPath = '') or (TrustedKeysDir = '')) then
    raise ENar.Create('--require-signature потребує --narinfo та --trusted-keys');
  Name := ExtractFileName(NarFile);
  if (Length(Name) > 4) and (LowerCase(Copy(Name, Length(Name) - 3, 4)) = '.nar') then
    Name := Copy(Name, 1, Length(Name) - 4);
  if not ValidPackageName(Name) then
    raise ENar.Create('недопустиме ім''я пакета (літери, цифри, . _ + -): ' + Name);
  { Установлений ID завжди має вміщатися в спільну граматику vy_card:
    <ім''я-версія>-<7 hex>. Відхиляємо надмірну довжину до відкриття NAR,
    створення сховища або staging-каталогу, інакше такий пакет неможливо
    буде перевірити чи видалити штатними командами Bazar. }
  if Length(Name) > CardPackageIdMax - HashChars - 1 then
    raise ENar.Create('ім''я пакета завелике: ID перевищить ' +
      IntToStr(CardPackageIdMax) + ' символи');
  F := TFileStream.Create(NarFile, fmOpenRead or fmShareDenyWrite);
  try
    Hash := Sha256Stream(F);
    if NarInfoPath <> '' then
    begin
      { Read once: hash/size and signature checks must consume identical bytes. }
      if not ReadWhole(NarInfoPath, NarInfoText) then
        raise ENar.Create('narinfo не знайдено: ' + NarInfoPath);
      if not NarInfoMatches(NarInfoText, Hash, QWord(F.Size), NarInfoError) then
        raise ENar.Create('narinfo не підтверджує архів: ' + NarInfoError);
      if Pos('Signature:', NarInfoText) > 0 then
      begin
        if TrustedKeysDir = '' then
          raise ENar.Create('narinfo має Signature, але --trusted-keys не задано');
        if not VerifyGuixNarInfoSignature(NarInfoText, TrustedKeysDir,
          SignerKeyName, SignatureError) then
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
      { 7 hex-символів у шляху — лише короткий ID. Повний SHA-256 перевіряє,
        що каталог не змінено і що короткий префікс не зіткнувся з іншим архівом. }
      ExistingHash := InstalledNarHash(Dest);
      if ExistingHash <> Hash then
        raise ENar.Create('наявний пакет має інший вміст: колізія короткого хеша або змінені файли');
      CheckCard(Dest, Heading);
      RequireDependencies(Dest, ExtractFileName(ExcludeTrailingPathDelimiter(Dest)), Root);
      Exit(False);
    end;
    if not ForceDirectories(Root) then
      raise ENar.Create('не вдалось створити сховище ' + Root);
    TmpRoot := CreateStageDir(Root, '.bazar-stage-');
    Tmp := IncludeTrailingPathDelimiter(TmpRoot) + 'payload';
    F.Position := 0;
    try
      NarUnpack(F, Tmp);
      { Не публікуємо дерево, якщо розпакування змінило хоч один байт його NAR-подання. }
      ExistingHash := InstalledNarHash(Tmp);
      if ExistingHash <> Hash then
        raise ENar.Create('розпаковане дерево не збігається з SHA-256 вхідного NAR');
      CheckCard(Tmp, Heading);   { недійсна картка зупиняє встановлення до перейменування }
      RequireDependencies(Tmp, ExtractFileName(ExcludeTrailingPathDelimiter(Dest)), Root);
      if not RenameFile(Tmp, Dest) then
      begin
        { могли встигнути паралельно: тоді перевіряємо повний хеш, нічого не перезаписуємо }
        if IsLink(Dest) or not DirectoryExists(Dest) then
          raise ENar.Create('не вдалось поставити пакет на місце: ' + Dest);
        if InstalledNarHash(Dest) <> Hash then
          raise ENar.Create('паралельно встановлений пакет має інший вміст: ' + Dest);
        CheckCard(Dest, Heading);
        RequireDependencies(Dest, ExtractFileName(ExcludeTrailingPathDelimiter(Dest)), Root);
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
  Result := True;
end;

{ Existing callers retain unsigned/local behavior; a present Signature is never ignored. }
function InstallNar(const NarFile, Root, WantHash: string; out Dest: string): Boolean;
var
  SignerKeyName: string;
begin
  Result := InstallNarWithTrust(NarFile, Root, WantHash, Dest,
    '', '', False, SignerKeyName);
end;

{ Читає картку кандидата в приватному тимчасовому каталозі. Архів не потрапляє
  у /bazar до вибору; SHA-256 розпакованого дерева мусить дорівнювати NAR. }
procedure InspectNarVariant(const NarFile: string; out Variant: TBazarPackageVariant);
var
  F: TFileStream;
  Stage, Payload, ArchiveHash, UnpackedHash, ArchiveName: string;
  CardText, Err, Heading, PackageId: string;
  Card: TCard;
begin
  Variant.PackageId := '';
  Variant.ArchivePath := '';
  Variant.HardwareLevel := 0;
  if IsLink(NarFile) or not IsRegularFile(NarFile) then
    raise ENar.Create('архів варіанта не є звичайним файлом: ' + NarFile);

  ArchiveName := ExtractFileName(NarFile);
  if (Length(ArchiveName) > 4) and
     (LowerCase(Copy(ArchiveName, Length(ArchiveName) - 3, 4)) = '.nar') then
    Delete(ArchiveName, Length(ArchiveName) - 3, 4);

  Stage := CreateStageDir(GetTempDir, '.bazar-variant-');
  Payload := IncludeTrailingPathDelimiter(Stage) + 'payload';
  try
    F := TFileStream.Create(NarFile, fmOpenRead or fmShareDenyWrite);
    try
      ArchiveHash := Sha256Stream(F);
      F.Position := 0;
      NarUnpack(F, Payload);
    finally
      F.Free;
    end;

    if IsLink(Payload) or not DirectoryExists(Payload) then
      raise ENar.Create('варіант NAR має містити каталог верхнього рівня');
    UnpackedHash := InstalledNarHash(Payload);
    if UnpackedHash <> ArchiveHash then
      raise ENar.Create('розпаковане дерево варіанта не збігається з SHA-256 NAR');
    if not CheckCard(Payload, Heading) then
      raise ENar.Create('апаратний варіант потребує package.card');

    if not ReadWhole(IncludeTrailingPathDelimiter(Payload) + 'package.card', CardText) then
      raise ENar.Create('не вдалося прочитати package.card варіанта');
    if not CardParse(CardText, Card, Err) then
      raise ENar.Create('package.card варіанта: ' + Err);

    PackageId := Card.Id + '-' + Card.Version;
    if not CardPackageIdValid(PackageId + '-0000000') then
      raise ENar.Create('package.card має недопустиме ім''я-версію: ' + PackageId);
    if ArchiveName <> PackageId then
      raise ENar.Create('назва архіву має збігатися з id-version картки: ' +
        ArchiveName + ' <> ' + PackageId);

    Variant.PackageId := PackageId;
    Variant.ArchivePath := NarFile;
    Variant.ArchiveHash := ArchiveHash;
    Variant.HardwareLevel := Card.HardwareLevel;
  finally
    RemoveTree(Stage);
  end;
end;

{ Встановлює лише вже перевірений варіант. Повний SHA-256 перевіряється ще раз
  під час відкриття файла, щоб заміна NAR після inspect не змінила клас CPU. }
function InstallInspectedVariant(const Variant: TBazarPackageVariant;
  const Root: string; out Dest: string): Boolean;
begin
  if Length(Variant.ArchiveHash) <> 64 then
    raise ENar.Create('немає повного SHA-256 для перевіреного варіанта');
  Result := InstallNar(Variant.ArchivePath, Root, Variant.ArchiveHash, Dest);
end;

{ Вибирає найкращий сумісний варіант серед локальних NAR і встановлює лише його.
  Пошук, мережеве завантаження та складання з джерел тут не виконуються. }
function InstallBestVariant(const ArchivePaths: TStringList; CpuLevel: Byte;
  const Root: string; out Dest, SelectedArchive: string;
  out SelectedLevel: Byte): Boolean;
var
  Variants: TBazarPackageVariantArray;
  I, SelectedIndex: LongInt;
  ErrorText: string;
begin
  Result := False;
  Dest := '';
  SelectedArchive := '';
  SelectedLevel := 0;
  if ArchivePaths.Count = 0 then
    raise ENar.Create('для вибору апаратного варіанта передайте принаймні один NAR');

  SetLength(Variants, ArchivePaths.Count);
  for I := 0 to ArchivePaths.Count - 1 do
    InspectNarVariant(ArchivePaths[I], Variants[I]);

  if not BazarSelectVariant(Variants, CpuLevel, SelectedIndex, ErrorText) then
    raise ENar.Create(ErrorText);
  SelectedArchive := Variants[SelectedIndex].ArchivePath;
  SelectedLevel := Variants[SelectedIndex].HardwareLevel;
  Result := InstallInspectedVariant(Variants[SelectedIndex], Root, Dest);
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

procedure ListBazar(const Root: string);
var
  SR: TSearchRec;
  L: TStringList;
  I: Integer;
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
      WriteLn(L[I]);
  finally
    L.Free;
  end;
end;

{ ---------- самоперевірка ---------- }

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
  Data, Dest, Name, PackRoot, Current, SpecialRoot, SpecialPath: string;
  LockedRoot, LockedPath: string;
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

  { Межове значення рівно 1 MiB лишається допустимим з обох боків формату. }
  Data := StringOfChar('x', NarMaxToken);
  M := TMemoryStream.Create;
  try
    PutStr(M, Data);
    Check('NAR put: службовий рядок рівно 1 MiB приймається',
          M.Size = NarMaxToken + 8);
  finally
    M.Free;
  end;

  { Записувач і тест використовують ту саму перевірку межі до алокації/запису. }
  Check('NAR put: службовий рядок понад 1 MiB відхиляється',
        not NarTokenLengthAllowed(NarMaxToken + 1));
  Check('NAR put: довжина в межі 1 MiB дозволена',
        NarTokenLengthAllowed(NarMaxToken));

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
  Check('залежності: FIFO замість значка відхиляється без блокування',
        (not DependencyStatus(Candidate, CandidateId, Root, Missing, Cycle, Problem)) and
        (Pos('значок', Problem) > 0) and
        (Pos('не є звичайним файлом', Problem) > 0));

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
  NulTarget: string;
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
  Variants: TBazarPackageVariantArray;
  Selected: LongInt;
  ParsedLevel: Byte;
  ErrorText, Root, V1Dir, V3Dir, V4Dir, V1Archive, V3Archive, V4Archive: string;
  CardBase, IconText, Dest, SelectedArchive: string;
  Candidates: TStringList;
  SelectedLevel: Byte;
  I: Integer;
  Installed, Refused: Boolean;
begin
  SetLength(Variants, 2);
  Variants[0].PackageId := 'editor-1.0';
  Variants[0].ArchivePath := '/variants/v1/editor-1.0.nar';
  Variants[0].ArchiveHash := StringOfChar('a', 64);
  Variants[0].HardwareLevel := 1;
  Variants[1].PackageId := 'editor-1.0';
  Variants[1].ArchivePath := '/variants/v3/editor-1.0.nar';
  Variants[1].ArchiveHash := StringOfChar('b', 64);
  Variants[1].HardwareLevel := 3;

  Check('Bazar: CPU v2 обирає v1, коли доступні v1 і v3',
    BazarSelectVariant(Variants, 2, Selected, ErrorText) and (Selected = 0));
  Check('Bazar: CPU v3 обирає v3, коли доступні v1 і v3',
    BazarSelectVariant(Variants, 3, Selected, ErrorText) and (Selected = 1));
  Check('Bazar: CPU v4 бере найкращий наявний v3, а не вимагає точного збігу',
    BazarSelectVariant(Variants, 4, Selected, ErrorText) and (Selected = 1));

  Check('Bazar: текстовий рівень v3 розбирається',
    BazarParseCpuLevel('v3', ParsedLevel) and (ParsedLevel = 3));
  Check('Bazar: невідомий рівень CPU відхиляється',
    not BazarParseCpuLevel('v5', ParsedLevel));

  SetLength(Variants, 1);
  Variants[0].PackageId := 'editor-1.0';
  Variants[0].HardwareLevel := 4;
  Check('Bazar: пакет лише v4 відхиляється на CPU v3',
    (not BazarSelectVariant(Variants, 3, Selected, ErrorText)) and
    (Pos('v3', ErrorText) > 0));

  Variants[0].HardwareLevel := 5;
  Check('Bazar: невідомий апаратний клас кандидата відхиляється',
    not BazarSelectVariant(Variants, 4, Selected, ErrorText));

  SetLength(Variants, 2);
  Variants[0].PackageId := 'other-1.0';
  Variants[0].HardwareLevel := 1;
  Variants[1].PackageId := 'editor-1.0';
  Variants[1].HardwareLevel := 3;
  Check('Bazar: кандидати різних пакетів не змішуються',
    not BazarSelectVariant(Variants, 3, Selected, ErrorText));

  Variants[0].PackageId := 'editor-1.0';
  Variants[1].HardwareLevel := 1;
  Check('Bazar: два кандидати одного апаратного класу неоднозначні',
    not BazarSelectVariant(Variants, 3, Selected, ErrorText));

  Root := IncludeTrailingPathDelimiter(GetTempDir) +
    'bazar-hardware-test-' + IntToStr(GetProcessID);
  RemoveTree(Root);
  V1Dir := Root + PathDelim + 'src-v1';
  V3Dir := Root + PathDelim + 'src-v3';
  V4Dir := Root + PathDelim + 'src-v4';
  V1Archive := Root + PathDelim + 'archives' + PathDelim + 'v1' + PathDelim + 'editor-1.0.nar';
  V3Archive := Root + PathDelim + 'archives' + PathDelim + 'v3' + PathDelim + 'editor-1.0.nar';
  V4Archive := Root + PathDelim + 'archives' + PathDelim + 'v4' + PathDelim + 'editor-1.0.nar';

  Candidates := TStringList.Create;
  try
    if not ForceDirectories(V1Dir) or not ForceDirectories(V3Dir) or
       not ForceDirectories(V4Dir) then
      raise ENar.Create('не вдалося створити тимчасові каталоги апаратних варіантів');

    IconText := '';
    for I := 1 to CardIconSize do
      IconText := IconText + StringOfChar('.', CardIconSize) + #10;
    CardBase := 'card=3' + #10 + 'id=editor' + #10 + 'version=1.0' + #10 +
      'title=Редактор' + #10 + 'licence=LicenseRef-VOLNOSTI' + #10 +
      'system=1' + #10 + 'icon=icon.txt' + #10;
    WriteFile(V1Dir + PathDelim + 'package.card', CardBase + 'hw=v1' + #10);
    WriteFile(V3Dir + PathDelim + 'package.card', CardBase + 'hw=v3' + #10);
    WriteFile(V4Dir + PathDelim + 'package.card', CardBase + 'hw=v4' + #10);
    WriteFile(V1Dir + PathDelim + 'icon.txt', IconText);
    WriteFile(V3Dir + PathDelim + 'icon.txt', IconText);
    WriteFile(V4Dir + PathDelim + 'icon.txt', IconText);

    Check('Bazar: апаратний клас входить до NAR SHA-256',
      NarHash(V1Dir) <> NarHash(V3Dir));

    PackNarSafely(V1Dir, V1Archive);
    PackNarSafely(V3Dir, V3Archive);
    PackNarSafely(V4Dir, V4Archive);

    Candidates.Add(V1Archive);
    Candidates.Add(V3Archive);
    Installed := False;
    ErrorText := '';
    try
      Installed := InstallBestVariant(Candidates, 2, Root + PathDelim + 'store-v2',
        Dest, SelectedArchive, SelectedLevel);
    except
      on E: Exception do ErrorText := E.Message;
    end;
    Check('Bazar: повний install для CPU v2 ставить тільки NAR v1',
      Installed and (SelectedLevel = 1) and (SelectedArchive = V1Archive) and
      DirectoryExists(Dest));

    Installed := False;
    ErrorText := '';
    try
      Installed := InstallBestVariant(Candidates, 3, Root + PathDelim + 'store-v3',
        Dest, SelectedArchive, SelectedLevel);
    except
      on E: Exception do ErrorText := E.Message;
    end;
    Check('Bazar: повний install для CPU v3 ставить NAR v3',
      Installed and (SelectedLevel = 3) and (SelectedArchive = V3Archive) and
      DirectoryExists(Dest));

    Candidates.Clear;
    Candidates.Add(V4Archive);
    Refused := False;
    try
      InstallBestVariant(Candidates, 3, Root + PathDelim + 'store-incompatible',
        Dest, SelectedArchive, SelectedLevel);
    except
      on ENar do Refused := True;
    end;
    Check('Bazar: повний install відмовляє для єдиного v4 на CPU v3', Refused);

    { Підміна файла між інспекцією та встановленням не може змінити вибраний payload. }
    InspectNarVariant(V4Archive, Variants[0]);
    WriteFile(V4Archive, 'підмінений NAR');
    Refused := False;
    try
      InstallInspectedVariant(Variants[0], Root + PathDelim + 'store-raced', Dest);
    except
      on ENar do Refused := True;
    end;
    Check('Bazar: NAR, змінений після inspect, відхиляється повним SHA-256', Refused);
  finally
    Candidates.Free;
    RemoveTree(Root);
  end;
end;

procedure SelfTest;
var
  Root, A, B, Hi, Evil, NulTarget: string;
  X, Y, Z: string;
begin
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
  HardwareVariantSelfTest;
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
  WriteLn(StdErr, 'bazar install ПАКЕТ.nar [--root ПАПКА] [--hash ХЕШ] [--narinfo ФАЙЛ] [--trusted-keys ТЕКА] [--require-signature]');
  WriteLn(StdErr, 'bazar install --cpu-level vN ШЛЯХ1/ПАКЕТ.nar ШЛЯХ2/ПАКЕТ.nar ... [--root ПАПКА]');
  WriteLn(StdErr, 'bazar list [--root ПАПКА] | bazar remove ІМ''Я-ВЕРСІЯ-7HEX [--root ПАПКА]');
  WriteLn(StdErr, 'bazar check ПАПКА [--archive ПАКЕТ.nar]');
  WriteLn(StdErr, 'bazar pack ПАПКА ФАЙЛ.nar | bazar unpack ФАЙЛ.nar ПАПКА | bazar test | bazar narinfo-test');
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
  NarInfoPath, TrustedKeysDir, SignerKeyName: string;
  CpuLevelText, SelectedArchive: string;
  CpuLevel, SelectedLevel: Byte;
  HasArchive, HasNarInfo, HasTrustedKeys, RequireSignature: Boolean;
  HasCpuLevel, HasHash: Boolean;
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
      HasHash := Args.IndexOf('--hash') >= 0;
      Hash := TakeOption('--hash', Args);
      HasCpuLevel := Args.IndexOf('--cpu-level') >= 0;
      CpuLevelText := TakeOption('--cpu-level', Args);
      CpuLevel := 0;
      if HasCpuLevel and not BazarParseCpuLevel(CpuLevelText, CpuLevel) then
        raise ENar.Create('--cpu-level має бути одним із v1, v2, v3, v4');
      if HasCpuLevel and (ParamStr(1) <> 'install') then
        Usage;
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
      if (HasNarInfo or HasTrustedKeys or RequireSignature) and (ParamStr(1) <> 'install') then
        Usage;
      if HasTrustedKeys and not HasNarInfo then
        raise ENar.Create('--trusted-keys потребує --narinfo');
      if RequireSignature and (not HasNarInfo or not HasTrustedKeys) then
        raise ENar.Create('--require-signature потребує --narinfo та --trusted-keys');
      if HasCpuLevel and (HasHash or HasNarInfo or HasTrustedKeys or RequireSignature) then
        raise ENar.Create('--cpu-level не поєднується з --hash/--narinfo: перевірте вибраний NAR окремим install');
      HasArchive := Args.IndexOf('--archive') >= 0;
      Archive := TakeOption('--archive', Args);
      if HasArchive and (Archive = '') then
        raise ENar.Create('після --archive немає шляху до NAR');
      if HasArchive and (ParamStr(1) <> 'check') then
        Usage;
      if ParamStr(1) = 'test' then
        SelfTest
      else if (ParamStr(1) = 'narinfo-test') and (Args.Count = 0) then
        RunNarInfoSelfTest
      else if (ParamStr(1) = 'install') and HasCpuLevel and (Args.Count >= 1) then
      begin
        if InstallBestVariant(Args, CpuLevel, Root, Dest, SelectedArchive, SelectedLevel) then
          WriteLn('встановлено: ', Dest)
        else
          WriteLn('уже встановлено: ', Dest);
        WriteLn('вибрано ', BazarCpuLevelName(SelectedLevel), ': ', SelectedArchive);
      end
      else if (ParamStr(1) = 'install') and (Args.Count = 1) then
      begin
        if InstallNarWithTrust(Args[0], Root, Hash, Dest, NarInfoPath,
          TrustedKeysDir, RequireSignature, SignerKeyName) then
          WriteLn('встановлено: ', Dest)
        else
          WriteLn('уже встановлено: ', Dest);
        if SignerKeyName <> '' then
          WriteLn('підписав: ', SignerKeyName);
      end
      else if (ParamStr(1) = 'check') and (Args.Count = 1) then
      begin
        if IsLink(Args[0]) or not DirectoryExists(Args[0]) then
          raise ENar.Create('каталог пакета не знайдено або це символьне посилання: ' + Args[0]);
        PackageId := ExtractFileName(ExcludeTrailingPathDelimiter(ExpandFileName(Args[0])));
        if HasArchive then
        begin
          RequirePackageMatchesArchive(Args[0], Archive);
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
        ListBazar(Root)
      else if (ParamStr(1) = 'remove') and (Args.Count = 1) then
      begin
        RemoveInstalled(Args[0], Root);
        WriteLn('видалено: ', Args[0]);
      end
      else if (ParamStr(1) = 'pack') and (Args.Count = 2) then
        PackNarSafely(Args[0], Args[1])
      else if (ParamStr(1) = 'unpack') and (Args.Count = 2) then
      begin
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
