{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{
  Джерело пакет╕в установки: тека на нос╕╖ (index.txt, <nix32>.narinfo, nar/<id>.nar).
  Це перший крок #1651; кеш у г╕лц╕ bazar-cache ╕ стиснення xz лишаються наступними кроками.

  Дв╕ д╕╖, м╕ж якими н╕чого не зм╕ню╓ться у сховищ╕:

    BazarSourceVerify  лише чита╓. Для кожного пакета манифеста перев╕ря╓: рядок index.txt,
                       narinfo, NAR (SHA-256 ╕ розм╕р проти NarHash/NarSize), прив'язку ID до
                       вм╕сту (7 hex ID це початок SHA-256 NAR, ╕м'я narinfo це nix32 цього ж
                       хеша), картку package.card (id-верс╕я, апаратний клас), точн╕ залежност╕
                       картки й References narinfo (мусять бути в манифест╕) ╕ порядок
                       розгортання. Будь-яка розб╕жн╕сть зупиня╓ все, н╕чого не записано.
    BazarSourceDeploy  розгорта╓ перев╕рене в ПОРОЖН╢ сховище через bazar_manager у порядку
                       залежностей. Якщо щось не вдалось, уже поставлене зн╕ма╓ться, ╕ сховище
                       лиша╓ться порожн╕м. П╕сля усп╕ху зв╕ря╓, що встановлено р╕вно манифест.

  Модуль н╕чого не вигаду╓ про п╕дпис: якщо потр╕бен п╕дпис (RequireSignature), потр╕бна тека
  дов╕рених ключ╕в, ╕ це перев╕ря╓ться до першого запису. Сам п╕дпис перев╕ря╓ bazar_manager.
  Запис лише в Root (сховище); тека-джерело чита╓ться й не зм╕ню╓ться. Ф╕зичн╕ диски не ч╕паються:
  Root зада╓ той, хто виклика╓.
}
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
unit bazar_source;

interface

uses
  bazar_manifest;

const
  BazarSourceMax = BazarManifestPackageMax;

type
  TBazarSourcePackage = record
    Id: string;             { ╕м'я-верс╕я-7hex }
    Stem: string;           { ╕м'я-верс╕я, без -7hex }
    NarInfoPath: string;
    NarPath: string;
    NarSha256: string;      { hex, SHA-256 нестисненого NAR }
    NarSize: QWord;
    Temp: Boolean;          { NarPath лежить у scratch-тец╕ й потребу╓ зняття }
    NoCard: Boolean;        { у NAR нема package.card: ставиться як ╓, без залежностей, клас v1 }
  end;

  { Пакети в порядку розгортання: залежност╕ йдуть перед тими, хто в╕д них залежить. }
  TBazarSource = record
    Dir: string;
    Scratch: string;
    Count: LongInt;
    Packages: array[0..BazarSourceMax - 1] of TBazarSourcePackage;
  end;

{ Чита╓ теку-джерело й не зм╕ню╓ ╖╖. CpuLevel 1..4 це клас машини (x86-64-v1..v4): пакет вищого
  класу в╕дхиля╓ться. ScratchDir потр╕бна лише для пакет╕в ╕з Compression: xz: туди розпакову╓ться
  нестиснений NAR (<id>.nar); тека ма╓ ╕снувати, не бути символ╕чним посиланням ╕ не лежати в тец╕
  джерела. Для Compression: none може бути порожньою. }
function BazarSourceVerify(const Dir: string; const Manifest: TBazarManifest;
  CpuLevel: Byte; const ScratchDir: string; out Source: TBazarSource;
  out ErrorText: string): Boolean;

{ Зн╕ма╓ розпакован╕ NAR з╕ scratch-теки. Саму теку не ч╕па╓: нею волод╕╓ викликач. }
procedure BazarSourceCleanup(const Source: TBazarSource);

{ Швидкий огляд для в╕кна: н╕чого не розпакову╓ й не пише. За манифестом ╕ index.txt перев╕ря╓
  narinfo (╕м'я, StorePath, стиснення, URL), а файл передач╕ проти FileHash/FileSize. NarHash ╕
  вм╕ст NAR тут НЕ перев╕ряються: це робить BazarSourceVerify перед розгортанням. Sizes це NarSize
  ╕з narinfo (нестиснений розм╕р). Ids ╕ Sizes йдуть у порядку манифеста. }
type
  TBazarSurveyIds = array of string;
  TBazarSurveySizes = array of Int64;

function BazarSourceSurvey(const Dir: string; const Manifest: TBazarManifest;
  out Ids: TBazarSurveyIds; out Sizes: TBazarSurveySizes; out ErrorText: string): Boolean;

{ Огляд покол╕ння з ТЕКА/system.manifest: те саме, що BazarSourceSurvey, плюс номер покол╕ння. }
function BazarSourceSurveyDir(const Dir: string; out Generation: Int64;
  out Ids: TBazarSurveyIds; out Sizes: TBazarSurveySizes; out ErrorText: string): Boolean;

{ Розгорта╓ Source у порожн╓ сховище Root. Installed це к╕льк╕сть встановлених пакет╕в. }
function BazarSourceDeploy(const Source: TBazarSource; const Root, TrustedKeysDir: string;
  RequireSignature: Boolean; CpuLevel: Byte; out Installed: LongInt;
  out ErrorText: string): Boolean;

implementation

uses
  SysUtils, Classes, bazar_nar, bazar_sha256, bazar_narinfo, bazar_manager, bazar_xz, vy_card;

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
    ErrorText := 'нема╓ звичайного файла: ' + Path;
    Exit;
  end;
  try
    F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
    try
      if (F.Size <= 0) or (F.Size > SmallFileMax) then
      begin
        ErrorText := 'розм╕р файла поза межами 1..1 MiB: ' + Path;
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

{ index.txt: "id <nix32>.narinfo". Поверта╓ ╕м'я narinfo для id; повтор id це неоднозначн╕сть. }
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
    ErrorText := 'index.txt не м╕стить пакета ' + Id
  else if Found > 1 then
    ErrorText := 'index.txt м╕стить пакет ' + Id + ' к╕лька раз╕в'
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
    ErrorText := 'narinfo без обов''язкових пол╕в або з повтором поля';
    Exit;
  end;
  if (Mask and 128) = 0 then
    F.References := '';
  Result := True;
end;

function SafeUrl(const Url, Id, Ext: string): Boolean;
begin
  { Лише nar/<id>.nar або nar/<id>.nar.xz: жодних обход╕в каталог╕в ╕ сторонн╕х ╕мен. }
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
    ErrorText := 'NAR в╕дсутн╕й або це не звичайний файл: ' + Path;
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

{ Розбира╓ References ("id id id") ╕ перев╕ря╓, що кожне посилання ╓ в манифест╕ (або це сам пакет). }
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
      ErrorText := 'narinfo посила╓ться на ' + Item + ', якого нема в манифест╕';
      Exit;
    end;
  end;
  Result := True;
end;

{ Розпакову╓ передачу .xz у Scratch/<id>.nar. Ус╕ меж╕ беруться з narinfo, який ще не дов╕рений:
  NarSize обмежений NarSizeMax ╕ ╓ жорсткою межею виводу (захист в╕д бомби), точний розм╕р виводу
  мусить зб╕гтися з NarSize, а FileHash/FileSize мусять в╕дпов╕дати справжньому .xz-файлу. }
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
    ErrorText := 'для Compression: xz потр╕бна scratch-тека';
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
    ErrorText := 'FileHash narinfo не зб╕га╓ться з .xz-файлом';
    Exit;
  end;
  if IntToStr(XSize) <> F.FileSize then
  begin
    ErrorText := 'FileSize narinfo не зб╕га╓ться з розм╕ром .xz-файла';
    Exit;
  end;
  Target := Scratch + Id + '.nar';
  if IsLink(Target) then
  begin
    ErrorText := 'у scratch-тец╕ вже ╓ символ╕чне посилання ' + Target;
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
    ErrorText := Id + ': index.txt вказу╓ на ╕нший narinfo, н╕ж манифест';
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
    ErrorText := Id + ': StorePath narinfo не в╕дпов╕да╓ ID';
    Exit;
  end;
  P.Temp := False;
  P.NoCard := False;
  if (F.Compression <> 'none') and (F.Compression <> 'xz') then
  begin
    ErrorText := Id + ': неп╕дтримуване стиснення ' + F.Compression + ' (потр╕бно none або xz)';
    Exit;
  end;
  if F.Compression = 'xz' then
    Ext := '.nar.xz'
  else
    Ext := '.nar';
  if not SafeUrl(F.Url, Id, Ext) then
  begin
    ErrorText := Id + ': URL ма╓ бути nar/' + Id + Ext;
    Exit;
  end;
  if F.Compression = 'xz' then
  begin
    { Передача це .xz: зв╕ря╓мо FileHash/FileSize, розпакову╓мо в scratch з межею NarSize,
      дал╕ перев╕ря╓мо вже нестиснений NAR точно так само, як для none. }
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
    ErrorText := Id + ': NAR не зб╕га╓ться з narinfo: ' + Err;
    Exit;
  end;
  { Нестиснений NAR: передача й вм╕ст це той самий файл. }
  if (F.Compression = 'none') and ((F.FileHash <> F.NarHash) or (F.FileSize <> F.NarSize)) then
  begin
    ErrorText := Id + ': FileHash/FileSize не зб╕гаються з NarHash/NarSize при Compression: none';
    Exit;
  end;
  P.NarSha256 := Hex;
  P.NarSize := Size;
  if (Length(Id) < 9) or (Copy(Id, Length(Id) - 7, 8) <> '-' + Copy(Hex, 1, 7)) then
  begin
    ErrorText := Id + ': 7 hex ID не зб╕гаються з початком SHA-256 NAR';
    Exit;
  end;
  P.Stem := Copy(Id, 1, Length(Id) - 8);
  Nix := NarInfoHashNixBase32(Hex);
  if Copy(Nix, 1, 32) + '.narinfo' <> InfoName then
  begin
    ErrorText := Id + ': ╕м''я narinfo не в╕дпов╕да╓ хешу NAR';
    Exit;
  end;
  if not CheckReferences(F.References, Id, Manifest, Err) then
  begin
    ErrorText := Id + ': ' + Err;
    Exit;
  end;

  { Картка: id-верс╕я, апаратний клас ╕ точн╕ залежност╕. Розпаковка ╕де в тимчасову теку,
    не в сховище. }
  try
    InspectNarCandidate(P.NarPath, Card, HasCard, Tmp);
  except
    on E: Exception do
    begin
      ErrorText := Id + ': NAR не пройшов ╕нспекц╕ю: ' + E.Message;
      Exit;
    end;
  end;
  if Tmp <> Hex then
  begin
    ErrorText := Id + ': NAR зм╕нився п╕д час перев╕рки';
    Exit;
  end;
  P.NoCard := not HasCard;
  NeedIds := TStringList.Create;
  if P.NoCard then
  begin
    { Без картки пакет не заявля╓ н╕ залежностей, н╕ апаратного класу (v1), н╕ прав: bazar install
      ставить так╕ пакети так само. ╤м'я для встановлення береться з ID, тож потр╕бен stage у scratch. }
    if ScratchDir = '' then
    begin
      FreeAndNil(NeedIds);
      ErrorText := Id + ': пакет без package.card потребу╓ scratch-теки для встановлення';
      Exit;
    end;
    Result := True;
    Exit;
  end;
  if Card.Id + '-' + Card.Version <> P.Stem then
  begin
    FreeAndNil(NeedIds);
    ErrorText := Id + ': ID не зб╕га╓ться з id-version у package.card';
    Exit;
  end;
  if Card.HardwareLevel > CpuLevel then
  begin
    FreeAndNil(NeedIds);
    ErrorText := Id + ': пакет потребу╓ ' + CardHardwareLevelName(Card.HardwareLevel) +
      ', машина ма╓ лише ' + CardHardwareLevelName(CpuLevel);
    Exit;
  end;
  for J := 0 to Card.NeedCount - 1 do
  begin
    if IndexOfId(Manifest, Card.Needs[J]) < 0 then
    begin
      FreeAndNil(NeedIds);
      ErrorText := Id + ': картка потребу╓ ' + Card.Needs[J] + ', якого нема в манифест╕';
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
    ErrorText := 'манифест ма╓ хибну к╕льк╕сть пакет╕в';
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
        Err := 'index.txt вказу╓ на ╕нший narinfo, н╕ж манифест';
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
      ErrorText := Id + ': StorePath narinfo не в╕дпов╕да╓ ID';
      Exit;
    end;
    if (F.Compression <> 'none') and (F.Compression <> 'xz') then
    begin
      ErrorText := Id + ': неп╕дтримуване стиснення ' + F.Compression;
      Exit;
    end;
    if F.Compression = 'xz' then
      Ext := '.nar.xz'
    else
      Ext := '.nar';
    if not SafeUrl(F.Url, Id, Ext) then
    begin
      ErrorText := Id + ': URL ма╓ бути nar/' + Id + Ext;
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
      ErrorText := Id + ': FileHash narinfo не зб╕га╓ться з файлом передач╕';
      Exit;
    end;
    if IntToStr(XSize) <> F.FileSize then
    begin
      ErrorText := Id + ': FileSize narinfo не зб╕га╓ться з розм╕ром файла передач╕';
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
    ErrorText := 'клас машини ма╓ бути 1..4';
    Exit;
  end;
  if (Manifest.PackageCount < 1) or (Manifest.PackageCount > BazarSourceMax) then
  begin
    ErrorText := 'у манифест╕ нема пакет╕в';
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
    ErrorText := 'теки джерела нема або це символ╕чне посилання: ' + Dir;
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
      ErrorText := 'scratch-теки нема або це символ╕чне посилання: ' + ScratchDir;
      Exit;
    end;
    if SamePathOrInside(S, D) or SamePathOrInside(D, S) then
    begin
      ErrorText := 'scratch-тека й тека джерела не можуть лежати одна в одн╕й';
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

    { Порядок розгортання: на кожному кроц╕ перший за манифестом пакет, чи╖ залежност╕ вже стоять. }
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
        ErrorText := 'залежност╕ пакет╕в утворюють цикл';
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
    { Невдача зн╕ма╓ все розпаковане: п╕сля в╕дмови у scratch н╕чого не лиша╓ться. }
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
      RemoveInstalled(Source.Packages[I].Id, Root);
    except
      { Зн╕ма╓мо ск╕льки вдасться; п╕дсумок покаже, чи сховище порожн╓. }
    end;
end;

{ Кладе NAR пакета без картки у <scratch>/stage/<╕м'я-верс╕я>.nar. Тимчасовий NAR переноситься,
  NAR ╕з джерела коп╕ю╓ться: джерело не зм╕ню╓ться. }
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
    ErrorText := 'потр╕бна scratch-тека';
    Exit;
  end;
  Dir := Source.Scratch + 'stage' + PathDelim;
  if IsLink(ExcludeTrailingPathDelimiter(Dir)) then
  begin
    ErrorText := 'scratch/stage це символ╕чне посилання';
    Exit;
  end;
  ForceDirectories(Dir);
  Staged := Dir + Source.Packages[I].Stem + '.nar';
  if IsLink(Staged) or FileExists(Staged) then
  begin
    ErrorText := 'у scratch/stage вже ╓ ' + Staged + ' (два пакети з однаковим ╕м''ям-верс╕╓ю?)';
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
    ErrorText := 'джерело не перев╕рено';
    Exit;
  end;
  if (CpuLevel < 1) or (CpuLevel > 4) then
  begin
    ErrorText := 'клас машини ма╓ бути 1..4';
    Exit;
  end;
  if Root = '' then
  begin
    ErrorText := 'сховище не задане';
    Exit;
  end;
  if SamePathOrInside(Root, Source.Dir) then
  begin
    ErrorText := 'сховище не може лежати в тец╕ джерела';
    Exit;
  end;
  if RequireSignature and (TrustedKeysDir = '') then
  begin
    ErrorText := 'потр╕бен п╕дпис, але тека дов╕рених ключ╕в не задана';
    Exit;
  end;
  { Розгорта╓мо лише в порожн╓ сховище: так в╕дкат зн╕ма╓ р╕вно те, що поставили ми. }
  if DirectoryExists(Root) then
  begin
    if not BazarManagerList(Root, Items, Truncated, Err) then
    begin
      ErrorText := 'не вдалося перел╕чити сховище: ' + Err;
      Exit;
    end;
    if Truncated or (Length(Items) <> 0) then
    begin
      ErrorText := 'сховище не порожн╓: розгортання з джерела лише в порожн╓';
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
      { Без картки ╕м'я пакета береться з ╕мен╕ файла: кладемо NAR у scratch/stage як <╕м'я-верс╕я>.nar. }
      if not StageNar(Source, I, Staged, Err) then
      begin
        ErrorText := Source.Packages[I].Id + ': ' + Err;
        Rollback(Source, I, Root);
        ErrorText := ErrorText + '; в╕дкат: знято пакет╕в ' + IntToStr(I);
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
        ErrorText := Source.Packages[I].Id + ': пакет уже був у сховищ╕ або став п╕д ╕ншим ID';
      Rollback(Source, I + 1, Root);
      ErrorText := ErrorText + '; в╕дкат: знято пакет╕в ' + IntToStr(I + 1);
      Exit;
    end;
  end;

  { Постумова: у сховищ╕ р╕вно манифест. }
  if (not BazarManagerList(Root, Items, Truncated, Err)) or Truncated or
    (Length(Items) <> Source.Count) then
  begin
    Rollback(Source, Source.Count, Root);
    ErrorText := 'п╕сля розгортання сховище не зб╕га╓ться з манифестом; в╕дкат виконано';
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
      ErrorText := 'п╕сля розгортання нема пакета ' + Source.Packages[I].Id + '; в╕дкат виконано';
      Exit;
    end;
  end;
  Installed := Source.Count;
  Result := True;
end;

end.
