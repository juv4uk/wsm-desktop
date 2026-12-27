{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Джерело пакетів установки: тека на носії (index.txt, <nix32>.narinfo, nar/<id>.nar).
  Це перший крок #1651; кеш у гілці bazar-cache і стиснення xz лишаються наступними кроками.

  Дві дії, між якими нічого не змінюється у сховищі:

    BazarSourceVerify  лише читає. Для кожного пакета манифеста перевіряє: рядок index.txt,
                       narinfo, NAR (SHA-256 і розмір проти NarHash/NarSize), прив'язку ID до
                       вмісту (7 hex ID це початок SHA-256 NAR, ім'я narinfo це nix32 цього ж
                       хеша), картку package.card (id-версія, апаратний клас), точні залежності
                       картки й References narinfo (мусять бути в манифесті) і порядок
                       розгортання. Будь-яка розбіжність зупиняє все, нічого не записано.
    BazarSourceDeploy  розгортає перевірене в ПОРОЖНЄ сховище через bazar_manager у порядку
                       залежностей. Якщо щось не вдалось, уже поставлене знімається, і сховище
                       лишається порожнім. Після успіху звіряє, що встановлено рівно манифест.

  Модуль нічого не вигадує про підпис: якщо потрібен підпис (RequireSignature), потрібна тека
  довірених ключів, і це перевіряється до першого запису. Сам підпис перевіряє bazar_manager.
  Запис лише в Root (сховище); тека-джерело читається й не змінюється. Фізичні диски не чіпаються:
  Root задає той, хто викликає.
}
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
unit bazar_source;

interface

uses
  bazar_manifest;

const
  BazarSourceMax = BazarManifestPackageMax;

type
  TBazarSourcePackage = record
    Id: string;             { ім'я-версія-7hex }
    Stem: string;           { ім'я-версія, без -7hex }
    NarInfoPath: string;
    NarPath: string;
    NarSha256: string;      { hex, SHA-256 нестисненого NAR }
    NarSize: QWord;
    Temp: Boolean;          { NarPath лежить у scratch-теці й потребує зняття }
    NoCard: Boolean;        { у NAR нема package.card: ставиться як є, без залежностей, клас v1 }
  end;

  { Пакети в порядку розгортання: залежності йдуть перед тими, хто від них залежить. }
  TBazarSource = record
    Dir: string;
    Scratch: string;
    Count: LongInt;
    Packages: array[0..BazarSourceMax - 1] of TBazarSourcePackage;
  end;

{ Читає теку-джерело й не змінює її. CpuLevel 1..4 це клас машини (x86-64-v1..v4): пакет вищого
  класу відхиляється. ScratchDir потрібна лише для пакетів із Compression: xz: туди розпаковується
  нестиснений NAR (<id>.nar); тека має існувати, не бути символічним посиланням і не лежати в теці
  джерела. Для Compression: none може бути порожньою. }
function BazarSourceVerify(const Dir: string; const Manifest: TBazarManifest;
  CpuLevel: Byte; const ScratchDir: string; out Source: TBazarSource;
  out ErrorText: string): Boolean;

{ Знімає розпаковані NAR зі scratch-теки. Саму теку не чіпає: нею володіє викликач. }
procedure BazarSourceCleanup(const Source: TBazarSource);

{ Швидкий огляд для вікна: нічого не розпаковує й не пише. За манифестом і index.txt перевіряє
  narinfo (ім'я, StorePath, стиснення, URL), а файл передачі проти FileHash/FileSize. NarHash і
  вміст NAR тут НЕ перевіряються: це робить BazarSourceVerify перед розгортанням. Sizes це NarSize
  із narinfo (нестиснений розмір). Ids і Sizes йдуть у порядку манифеста. }
type
  TBazarSurveyIds = array of string;
  TBazarSurveySizes = array of Int64;

function BazarSourceSurvey(const Dir: string; const Manifest: TBazarManifest;
  out Ids: TBazarSurveyIds; out Sizes: TBazarSurveySizes; out ErrorText: string): Boolean;

{ Огляд покоління з ТЕКА/system.manifest: те саме, що BazarSourceSurvey, плюс номер покоління. }
function BazarSourceSurveyDir(const Dir: string; out Generation: Int64;
  out Ids: TBazarSurveyIds; out Sizes: TBazarSurveySizes; out ErrorText: string): Boolean;

{ Розгортає Source у порожнє сховище Root. Installed це кількість встановлених пакетів. }
function BazarSourceDeploy(const Source: TBazarSource; const Root, TrustedKeysDir: string;
  RequireSignature: Boolean; CpuLevel: Byte; out Installed: LongInt;
  out ErrorText: string): Boolean;

implementation

uses
  SysUtils, Classes, bazar_nar, bazar_sha256, bazar_narinfo, bazar_manager, bazar_xz, vy_card;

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

procedure RemoveInstalledOrRaise(const PackageId, Root: string);
var
  Err: string;
begin
  if not RemoveInstalled(PackageId, Root, Err) then
    raise ENar.Create(Err);
end;

const
  SmallFileMax = 1024 * 1024;
  NarSizeMax = Int64(4) * 1024 * 1024 * 1024;  { межа розпакованого NAR з narinfo }

type
  TFields = record
    StorePath, Url, Compression, FileHash, NarHash: string;
    FileSize, NarSize: string;
    References: string;
    Seen: LongInt;
  end;

function ReadSmall(const Path: string; out Text, ErrorText: string): Boolean;
var
  F: TFileStream;
begin
  Result := False;
  Text := '';
  ErrorText := '';
  if IsLink(Path) or (not IsRegularFile(Path)) then
  begin
    ErrorText := 'немає звичайного файла: ' + Path;
    Exit;
  end;
  try
    F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
    try
      if (F.Size <= 0) or (F.Size > SmallFileMax) then
      begin
        ErrorText := 'розмір файла поза межами 1..1 MiB: ' + Path;
        Exit;
      end;
      SetLength(Text, F.Size);
      F.ReadBuffer(Text[1], F.Size);
    finally
      F.Free;
    end;
  except
    on E: Exception do
    begin
      ErrorText := 'не вдалося прочитати ' + Path + ': ' + E.Message;
      Exit;
    end;
  end;
  Result := True;
end;

function NextLine(const Text: string; var Pos: SizeInt; out Line: string): Boolean;
var
  E: SizeInt;
begin
  Result := Pos <= Length(Text);
  if not Result then
    Exit;
  E := Pos;
  while (E <= Length(Text)) and (Text[E] <> #10) do
    Inc(E);
  Line := Copy(Text, Pos, E - Pos);
  Pos := E + 1;
end;

{ index.txt: "id <nix32>.narinfo". Повертає ім'я narinfo для id; повтор id це неоднозначність. }
function IndexLookup(const IndexText, Id: string; out InfoName, ErrorText: string): Boolean;
var
  Pos: SizeInt;
  Line: string;
  Sp: SizeInt;
  Found: LongInt;
begin
  Result := False;
  InfoName := '';
  ErrorText := '';
  Pos := 1;
  Found := 0;
  while NextLine(IndexText, Pos, Line) do
  begin
    Sp := System.Pos(' ', Line);
    if (Sp > 0) and (Copy(Line, 1, Sp - 1) = Id) then
    begin
      Inc(Found);
      InfoName := Copy(Line, Sp + 1, Length(Line));
    end;
  end;
  if Found = 0 then
    ErrorText := 'index.txt не містить пакета ' + Id
  else if Found > 1 then
    ErrorText := 'index.txt містить пакет ' + Id + ' кілька разів'
  else
    Result := True;
end;

function ParseFields(const Text: string; out F: TFields; out ErrorText: string): Boolean;
var
  Pos: SizeInt;
  Line, Key, Val: string;
  Sep: SizeInt;
  Mask: LongInt;
  Dup: Boolean;

  function Take(var Dest: string; Bit: LongInt): Boolean;
  begin
    Result := (Mask and Bit) = 0;
    if Result then
    begin
      Mask := Mask or Bit;
      Dest := Val;
    end
    else
      Dup := True;
  end;

begin
  Result := False;
  ErrorText := '';
  Dup := False;
  F.StorePath := '';
  F.Url := '';
  F.Compression := '';
  F.FileHash := '';
  F.NarHash := '';
  F.FileSize := '';
  F.NarSize := '';
  F.References := '';
  Mask := 0;
  Pos := 1;
  while NextLine(Text, Pos, Line) do
  begin
    if Line = '' then
      Continue;
    Sep := System.Pos(': ', Line);
    if Sep = 0 then
    begin
      if Copy(Line, Length(Line), 1) = ':' then
      begin
        Key := Copy(Line, 1, Length(Line) - 1);
        Val := '';
      end
      else
      begin
        ErrorText := 'рядок narinfo без "ключ: значення"';
        Exit;
      end;
    end
    else
    begin
      Key := Copy(Line, 1, Sep - 1);
      Val := Copy(Line, Sep + 2, Length(Line));
    end;
    if Key = 'StorePath' then begin if not Take(F.StorePath, 1) then Break end
    else if Key = 'URL' then begin if not Take(F.Url, 2) then Break end
    else if Key = 'Compression' then begin if not Take(F.Compression, 4) then Break end
    else if Key = 'FileHash' then begin if not Take(F.FileHash, 8) then Break end
    else if Key = 'FileSize' then begin if not Take(F.FileSize, 16) then Break end
    else if Key = 'NarHash' then begin if not Take(F.NarHash, 32) then Break end
    else if Key = 'NarSize' then begin if not Take(F.NarSize, 64) then Break end
    else if Key = 'References' then begin if not Take(F.References, 128) then Break end;
  end;
  if Dup or ((Mask and 127) <> 127) then
  begin
    ErrorText := 'narinfo без обов''язкових полів або з повтором поля';
    Exit;
  end;
  if (Mask and 128) = 0 then
    F.References := '';
  Result := True;
end;

function SafeUrl(const Url, Id, Ext: string): Boolean;
begin
  { Лише nar/<id>.nar або nar/<id>.nar.xz: жодних обходів каталогів і сторонніх імен. }
  Result := Url = 'nar/' + Id + Ext;
end;

function Sha256OfFile(const Path: string; out Hex: string; out Size: QWord;
  out ErrorText: string): Boolean;
var
  F: TFileStream;
begin
  Result := False;
  Hex := '';
  Size := 0;
  ErrorText := '';
  if IsLink(Path) or (not IsRegularFile(Path)) then
  begin
    ErrorText := 'NAR відсутній або це не звичайний файл: ' + Path;
    Exit;
  end;
  try
    F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
    try
      Size := QWord(F.Size);
      Hex := Sha256Stream(F);
    finally
      F.Free;
    end;
  except
    on E: Exception do
    begin
      ErrorText := 'не вдалося прочитати NAR ' + Path + ': ' + E.Message;
      Exit;
    end;
  end;
  Result := True;
end;

function IndexOfId(const Manifest: TBazarManifest; const Id: string): LongInt;
var
  I: LongInt;
begin
  for I := 0 to Manifest.PackageCount - 1 do
    if Manifest.Packages[I].Id = Id then
      Exit(I);
  Result := -1;
end;

{ Розбирає References ("id id id") і перевіряє, що кожне посилання є в манифесті (або це сам пакет). }
function CheckReferences(const Refs, Own: string; const Manifest: TBazarManifest;
  out ErrorText: string): Boolean;
var
  Pos, E: SizeInt;
  Item: string;
begin
  Result := False;
  ErrorText := '';
  Pos := 1;
  while Pos <= Length(Refs) do
  begin
    E := Pos;
    while (E <= Length(Refs)) and (Refs[E] <> ' ') do
      Inc(E);
    Item := Copy(Refs, Pos, E - Pos);
    Pos := E + 1;
    if (Item <> '') and (Item <> Own) and (IndexOfId(Manifest, Item) < 0) then
    begin
      ErrorText := 'narinfo посилається на ' + Item + ', якого нема в манифесті';
      Exit;
    end;
  end;
  Result := True;
end;

{ Розпаковує передачу .xz у Scratch/<id>.nar. Усі межі беруться з narinfo, який ще не довірений:
  NarSize обмежений NarSizeMax і є жорсткою межею виводу (захист від бомби), точний розмір виводу
  мусить збігтися з NarSize, а FileHash/FileSize мусять відповідати справжньому .xz-файлу. }
function UnpackXz(const XzPath, Scratch, Id: string; const F: TFields;
  var P: TBazarSourcePackage; out ErrorText: string): Boolean;
var
  XHex, Target, DecErr: string;
  XSize, W: QWord;
  NarSize: Int64;
  Src, Dst: TFileStream;
  Ok: Boolean;
begin
  Result := False;
  ErrorText := '';
  if Scratch = '' then
  begin
    ErrorText := 'для Compression: xz потрібна scratch-тека';
    Exit;
  end;
  if (not TryStrToInt64(F.NarSize, NarSize)) or (NarSize < 1) or (NarSize > NarSizeMax) then
  begin
    ErrorText := 'NarSize поза межами 1..' + IntToStr(NarSizeMax);
    Exit;
  end;
  if not Sha256OfFile(XzPath, XHex, XSize, DecErr) then
  begin
    ErrorText := DecErr;
    Exit;
  end;
  if 'sha256:' + Copy(NarInfoHashNixBase32(XHex), 1, 52) <> F.FileHash then
  begin
    ErrorText := 'FileHash narinfo не збігається з .xz-файлом';
    Exit;
  end;
  if IntToStr(XSize) <> F.FileSize then
  begin
    ErrorText := 'FileSize narinfo не збігається з розміром .xz-файла';
    Exit;
  end;
  Target := Scratch + Id + '.nar';
  if IsLink(Target) then
  begin
    ErrorText := 'у scratch-теці вже є символічне посилання ' + Target;
    Exit;
  end;
  P.NarPath := Target;
  P.Temp := True;
  Ok := False;
  try
    Src := TFileStream.Create(XzPath, fmOpenRead or fmShareDenyWrite);
    try
      Dst := TFileStream.Create(Target, fmCreate);
      try
        Ok := XzDecode(Src, Dst, QWord(NarSize), W, DecErr);
      finally
        Dst.Free;
      end;
    finally
      Src.Free;
    end;
  except
    on E: Exception do
    begin
      Ok := False;
      DecErr := E.Message;
    end;
  end;
  if not Ok then
  begin
    ErrorText := 'розпаковка xz: ' + DecErr;
    Exit;
  end;
  if W <> QWord(NarSize) then
  begin
    ErrorText := 'розпаковано ' + IntToStr(W) + ' байт, NarSize каже ' + IntToStr(NarSize);
    Exit;
  end;
  Result := True;
end;

function VerifyOne(const Dir, IndexText, ScratchDir: string; const Manifest: TBazarManifest;
  I: LongInt; CpuLevel: Byte; var P: TBazarSourcePackage; out NeedIds: TStringList;
  out ErrorText: string): Boolean;
var
  Id, InfoName, InfoText, Err, Hex, Ext: string;
  F: TFields;
  Size: QWord;
  Card: TCard;
  HasCard: Boolean;
  Tmp, Nix: string;
  J: LongInt;
begin
  Result := False;
  NeedIds := nil;
  Id := Manifest.Packages[I].Id;
  P.Id := Id;
  if not IndexLookup(IndexText, Id, InfoName, Err) then
  begin
    ErrorText := Err;
    Exit;
  end;
  if InfoName <> Manifest.Packages[I].NarInfo then
  begin
    ErrorText := Id + ': index.txt вказує на інший narinfo, ніж манифест';
    Exit;
  end;
  P.NarInfoPath := Dir + InfoName;
  if not ReadSmall(P.NarInfoPath, InfoText, Err) then
  begin
    ErrorText := Id + ': ' + Err;
    Exit;
  end;
  if not ParseFields(InfoText, F, Err) then
  begin
    ErrorText := Id + ': ' + Err;
    Exit;
  end;
  if F.StorePath <> '/bazar/' + Id then
  begin
    ErrorText := Id + ': StorePath narinfo не відповідає ID';
    Exit;
  end;
  P.Temp := False;
  P.NoCard := False;
  if (F.Compression <> 'none') and (F.Compression <> 'xz') then
  begin
    ErrorText := Id + ': непідтримуване стиснення ' + F.Compression + ' (потрібно none або xz)';
    Exit;
  end;
  if F.Compression = 'xz' then
    Ext := '.nar.xz'
  else
    Ext := '.nar';
  if not SafeUrl(F.Url, Id, Ext) then
  begin
    ErrorText := Id + ': URL має бути nar/' + Id + Ext;
    Exit;
  end;
  if F.Compression = 'xz' then
  begin
    { Передача це .xz: звіряємо FileHash/FileSize, розпаковуємо в scratch з межею NarSize,
      далі перевіряємо вже нестиснений NAR точно так само, як для none. }
    if not UnpackXz(Dir + F.Url, ScratchDir, Id, F, P, Err) then
    begin
      ErrorText := Id + ': ' + Err;
      Exit;
    end;
  end
  else
    P.NarPath := Dir + F.Url;
  if not Sha256OfFile(P.NarPath, Hex, Size, Err) then
  begin
    ErrorText := Id + ': ' + Err;
    Exit;
  end;
  if not NarInfoMatches(InfoText, Hex, Size, Err) then
  begin
    ErrorText := Id + ': NAR не збігається з narinfo: ' + Err;
    Exit;
  end;
  { Нестиснений NAR: передача й вміст це той самий файл. }
  if (F.Compression = 'none') and ((F.FileHash <> F.NarHash) or (F.FileSize <> F.NarSize)) then
  begin
    ErrorText := Id + ': FileHash/FileSize не збігаються з NarHash/NarSize при Compression: none';
    Exit;
  end;
  P.NarSha256 := Hex;
  P.NarSize := Size;
  if (Length(Id) < 9) or (Copy(Id, Length(Id) - 7, 8) <> '-' + Copy(Hex, 1, 7)) then
  begin
    ErrorText := Id + ': 7 hex ID не збігаються з початком SHA-256 NAR';
    Exit;
  end;
  P.Stem := Copy(Id, 1, Length(Id) - 8);
  Nix := NarInfoHashNixBase32(Hex);
  if Copy(Nix, 1, 32) + '.narinfo' <> InfoName then
  begin
    ErrorText := Id + ': ім''я narinfo не відповідає хешу NAR';
    Exit;
  end;
  if not CheckReferences(F.References, Id, Manifest, Err) then
  begin
    ErrorText := Id + ': ' + Err;
    Exit;
  end;

  { Картка: id-версія, апаратний клас і точні залежності. Розпаковка іде в тимчасову теку,
    не в сховище. }
  try
    InspectNarCandidateOrRaise(P.NarPath, Card, HasCard, Tmp);
  except
    on E: Exception do
    begin
      ErrorText := Id + ': NAR не пройшов інспекцію: ' + E.Message;
      Exit;
    end;
  end;
  if Tmp <> Hex then
  begin
    ErrorText := Id + ': NAR змінився під час перевірки';
    Exit;
  end;
  P.NoCard := not HasCard;
  NeedIds := TStringList.Create;
  if P.NoCard then
  begin
    { Без картки пакет не заявляє ні залежностей, ні апаратного класу (v1), ні прав: bazar install
      ставить такі пакети так само. Ім'я для встановлення береться з ID, тож потрібен stage у scratch. }
    if ScratchDir = '' then
    begin
      FreeAndNil(NeedIds);
      ErrorText := Id + ': пакет без package.card потребує scratch-теки для встановлення';
      Exit;
    end;
    Result := True;
    Exit;
  end;
  if Card.Id + '-' + Card.Version <> P.Stem then
  begin
    FreeAndNil(NeedIds);
    ErrorText := Id + ': ID не збігається з id-version у package.card';
    Exit;
  end;
  if Card.HardwareLevel > CpuLevel then
  begin
    FreeAndNil(NeedIds);
    ErrorText := Id + ': пакет потребує ' + CardHardwareLevelName(Card.HardwareLevel) +
      ', машина має лише ' + CardHardwareLevelName(CpuLevel);
    Exit;
  end;
  for J := 0 to Card.NeedCount - 1 do
  begin
    if IndexOfId(Manifest, Card.Needs[J]) < 0 then
    begin
      FreeAndNil(NeedIds);
      ErrorText := Id + ': картка потребує ' + Card.Needs[J] + ', якого нема в манифесті';
      Exit;
    end;
    NeedIds.Add(Card.Needs[J]);
  end;
  Result := True;
end;

function SurveyRun(const Dir: string; const Manifest: TBazarManifest;
  var Ids: TBazarSurveyIds; var Sizes: TBazarSurveySizes; out ErrorText: string): Boolean;
var
  D, IndexText, InfoText, InfoName, Err, Id, Ext, Hex: string;
  F: TFields;
  I: LongInt;
  NarSize: Int64;
  XSize: QWord;
begin
  Result := False;
  ErrorText := '';
  SetLength(Ids, 0);
  SetLength(Sizes, 0);
  if (Manifest.PackageCount < 1) or (Manifest.PackageCount > BazarSourceMax) then
  begin
    ErrorText := 'манифест має хибну кількість пакетів';
    Exit;
  end;
  D := IncludeTrailingPathDelimiter(Dir);
  if not ReadSmall(D + 'index.txt', IndexText, Err) then
  begin
    ErrorText := 'index.txt: ' + Err;
    Exit;
  end;
  SetLength(Ids, Manifest.PackageCount);
  SetLength(Sizes, Manifest.PackageCount);
  for I := 0 to Manifest.PackageCount - 1 do
  begin
    Id := Manifest.Packages[I].Id;
    if (not IndexLookup(IndexText, Id, InfoName, Err)) or (InfoName <> Manifest.Packages[I].NarInfo) then
    begin
      if Err = '' then
        Err := 'index.txt вказує на інший narinfo, ніж манифест';
      ErrorText := Id + ': ' + Err;
      Exit;
    end;
    if (not ReadSmall(D + InfoName, InfoText, Err)) or (not ParseFields(InfoText, F, Err)) then
    begin
      ErrorText := Id + ': ' + Err;
      Exit;
    end;
    if F.StorePath <> '/bazar/' + Id then
    begin
      ErrorText := Id + ': StorePath narinfo не відповідає ID';
      Exit;
    end;
    if (F.Compression <> 'none') and (F.Compression <> 'xz') then
    begin
      ErrorText := Id + ': непідтримуване стиснення ' + F.Compression;
      Exit;
    end;
    if F.Compression = 'xz' then
      Ext := '.nar.xz'
    else
      Ext := '.nar';
    if not SafeUrl(F.Url, Id, Ext) then
    begin
      ErrorText := Id + ': URL має бути nar/' + Id + Ext;
      Exit;
    end;
    if (not TryStrToInt64(F.NarSize, NarSize)) or (NarSize < 1) or (NarSize > NarSizeMax) then
    begin
      ErrorText := Id + ': NarSize поза межами 1..' + IntToStr(NarSizeMax);
      Exit;
    end;
    if not Sha256OfFile(D + F.Url, Hex, XSize, Err) then
    begin
      ErrorText := Id + ': ' + Err;
      Exit;
    end;
    if 'sha256:' + Copy(NarInfoHashNixBase32(Hex), 1, 52) <> F.FileHash then
    begin
      ErrorText := Id + AnsiString(': FileHash narinfo не збігається з файлом передачі (narinfo ') +
        F.FileHash + AnsiString(', файл sha256:') + Copy(NarInfoHashNixBase32(Hex), 1, 52) + ')';
      Exit;
    end;
    if IntToStr(XSize) <> F.FileSize then
    begin
      ErrorText := Id + ': FileSize narinfo не збігається з розміром файла передачі';
      Exit;
    end;
    Ids[I] := Id;
    Sizes[I] := NarSize;
  end;
  Result := True;
end;

function BazarSourceSurvey(const Dir: string; const Manifest: TBazarManifest;
  out Ids: TBazarSurveyIds; out Sizes: TBazarSurveySizes; out ErrorText: string): Boolean;
begin
  Result := SurveyRun(Dir, Manifest, Ids, Sizes, ErrorText);
  if not Result then
  begin
    SetLength(Ids, 0);
    SetLength(Sizes, 0);
  end;
end;

function BazarSourceSurveyDir(const Dir: string; out Generation: Int64;
  out Ids: TBazarSurveyIds; out Sizes: TBazarSurveySizes; out ErrorText: string): Boolean;
var
  Text, Err: string;
  Manifest: TBazarManifest;
begin
  Result := False;
  Generation := 0;
  SetLength(Ids, 0);
  SetLength(Sizes, 0);
  if not ReadSmall(IncludeTrailingPathDelimiter(Dir) + 'system.manifest', Text, Err) then
  begin
    ErrorText := 'system.manifest: ' + Err;
    Exit;
  end;
  if not BazarManifestParse(Text, Manifest, Err) then
  begin
    ErrorText := 'system.manifest: ' + Err;
    Exit;
  end;
  if not BazarSourceSurvey(Dir, Manifest, Ids, Sizes, ErrorText) then
    Exit;
  Generation := Manifest.Generation;
  Result := True;
end;

function SamePathOrInside(const Inner, Outer: string): Boolean;
var
  A, B: string;
begin
  A := IncludeTrailingPathDelimiter(ExpandFileName(Inner));
  B := IncludeTrailingPathDelimiter(ExpandFileName(Outer));
  Result := (Length(A) >= Length(B)) and (Copy(A, 1, Length(B)) = B);
end;

function BazarSourceVerify(const Dir: string; const Manifest: TBazarManifest;
  CpuLevel: Byte; const ScratchDir: string; out Source: TBazarSource;
  out ErrorText: string): Boolean;
var
  D, S, IndexText: string;
  I, J, K, Placed, Slot: LongInt;
  Per: array of TBazarSourcePackage;
  Needs: array of TStringList;
  Done: array of Boolean;
  Ready: Boolean;
  Err: string;
begin
  Result := False;
  ErrorText := '';
  Source.Dir := '';
  Source.Scratch := '';
  Source.Count := 0;
  if (CpuLevel < 1) or (CpuLevel > 4) then
  begin
    ErrorText := 'клас машини має бути 1..4';
    Exit;
  end;
  if (Manifest.PackageCount < 1) or (Manifest.PackageCount > BazarSourceMax) then
  begin
    ErrorText := 'у манифесті нема пакетів';
    Exit;
  end;
  if Dir = '' then
  begin
    ErrorText := 'тека джерела не задана';
    Exit;
  end;
  D := IncludeTrailingPathDelimiter(Dir);
  if IsLink(ExcludeTrailingPathDelimiter(D)) or (not DirectoryExists(D)) then
  begin
    ErrorText := 'теки джерела нема або це символічне посилання: ' + Dir;
    Exit;
  end;
  if not ReadSmall(D + 'index.txt', IndexText, Err) then
  begin
    ErrorText := 'index.txt: ' + Err;
    Exit;
  end;
  S := '';
  if ScratchDir <> '' then
  begin
    S := IncludeTrailingPathDelimiter(ScratchDir);
    if IsLink(ExcludeTrailingPathDelimiter(S)) or (not DirectoryExists(S)) then
    begin
      ErrorText := 'scratch-теки нема або це символічне посилання: ' + ScratchDir;
      Exit;
    end;
    if SamePathOrInside(S, D) or SamePathOrInside(D, S) then
    begin
      ErrorText := 'scratch-тека й тека джерела не можуть лежати одна в одній';
      Exit;
    end;
  end;

  SetLength(Per, Manifest.PackageCount);
  SetLength(Needs, Manifest.PackageCount);
  SetLength(Done, Manifest.PackageCount);
  for I := 0 to Manifest.PackageCount - 1 do
    Needs[I] := nil;
  try
    for I := 0 to Manifest.PackageCount - 1 do
      if not VerifyOne(D, IndexText, S, Manifest, I, CpuLevel, Per[I], Needs[I], ErrorText) then
        Exit;

    { Порядок розгортання: на кожному кроці перший за манифестом пакет, чиї залежності вже стоять. }
    Placed := 0;
    while Placed < Manifest.PackageCount do
    begin
      Slot := -1;
      for I := 0 to Manifest.PackageCount - 1 do
      begin
        if Done[I] then
          Continue;
        Ready := True;
        for J := 0 to Needs[I].Count - 1 do
        begin
          K := IndexOfId(Manifest, Needs[I][J]);
          if (K < 0) or ((not Done[K]) and (K <> I)) then
          begin
            Ready := False;
            Break;
          end;
        end;
        if Ready then
        begin
          Slot := I;
          Break;
        end;
      end;
      if Slot < 0 then
      begin
        ErrorText := 'залежності пакетів утворюють цикл';
        Exit;
      end;
      Done[Slot] := True;
      Source.Packages[Placed] := Per[Slot];
      Inc(Placed);
    end;
    Source.Dir := D;
    Source.Scratch := S;
    Source.Count := Placed;
    Result := True;
  finally
    { Невдача знімає все розпаковане: після відмови у scratch нічого не лишається. }
    if not Result then
      for I := 0 to High(Per) do
        if Per[I].Temp and (Per[I].NarPath <> '') and FileExists(Per[I].NarPath) then
          DeleteFile(Per[I].NarPath);
    for I := 0 to High(Needs) do
      Needs[I].Free;
  end;
end;

procedure BazarSourceCleanup(const Source: TBazarSource);
var
  I: LongInt;
begin
  for I := 0 to Source.Count - 1 do
    if Source.Packages[I].Temp and (Source.Packages[I].NarPath <> '') and
       (not IsLink(Source.Packages[I].NarPath)) and FileExists(Source.Packages[I].NarPath) then
      DeleteFile(Source.Packages[I].NarPath);
end;

procedure Rollback(const Source: TBazarSource; Upto: LongInt; const Root: string);
var
  I: LongInt;
begin
  for I := Upto - 1 downto 0 do
    try
      RemoveInstalledOrRaise(Source.Packages[I].Id, Root);
    except
      { Знімаємо скільки вдасться; підсумок покаже, чи сховище порожнє. }
    end;
end;

{ Кладе NAR пакета без картки у <scratch>/stage/<ім'я-версія>.nar. Тимчасовий NAR переноситься,
  NAR із джерела копіюється: джерело не змінюється. }
function StageNar(const Source: TBazarSource; I: LongInt; out Staged, ErrorText: string): Boolean;
var
  Dir: string;
  Src, Dst: TFileStream;
begin
  Result := False;
  Staged := '';
  ErrorText := '';
  if Source.Scratch = '' then
  begin
    ErrorText := 'потрібна scratch-тека';
    Exit;
  end;
  Dir := Source.Scratch + 'stage' + PathDelim;
  if IsLink(ExcludeTrailingPathDelimiter(Dir)) then
  begin
    ErrorText := 'scratch/stage це символічне посилання';
    Exit;
  end;
  ForceDirectories(Dir);
  Staged := Dir + Source.Packages[I].Stem + '.nar';
  if IsLink(Staged) or FileExists(Staged) then
  begin
    ErrorText := 'у scratch/stage вже є ' + Staged + ' (два пакети з однаковим ім''ям-версією?)';
    Staged := '';
    Exit;
  end;
  try
    if Source.Packages[I].Temp then
    begin
      if not RenameFile(Source.Packages[I].NarPath, Staged) then
      begin
        ErrorText := 'не вдалося перенести розпакований NAR у stage';
        Staged := '';
        Exit;
      end;
    end
    else
    begin
      Src := TFileStream.Create(Source.Packages[I].NarPath, fmOpenRead or fmShareDenyWrite);
      try
        Dst := TFileStream.Create(Staged, fmCreate);
        try
          Dst.CopyFrom(Src, 0);
        finally
          Dst.Free;
        end;
      finally
        Src.Free;
      end;
    end;
  except
    on E: Exception do
    begin
      ErrorText := 'stage: ' + E.Message;
      if FileExists(Staged) then
        DeleteFile(Staged);
      Staged := '';
      Exit;
    end;
  end;
  Result := True;
end;

function BazarSourceDeploy(
const Source: TBazarSource; const Root, TrustedKeysDir: string;
  RequireSignature: Boolean; CpuLevel: Byte; out Installed: LongInt;
  out ErrorText: string): Boolean;
var
  Items: TBazarInstalledPackages;
  Truncated: Boolean;
  I, J: LongInt;
  Dest, Signer, Err: string;
  NarArg, StemArg, Staged: string;
  State: TBazarOperationState;
  Found: Boolean;
begin
  Result := False;
  Installed := 0;
  ErrorText := '';
  if (Source.Count < 1) or (Source.Dir = '') then
  begin
    ErrorText := 'джерело не перевірено';
    Exit;
  end;
  if (CpuLevel < 1) or (CpuLevel > 4) then
  begin
    ErrorText := 'клас машини має бути 1..4';
    Exit;
  end;
  if Root = '' then
  begin
    ErrorText := 'сховище не задане';
    Exit;
  end;
  if SamePathOrInside(Root, Source.Dir) then
  begin
    ErrorText := 'сховище не може лежати в теці джерела';
    Exit;
  end;
  if RequireSignature and (TrustedKeysDir = '') then
  begin
    ErrorText := 'потрібен підпис, але тека довірених ключів не задана';
    Exit;
  end;
  { Розгортаємо лише в порожнє сховище: так відкат знімає рівно те, що поставили ми. }
  if DirectoryExists(Root) then
  begin
    if not BazarManagerList(Root, Items, Truncated, Err) then
    begin
      ErrorText := 'не вдалося перелічити сховище: ' + Err;
      Exit;
    end;
    if Truncated or (Length(Items) <> 0) then
    begin
      ErrorText := 'сховище не порожнє: розгортання з джерела лише в порожнє';
      Exit;
    end;
  end;

  for I := 0 to Source.Count - 1 do
  begin
    NarArg := Source.Packages[I].NarPath;
    StemArg := Source.Packages[I].Stem;
    Staged := '';
    if Source.Packages[I].NoCard then
    begin
      { Без картки ім'я пакета береться з імені файла: кладемо NAR у scratch/stage як <ім'я-версія>.nar. }
      if not StageNar(Source, I, Staged, Err) then
      begin
        ErrorText := Source.Packages[I].Id + ': ' + Err;
        Rollback(Source, I, Root);
        ErrorText := ErrorText + '; відкат: знято пакетів ' + IntToStr(I);
        Exit;
      end;
      NarArg := Staged;
      StemArg := '';
    end;
    State := BazarManagerInstall(NarArg, Root, Source.Packages[I].NarSha256,
      Source.Packages[I].NarInfoPath, TrustedKeysDir, RequireSignature, CpuLevel,
      StemArg, Dest, Signer, Err);
    if Staged <> '' then
      DeleteFile(Staged);
    if (State <> bosChanged) or (ExtractFileName(ExcludeTrailingPathDelimiter(Dest)) <>
      Source.Packages[I].Id) then
    begin
      if State = bosFailed then
        ErrorText := Source.Packages[I].Id + ': ' + Err
      else
        ErrorText := Source.Packages[I].Id + ': пакет уже був у сховищі або став під іншим ID';
      Rollback(Source, I + 1, Root);
      ErrorText := ErrorText + '; відкат: знято пакетів ' + IntToStr(I + 1);
      Exit;
    end;
  end;

  { Постумова: у сховищі рівно манифест. }
  if (not BazarManagerList(Root, Items, Truncated, Err)) or Truncated or
    (Length(Items) <> Source.Count) then
  begin
    Rollback(Source, Source.Count, Root);
    ErrorText := 'після розгортання сховище не збігається з манифестом; відкат виконано';
    Exit;
  end;
  for I := 0 to Source.Count - 1 do
  begin
    Found := False;
    for J := 0 to High(Items) do
      if Items[J].Id = Source.Packages[I].Id then
        Found := True;
    if not Found then
    begin
      Rollback(Source, Source.Count, Root);
      ErrorText := 'після розгортання нема пакета ' + Source.Packages[I].Id + '; відкат виконано';
      Exit;
    end;
  end;
  Installed := Source.Count;
  Result := True;
end;

end.
