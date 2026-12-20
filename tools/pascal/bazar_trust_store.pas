{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{
  Локальний receipt про перев╕рений п╕дпис пакета.

  Receipt живе поза NAR, тому не зм╕ню╓ його вм╕ст ╕ хеш. В╕н прив'язаний
  до повного SHA-256 встановленого дерева та в╕дбитка дов╕реного *.pub.
  Каталоги й файли не можуть бути доступн╕ на запис груп╕/╕ншим користувачам.
}
{$mode objfpc}{$H+}{$Q-}{$R-}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
unit bazar_trust_store;

interface

{ Безпечне ╕м'я дов╕реного ключа (basename без суф╕кса .pub). }
function PackageTrustSignerNameValid(const Name: string): Boolean;

{ Запису╓ provenance лише в окреме локальне сховище, не вм╕ст пакета. }
function WritePackageTrustReceipt(const BazarRoot, PackageId, NarSha256,
  SignerKeyName, SignerKeySha256: string; out ErrorText: string): Boolean;

{ Чита╓ receipt лише якщо ID та поточний повний хеш пакета зб╕гаються.
  В╕дсутн╕й receipt: False з порожн╕м ErrorText; пошкоджений/небезпечний - з поясненням. }
function ReadPackageTrustReceipt(const BazarRoot, PackageId, NarSha256: string;
  out SignerKeyName, SignerKeySha256, ErrorText: string): Boolean;

{ Хешу╓ встановлений каталог як канон╕чний NAR та чита╓ лише його в╕дпов╕дний receipt. }
function ReadPackageTrustReceiptForDir(const BazarRoot, PackageId, PackageDir: string;
  out SignerKeyName, SignerKeySha256, ErrorText: string): Boolean;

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
  I: Integer;
begin
  Result := (S <> '') and (Length(S) <= 128) and (S <> '.') and (S <> '..');
  if not Result then
    Exit;
  for I := 1 to Length(S) do
    if not (S[I] in ['a'..'z', 'A'..'Z', '0'..'9', '.', '_', '+', '-']) then
      Exit(False);
end;

function IsLowerHex64(const S: string): Boolean;
var
  I: Integer;
begin
  Result := Length(S) = 64;
  if not Result then
    Exit;
  for I := 1 to Length(S) do
    if not (S[I] in ['0'..'9', 'a'..'f']) then
      Exit(False);
end;

function PackageTrustSignerNameValid(const Name: string): Boolean;
begin
  Result := IsSafeToken(Name);
end;

function PackageIdValid(const PackageId: string): Boolean;
var
  P, I: Integer;
begin
  Result := IsSafeToken(PackageId);
  if not Result then
    Exit;
  P := LastDelimiter('-', PackageId);
  Result := (P > 1) and (Length(PackageId) - P = 7);
  if not Result then
    Exit;
  for I := P + 1 to Length(PackageId) do
    if not (PackageId[I] in ['0'..'9', 'a'..'f']) then
      Exit(False);
end;

function PackageIdMatchesHash(const PackageId, NarSha256: string): Boolean;
begin
  Result := PackageIdValid(PackageId) and IsLowerHex64(NarSha256) and
    (Copy(PackageId, Length(PackageId) - 6, 7) = Copy(NarSha256, 1, 7));
end;

{$IFDEF UNIX}
function SafeDirectory(const Path: string; ExpectedOwner: QWord;
  CheckOwner: Boolean; out ActualOwner: QWord; out ErrorText: string): Boolean;
var
  St: Stat;
begin
  Result := False;
  ActualOwner := 0;
  if fpLStat(PChar(Path), St) <> 0 then
  begin
    ErrorText := 'каталог trust store в╕дсутн╕й або недоступний: ' + Path;
    Exit;
  end;
  if not fpS_ISDIR(St.st_mode) then
  begin
    ErrorText := 'каталог trust store не ╓ звичайною текою: ' + Path;
    Exit;
  end;
  if (St.st_mode and &022) <> 0 then
  begin
    ErrorText := 'каталог trust store доступний на запис груп╕ або ╕ншим: ' + Path;
    Exit;
  end;
  ActualOwner := QWord(St.st_uid);
  if CheckOwner and (ActualOwner <> ExpectedOwner) then
  begin
    ErrorText := 'власник каталогу trust store не зб╕га╓ться з власником Bazar root: ' + Path;
    Exit;
  end;
  Result := True;
end;

function ReadReceiptFileNoFollow(const Path: string; ExpectedOwner: QWord;
  out Text, ErrorText: string): Boolean;
var
  FD: LongInt;
  St: Stat;
  ReceiptSize: QWord;
  Offset: Integer;
  ReadCount: TSSize;
begin
  Result := False;
  Text := '';
  ErrorText := '';
  FD := fpOpen(PChar(Path), O_RDONLY or O_NOFOLLOW or O_NONBLOCK);
  if FD < 0 then
  begin
    if fpGetErrno <> ESysENOENT then
      ErrorText := 'не вдалося безпечно в╕дкрити trust receipt: ' + Path;
    Exit;
  end;
  try
    if fpFStat(FD, St) <> 0 then
    begin
      ErrorText := 'не вдалося перев╕рити в╕дкритий trust receipt: ' + Path;
      Exit;
    end;
    if not fpS_ISREG(St.st_mode) then
    begin
      ErrorText := 'receipt не ╓ звичайним файлом (symlink/FIFO/device в╕дхилено): ' + Path;
      Exit;
    end;
    if QWord(St.st_uid) <> ExpectedOwner then
    begin
      ErrorText := 'власник receipt не зб╕га╓ться з власником trust store: ' + Path;
      Exit;
    end;
    if (St.st_mode and &022) <> 0 then
    begin
      ErrorText := 'receipt доступний на запис груп╕ або ╕ншим: ' + Path;
      Exit;
    end;
    if St.st_size < 0 then
    begin
      ErrorText := 'нед╕йсний розм╕р receipt: ' + Path;
      Exit;
    end;
    ReceiptSize := QWord(St.st_size);
    if ReceiptSize > MaxReceiptBytes then
    begin
      ErrorText := 'receipt завеликий (понад 4 KiB): ' + Path;
      Exit;
    end;

    SetLength(Text, Integer(ReceiptSize));
    Offset := 0;
    while QWord(Offset) < ReceiptSize do
    begin
      ReadCount := fpRead(FD, Text[Offset + 1], TSize(ReceiptSize - QWord(Offset)));
      if ReadCount < 0 then
      begin
        ErrorText := 'помилка читання trust receipt: ' + Path;
        Text := '';
        Exit;
      end;
      if ReadCount = 0 then
      begin
        ErrorText := 'receipt зм╕нився п╕д час читання: ' + Path;
        Text := '';
        Exit;
      end;
      Inc(Offset, ReadCount);
    end;
    Result := True;
  finally
    fpClose(FD);
  end;
end;


{$ENDIF}

function ResolveTrustDir(const BazarRoot: string; CreateMissing: Boolean;
  out TrustDir: string; out TrustOwner: QWord; out ErrorText: string): Boolean;
var
  RootPath, MetaPath: string;
  RootOwner, MetaOwner: QWord;
begin
  Result := False;
  TrustDir := '';
  TrustOwner := 0;
  ErrorText := '';
  if Trim(BazarRoot) = '' then
  begin
    ErrorText := 'порожн╕й Bazar root для trust store';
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
    ErrorText := 'Bazar root не ╕сну╓: ' + RootPath;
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
      ErrorText := 'не вдалося створити каталог дов╕ри пакет╕в: ' + TrustDir;
      TrustDir := '';
      Exit;
    end;
{$IFDEF UNIX}
    if fpChmod(PChar(TrustDir), &755) <> 0 then
    begin
      ErrorText := 'не вдалося встановити права каталогу дов╕ри пакет╕в: ' + TrustDir;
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
  Result := True;
end;

function NextLine(var Text: string; out Line: string): Boolean;
var
  P: Integer;
begin
  Result := False;
  Line := '';
  P := Pos(#10, Text);
  if P = 0 then
    Exit;
  Line := Copy(Text, 1, P - 1);
  Delete(Text, 1, P);
  if Pos(#13, Line) <> 0 then
    Exit;
  Result := True;
end;

function WritePackageTrustReceipt(const BazarRoot, PackageId, NarSha256,
  SignerKeyName, SignerKeySha256: string; out ErrorText: string): Boolean;
var
  TrustDir, ReceiptPath, TempPath, ReceiptText: string;
  TrustOwner: QWord;
  I, Offset, Written: Integer;
  FD: LongInt;
  S: TFileStream;
{$IFDEF UNIX}
  St: Stat;
{$ENDIF}
begin
  Result := False;
  ErrorText := '';
  if not PackageIdValid(PackageId) then
  begin
    ErrorText := 'нед╕йсний ID пакета для trust receipt';
    Exit;
  end;
  if not IsLowerHex64(NarSha256) then
  begin
    ErrorText := 'Nar SHA-256 для trust receipt ма╓ бути 64 lowercase hex';
    Exit;
  end;
  if not PackageIdMatchesHash(PackageId, NarSha256) then
  begin
    ErrorText := 'короткий хеш ID пакета не в╕дпов╕да╓ повному Nar SHA-256';
    Exit;
  end;
  if not PackageTrustSignerNameValid(SignerKeyName) then
  begin
    ErrorText := 'нед╕йсне ╕м''я дов╕реного ключа для trust receipt';
    Exit;
  end;
  if not IsLowerHex64(SignerKeySha256) then
  begin
    ErrorText := 'SHA-256 дов╕реного ключа ма╓ бути 64 lowercase hex';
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
      ErrorText := 'наявний trust receipt ма╓ небезпечний тип або права: ' + ReceiptPath;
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
  try
    Offset := 0;
    while Offset < Length(ReceiptText) do
    begin
      Written := fpWrite(FD, @ReceiptText[Offset + 1], Length(ReceiptText) - Offset);
      if Written <= 0 then
        raise Exception.Create('помилка запису trust receipt');
      Inc(Offset, Written);
    end;
    if fpFsync(FD) <> 0 then
      raise Exception.Create('не вдалося синхрон╕зувати trust receipt');
    if fpClose(FD) <> 0 then
      raise Exception.Create('не вдалося закрити trust receipt');
    FD := -1;
    if not RenameFile(TempPath, ReceiptPath) then
      raise Exception.Create('не вдалося атомарно опубл╕кувати trust receipt');
    Result := True;
  except
    on E: Exception do
      ErrorText := E.Message;
  end;
  if FD >= 0 then
    fpClose(FD);
  if not Result then
    DeleteFile(TempPath);
{$ELSE}
  TempPath := ReceiptPath + '.tmp-' + IntToStr(GetProcessID);
  try
    S := TFileStream.Create(TempPath, fmCreate);
    try
      if ReceiptText <> '' then
        S.WriteBuffer(ReceiptText[1], Length(ReceiptText));
    finally
      S.Free;
    end;
    if FileExists(ReceiptPath) then
      DeleteFile(ReceiptPath);
    if not RenameFile(TempPath, ReceiptPath) then
      raise Exception.Create('не вдалося опубл╕кувати trust receipt');
    Result := True;
  except
    on E: Exception do
      ErrorText := E.Message;
  end;
  if not Result then
    DeleteFile(TempPath);
{$ENDIF}
  if not Result and (ErrorText = '') then
    ErrorText := 'не вдалося записати trust receipt';
end;

function ReadPackageTrustReceipt(const BazarRoot, PackageId, NarSha256: string;
  out SignerKeyName, SignerKeySha256, ErrorText: string): Boolean;
var
  TrustDir, ReceiptPath, Text, Line, Rest: string;
  TrustOwner: QWord;
{$IFNDEF UNIX}
  ReceiptSize: QWord;
  F: TFileStream;
{$ENDIF}
begin
  Result := False;
  SignerKeyName := '';
  SignerKeySha256 := '';
  ErrorText := '';
  if not PackageIdValid(PackageId) then
  begin
    ErrorText := 'нед╕йсний ID пакета для читання trust receipt';
    Exit;
  end;
  if not IsLowerHex64(NarSha256) then
  begin
    ErrorText := 'поточний Nar SHA-256 пакета нед╕йсний';
    Exit;
  end;
  if not PackageIdMatchesHash(PackageId, NarSha256) then
  begin
    ErrorText := 'короткий хеш ID пакета не в╕дпов╕да╓ повному Nar SHA-256';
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
  try
    F := TFileStream.Create(ReceiptPath, fmOpenRead or fmShareDenyWrite);
    try
      if F.Size < 0 then
      begin
        ErrorText := 'нед╕йсний розм╕р receipt';
        Exit;
      end;
      ReceiptSize := QWord(F.Size);
      if ReceiptSize > MaxReceiptBytes then
      begin
        ErrorText := 'receipt завеликий (понад 4 KiB)';
        Exit;
      end;
      SetLength(Text, Integer(ReceiptSize));
      if ReceiptSize > 0 then
        F.ReadBuffer(Text[1], ReceiptSize);
    finally
      F.Free;
    end;
  except
    on E: Exception do
    begin
      ErrorText := 'не вдалося прочитати trust receipt: ' + E.Message;
      Exit;
    end;
  end;
{$ENDIF}

  Rest := Text;
  if not NextLine(Rest, Line) or (Line <> TrustMagic) then
  begin
    ErrorText := 'нев╕дома верс╕я trust receipt';
    Exit;
  end;
  if not NextLine(Rest, Line) or (Line <> 'Package-Id: ' + PackageId) then
  begin
    ErrorText := 'trust receipt ма╓ ╕нший package ID';
    Exit;
  end;
  if not NextLine(Rest, Line) or (Line <> 'Nar-SHA256: ' + NarSha256) then
  begin
    ErrorText := 'вм╕ст пакета зм╕нився п╕сля перев╕рки п╕дпису';
    Exit;
  end;
  if not NextLine(Rest, Line) or (Copy(Line, 1, 12) <> 'Signer-Key: ') then
  begin
    ErrorText := 'у trust receipt нема╓ ╕мен╕ п╕дписанта';
    Exit;
  end;
  SignerKeyName := Copy(Line, 13, MaxInt);
  if not PackageTrustSignerNameValid(SignerKeyName) then
  begin
    SignerKeyName := '';
    ErrorText := 'нед╕йсне ╕м''я ключа у trust receipt';
    Exit;
  end;
  if not NextLine(Rest, Line) or (Copy(Line, 1, 19) <> 'Signer-Key-SHA256: ') then
  begin
    SignerKeyName := '';
    ErrorText := 'у trust receipt нема╓ в╕дбитка ключа';
    Exit;
  end;
  SignerKeySha256 := Copy(Line, 20, MaxInt);
  if not IsLowerHex64(SignerKeySha256) or (Rest <> '') then
  begin
    SignerKeyName := '';
    SignerKeySha256 := '';
    ErrorText := 'пошкоджений в╕дбиток або зайв╕ дан╕ у trust receipt';
    Exit;
  end;
  Result := True;
end;

function ReadPackageTrustReceiptForDir(const BazarRoot, PackageId, PackageDir: string;
  out SignerKeyName, SignerKeySha256, ErrorText: string): Boolean;
var
  ActualHash: string;
begin
  Result := False;
  SignerKeyName := '';
  SignerKeySha256 := '';
  ErrorText := '';
  if (Trim(PackageDir) = '') or IsLink(PackageDir) or not DirectoryExists(PackageDir) then
  begin
    ErrorText := 'встановлений пакет не ╓ звичайним каталогом';
    Exit;
  end;
  try
    ActualHash := NarHash(PackageDir);
  except
    on E: Exception do
    begin
      ErrorText := 'не вдалося обчислити NAR-хеш пакета: ' + E.Message;
      Exit;
    end;
  end;
  Result := ReadPackageTrustReceipt(BazarRoot, PackageId, ActualHash,
    SignerKeyName, SignerKeySha256, ErrorText);
end;

end.
