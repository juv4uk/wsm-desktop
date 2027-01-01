{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Локальний receipt про перевірений підпис пакета.

  Receipt живе поза NAR, тому не змінює його вміст і хеш. Він прив'язаний
  до повного SHA-256 встановленого дерева та відбитка довіреного *.pub.
  Каталоги й файли не можуть бути доступні на запис групі/іншим користувачам.
}
{$mode fpc}{$H+}{$Q-}{$R-}{$CODEPAGE UTF8}
unit bazar_trust_store;

interface

{ Безпечне ім'я довіреного ключа (basename без суфікса .pub). }
function PackageTrustSignerNameValid(const Name: string): Boolean;

{ Записує provenance лише в окреме локальне сховище, не вміст пакета. }
function WritePackageTrustReceipt(const BazarRoot, PackageId, NarSha256,
  SignerKeyName, SignerKeySha256: string; var ErrorText: string): Boolean;

{ Читає receipt лише якщо ID та поточний повний хеш пакета збігаються.
  Відсутній receipt: False з порожнім ErrorText; пошкоджений/небезпечний - з поясненням. }
function ReadPackageTrustReceipt(const BazarRoot, PackageId, NarSha256: string;
  var SignerKeyName, SignerKeySha256, ErrorText: string): Boolean;

{ Хешує встановлений каталог як канонічний NAR та читає лише його відповідний receipt. }
function ReadPackageTrustReceiptForDir(const BazarRoot, PackageId, PackageDir: string;
  var SignerKeyName, SignerKeySha256, ErrorText: string): Boolean;

implementation

uses
  SysUtils, Classes, bazar_nar
{$IFDEF UNIX}
  , BaseUnix, Unix
{$ENDIF}
  ;

const
  TrustMagic = 'WSM-Bazar-Trust: 1';
  MaxReceiptBytes = 4096;

function IsSafeToken(const S: string): Boolean;
var
  I: LongInt;
begin
  IsSafeToken := (S <> '') and (Length(S) <= 128) and (S <> '.') and (S <> '..');
  if not IsSafeToken then
    Exit;
  for I := 1 to Length(S) do
    if not (S[I] in ['a'..'z', 'A'..'Z', '0'..'9', '.', '_', '+', '-']) then
      Exit(False);
end;

function IsLowerHex64(const S: string): Boolean;
var
  I: LongInt;
begin
  IsLowerHex64 := Length(S) = 64;
  if not IsLowerHex64 then
    Exit;
  for I := 1 to Length(S) do
    if not (S[I] in ['0'..'9', 'a'..'f']) then
      Exit(False);
end;

function PackageTrustSignerNameValid(const Name: string): Boolean;
begin
  PackageTrustSignerNameValid := IsSafeToken(Name);
end;

function PackageIdValid(const PackageId: string): Boolean;
var
  P, I: LongInt;
begin
  PackageIdValid := IsSafeToken(PackageId);
  if not PackageIdValid then
    Exit;
  P := LastDelimiter('-', PackageId);
  PackageIdValid := (P > 1) and (Length(PackageId) - P = 7);
  if not PackageIdValid then
    Exit;
  for I := P + 1 to Length(PackageId) do
    if not (PackageId[I] in ['0'..'9', 'a'..'f']) then
      Exit(False);
end;

function PackageIdMatchesHash(const PackageId, NarSha256: string): Boolean;
begin
  PackageIdMatchesHash := PackageIdValid(PackageId) and IsLowerHex64(NarSha256) and
    (Copy(PackageId, Length(PackageId) - 6, 7) = Copy(NarSha256, 1, 7));
end;

{$IFDEF UNIX}
function SafeDirectory(const Path: string; ExpectedOwner: QWord;
  CheckOwner: Boolean; var ActualOwner: QWord; var ErrorText: string): Boolean;
var
  St: Stat;
begin
  SafeDirectory := False;
  ActualOwner := 0;
  if fpLStat(PChar(Path), St) <> 0 then
  begin
    ErrorText := 'каталог trust store відсутній або недоступний: ' + Path;
    Exit;
  end;
  if not fpS_ISDIR(St.st_mode) then
  begin
    ErrorText := 'каталог trust store не є звичайною текою: ' + Path;
    Exit;
  end;
  if (St.st_mode and &022) <> 0 then
  begin
    ErrorText := 'каталог trust store доступний на запис групі або іншим: ' + Path;
    Exit;
  end;
  ActualOwner := QWord(St.st_uid);
  if CheckOwner and (ActualOwner <> ExpectedOwner) then
  begin
    ErrorText := 'власник каталогу trust store не збігається з власником Bazar root: ' + Path;
    Exit;
  end;
  SafeDirectory := True;
end;

function ReadReceiptFileNoFollow(const Path: string; ExpectedOwner: QWord;
  var Text, ErrorText: string): Boolean;
var
  FD: LongInt;
  St: Stat;
  ReceiptSize: QWord;
  Offset: LongInt;
  ReadCount: TSSize;
begin
  ReadReceiptFileNoFollow := False;
  Text := '';
  ErrorText := '';
  FD := fpOpen(PChar(Path), O_RDONLY or O_NOFOLLOW or O_NONBLOCK);
  if FD < 0 then
  begin
    if fpGetErrno <> ESysENOENT then
      ErrorText := 'не вдалося безпечно відкрити trust receipt: ' + Path;
    Exit;
  end;
  if fpFStat(FD, St) <> 0 then
  begin
    ErrorText := 'не вдалося перевірити відкритий trust receipt: ' + Path;
    fpClose(FD);
    Exit;
  end;
  if not fpS_ISREG(St.st_mode) then
  begin
    ErrorText := 'receipt не є звичайним файлом (symlink/FIFO/device відхилено): ' + Path;
    fpClose(FD);
    Exit;
  end;
  if QWord(St.st_uid) <> ExpectedOwner then
  begin
    ErrorText := 'власник receipt не збігається з власником trust store: ' + Path;
    fpClose(FD);
    Exit;
  end;
  if (St.st_mode and &022) <> 0 then
  begin
    ErrorText := 'receipt доступний на запис групі або іншим: ' + Path;
    fpClose(FD);
    Exit;
  end;
  if St.st_size < 0 then
  begin
    ErrorText := 'недійсний розмір receipt: ' + Path;
    fpClose(FD);
    Exit;
  end;
  ReceiptSize := QWord(St.st_size);
  if ReceiptSize > MaxReceiptBytes then
  begin
    ErrorText := 'receipt завеликий (понад 4 KiB): ' + Path;
    fpClose(FD);
    Exit;
  end;

  SetLength(Text, LongInt(ReceiptSize));
  Offset := 0;
  while QWord(Offset) < ReceiptSize do
  begin
    ReadCount := fpRead(FD, Text[Offset + 1], TSize(ReceiptSize - QWord(Offset)));
    if ReadCount < 0 then
    begin
      ErrorText := 'помилка читання trust receipt: ' + Path;
      Text := '';
      fpClose(FD);
      Exit;
    end;
    if ReadCount = 0 then
    begin
      ErrorText := 'receipt змінився під час читання: ' + Path;
      Text := '';
      fpClose(FD);
      Exit;
    end;
    Inc(Offset, ReadCount);
  end;
  ReadReceiptFileNoFollow := True;
  fpClose(FD);
end;


{$ENDIF}

function ResolveTrustDir(const BazarRoot: string; CreateMissing: Boolean;
  var TrustDir: string; var TrustOwner: QWord; var ErrorText: string): Boolean;
var
  RootPath, MetaPath: string;
  RootOwner, MetaOwner: QWord;
begin
  ResolveTrustDir := False;
  TrustDir := '';
  TrustOwner := 0;
  ErrorText := '';
  if Trim(BazarRoot) = '' then
  begin
    ErrorText := 'порожній Bazar root для trust store';
    Exit;
  end;
  RootPath := ExcludeTrailingPathDelimiter(ExpandFileName(BazarRoot));
  if RootPath = '' then
    RootPath := PathDelim;
{$IFDEF UNIX}
  if not SafeDirectory(RootPath, 0, False, RootOwner, ErrorText) then
    Exit;
{$ELSE}
  if not DirectoryExists(RootPath) then
  begin
    ErrorText := 'Bazar root не існує: ' + RootPath;
    Exit;
  end;
  RootOwner := 0;
{$ENDIF}

  MetaPath := IncludeTrailingPathDelimiter(RootPath) + '.bazar';
  if not DirectoryExists(MetaPath) then
  begin
    if not CreateMissing then
      Exit;
    if not CreateDir(MetaPath) then
    begin
      ErrorText := 'не вдалося створити каталог Bazar metadata: ' + MetaPath;
      Exit;
    end;
{$IFDEF UNIX}
    if fpChmod(PChar(MetaPath), &755) <> 0 then
    begin
      ErrorText := 'не вдалося встановити права каталогу Bazar metadata: ' + MetaPath;
      Exit;
    end;
{$ENDIF}
  end;
{$IFDEF UNIX}
  if not SafeDirectory(MetaPath, RootOwner, True, MetaOwner, ErrorText) then
    Exit;
{$ELSE}
  if not DirectoryExists(MetaPath) then
    Exit;
  MetaOwner := RootOwner;
{$ENDIF}

  TrustDir := IncludeTrailingPathDelimiter(MetaPath) + 'trust';
  if not DirectoryExists(TrustDir) then
  begin
    if not CreateMissing then
    begin
      TrustDir := '';
      Exit;
    end;
    if not CreateDir(TrustDir) then
    begin
      ErrorText := 'не вдалося створити каталог довіри пакетів: ' + TrustDir;
      TrustDir := '';
      Exit;
    end;
{$IFDEF UNIX}
    if fpChmod(PChar(TrustDir), &755) <> 0 then
    begin
      ErrorText := 'не вдалося встановити права каталогу довіри пакетів: ' + TrustDir;
      TrustDir := '';
      Exit;
    end;
{$ENDIF}
  end;
{$IFDEF UNIX}
  if not SafeDirectory(TrustDir, MetaOwner, True, TrustOwner, ErrorText) then
  begin
    TrustDir := '';
    Exit;
  end;
{$ELSE}
  if not DirectoryExists(TrustDir) then
  begin
    TrustDir := '';
    Exit;
  end;
  TrustOwner := MetaOwner;
{$ENDIF}
  ResolveTrustDir := True;
end;

function NextLine(var Text: string; var Line: string): Boolean;
var
  P: LongInt;
begin
  NextLine := False;
  Line := '';
  P := Pos(#10, Text);
  if P = 0 then
    Exit;
  Line := Copy(Text, 1, P - 1);
  Delete(Text, 1, P);
  if Pos(#13, Line) <> 0 then
    Exit;
  NextLine := True;
end;

function WritePackageTrustReceipt(const BazarRoot, PackageId, NarSha256,
  SignerKeyName, SignerKeySha256: string; var ErrorText: string): Boolean;
var
  TrustDir, ReceiptPath, TempPath, ReceiptText: string;
  TrustOwner: QWord;
  I, Offset, Written: LongInt;
  FD: LongInt;
{$IFDEF UNIX}
  St: Stat;
{$ELSE}
  S: TFileStream;
{$ENDIF}
begin
  WritePackageTrustReceipt := False;
  ErrorText := '';
  if not PackageIdValid(PackageId) then
  begin
    ErrorText := 'недійсний ID пакета для trust receipt';
    Exit;
  end;
  if not IsLowerHex64(NarSha256) then
  begin
    ErrorText := 'Nar SHA-256 для trust receipt має бути 64 lowercase hex';
    Exit;
  end;
  if not PackageIdMatchesHash(PackageId, NarSha256) then
  begin
    ErrorText := 'короткий хеш ID пакета не відповідає повному Nar SHA-256';
    Exit;
  end;
  if not PackageTrustSignerNameValid(SignerKeyName) then
  begin
    ErrorText := 'недійсне ім''я довіреного ключа для trust receipt';
    Exit;
  end;
  if not IsLowerHex64(SignerKeySha256) then
  begin
    ErrorText := 'SHA-256 довіреного ключа має бути 64 lowercase hex';
    Exit;
  end;
  if not ResolveTrustDir(BazarRoot, True, TrustDir, TrustOwner, ErrorText) then
    Exit;

  ReceiptPath := IncludeTrailingPathDelimiter(TrustDir) + PackageId + '.trust';
{$IFDEF UNIX}
  if fpLStat(PChar(ReceiptPath), St) = 0 then
  begin
    if (not fpS_ISREG(St.st_mode)) or (QWord(St.st_uid) <> TrustOwner) or
       ((St.st_mode and &022) <> 0) then
    begin
      ErrorText := 'наявний trust receipt має небезпечний тип або права: ' + ReceiptPath;
      Exit;
    end;
  end;
{$ENDIF}
  ReceiptText := TrustMagic + #10 +
    'Package-Id: ' + PackageId + #10 +
    'Nar-SHA256: ' + NarSha256 + #10 +
    'Signer-Key: ' + SignerKeyName + #10 +
    'Signer-Key-SHA256: ' + SignerKeySha256 + #10;

{$IFDEF UNIX}
  FD := -1;
  TempPath := '';
  for I := 0 to 31 do
  begin
    TempPath := ReceiptPath + '.tmp-' + IntToStr(GetProcessID) + '-' + IntToStr(I);
    FD := fpOpen(PChar(TempPath), O_WRONLY or O_CREAT or O_EXCL, &644);
    if FD >= 0 then
      Break;
  end;
  if FD < 0 then
  begin
    ErrorText := 'не вдалося створити тимчасовий trust receipt';
    Exit;
  end;
  Offset := 0;
  while (ErrorText = '') and (Offset < Length(ReceiptText)) do
  begin
    Written := fpWrite(FD, @ReceiptText[Offset + 1], Length(ReceiptText) - Offset);
    if Written <= 0 then
      ErrorText := 'помилка запису trust receipt'
    else
      Inc(Offset, Written);
  end;
  if (ErrorText = '') and (fpFsync(FD) <> 0) then
    ErrorText := 'не вдалося синхронізувати trust receipt';
  if ErrorText = '' then
  begin
    if fpClose(FD) <> 0 then
      ErrorText := 'не вдалося закрити trust receipt'
    else
      FD := -1;
  end;
  if (ErrorText = '') and not RenameFile(TempPath, ReceiptPath) then
    ErrorText := 'не вдалося атомарно опублікувати trust receipt';
  if ErrorText = '' then
    WritePackageTrustReceipt := True;
  if FD >= 0 then
    fpClose(FD);
  if not WritePackageTrustReceipt then
    DeleteFile(TempPath);
{$ELSE}
  TempPath := ReceiptPath + '.tmp-' + IntToStr(GetProcessID);
  S := TFileStream.Create(TempPath, fmCreate);
  if ReceiptText <> '' then
    S.WriteBuffer(ReceiptText[1], Length(ReceiptText));
  S.Free;
  if FileExists(ReceiptPath) then
    DeleteFile(ReceiptPath);
  if not RenameFile(TempPath, ReceiptPath) then
    ErrorText := 'не вдалося опублікувати trust receipt'
  else
    WritePackageTrustReceipt := True;
  if not WritePackageTrustReceipt then
    DeleteFile(TempPath);
{$ENDIF}
  if not WritePackageTrustReceipt and (ErrorText = '') then
    ErrorText := 'не вдалося записати trust receipt';
end;

function ReadPackageTrustReceipt(const BazarRoot, PackageId, NarSha256: string;
  var SignerKeyName, SignerKeySha256, ErrorText: string): Boolean;
var
  TrustDir, ReceiptPath, Text, Line, Rest: string;
  TrustOwner: QWord;
{$IFNDEF UNIX}
  ReceiptSize: QWord;
  F: TFileStream;
{$ENDIF}
begin
  ReadPackageTrustReceipt := False;
  SignerKeyName := '';
  SignerKeySha256 := '';
  ErrorText := '';
  if not PackageIdValid(PackageId) then
  begin
    ErrorText := 'недійсний ID пакета для читання trust receipt';
    Exit;
  end;
  if not IsLowerHex64(NarSha256) then
  begin
    ErrorText := 'поточний Nar SHA-256 пакета недійсний';
    Exit;
  end;
  if not PackageIdMatchesHash(PackageId, NarSha256) then
  begin
    ErrorText := 'короткий хеш ID пакета не відповідає повному Nar SHA-256';
    Exit;
  end;
  if not ResolveTrustDir(BazarRoot, False, TrustDir, TrustOwner, ErrorText) then
    Exit;
  ReceiptPath := IncludeTrailingPathDelimiter(TrustDir) + PackageId + '.trust';
{$IFDEF UNIX}
  if not ReadReceiptFileNoFollow(ReceiptPath, TrustOwner, Text, ErrorText) then
    Exit;
{$ELSE}
  if not FileExists(ReceiptPath) then
    Exit;
  F := TFileStream.Create(ReceiptPath, fmOpenRead or fmShareDenyWrite);
  if F.Size < 0 then
  begin
    ErrorText := 'недійсний розмір receipt';
    F.Free;
    Exit;
  end;
  ReceiptSize := QWord(F.Size);
  if ReceiptSize > MaxReceiptBytes then
  begin
    ErrorText := 'receipt завеликий (понад 4 KiB)';
    F.Free;
    Exit;
  end;
  SetLength(Text, LongInt(ReceiptSize));
  if ReceiptSize > 0 then
    F.ReadBuffer(Text[1], ReceiptSize);
  F.Free;
{$ENDIF}

  Rest := Text;
  if not NextLine(Rest, Line) or (Line <> TrustMagic) then
  begin
    ErrorText := 'невідома версія trust receipt';
    Exit;
  end;
  if not NextLine(Rest, Line) or (Line <> 'Package-Id: ' + PackageId) then
  begin
    ErrorText := 'trust receipt має інший package ID';
    Exit;
  end;
  if not NextLine(Rest, Line) or (Line <> 'Nar-SHA256: ' + NarSha256) then
  begin
    ErrorText := 'вміст пакета змінився після перевірки підпису';
    Exit;
  end;
  if not NextLine(Rest, Line) or (Copy(Line, 1, 12) <> 'Signer-Key: ') then
  begin
    ErrorText := 'у trust receipt немає імені підписанта';
    Exit;
  end;
  SignerKeyName := Copy(Line, 13, MaxInt);
  if not PackageTrustSignerNameValid(SignerKeyName) then
  begin
    SignerKeyName := '';
    ErrorText := 'недійсне ім''я ключа у trust receipt';
    Exit;
  end;
  if not NextLine(Rest, Line) or (Copy(Line, 1, 19) <> 'Signer-Key-SHA256: ') then
  begin
    SignerKeyName := '';
    ErrorText := 'у trust receipt немає відбитка ключа';
    Exit;
  end;
  SignerKeySha256 := Copy(Line, 20, MaxInt);
  if not IsLowerHex64(SignerKeySha256) or (Rest <> '') then
  begin
    SignerKeyName := '';
    SignerKeySha256 := '';
    ErrorText := 'пошкоджений відбиток або зайві дані у trust receipt';
    Exit;
  end;
  ReadPackageTrustReceipt := True;
end;

function ReadPackageTrustReceiptForDir(const BazarRoot, PackageId, PackageDir: string;
  var SignerKeyName, SignerKeySha256, ErrorText: string): Boolean;
var
  ActualHash: string;
begin
  ReadPackageTrustReceiptForDir := False;
  SignerKeyName := '';
  SignerKeySha256 := '';
  ErrorText := '';
  if (Trim(PackageDir) = '') or IsLink(PackageDir) or not DirectoryExists(PackageDir) then
  begin
    ErrorText := 'встановлений пакет не є звичайним каталогом';
    Exit;
  end;
  ActualHash := NarHash(PackageDir, ErrorText);
  if ErrorText <> '' then
  begin
    ErrorText := 'не вдалося обчислити NAR-хеш пакета: ' + ErrorText;
    Exit;
  end;
  ReadPackageTrustReceiptForDir := ReadPackageTrustReceipt(BazarRoot, PackageId, ActualHash,
    SignerKeyName, SignerKeySha256, ErrorText);
end;

end.
