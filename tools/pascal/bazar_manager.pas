{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{
  óÐ¦ÌØÎÉÊ Bazar manager API.
  ¶ÍÐÌÅÍÅÎÔÁÃ¦À ÂÅÚ ËÏÐ¦Ê ÐÅÒÅÎÅÓÅÎÏ Ú bazar.pas; CLI ÔÁ ×¦ËÎÏ Packages
  ËÏÒÉÓÔÕÀÔØÓÑ ÏÄÎÉÍÉ NAR/hash/dependency/signature ÏÐÅÒÁÃ¦ÑÍÉ.
}
unit bazar_manager;

{$mode objfpc}{$H+}

interface

uses
  SysUtils, Classes{$IFDEF UNIX}, BaseUnix{$ENDIF},
  bazar_nar, bazar_sha256, bazar_dependencies, bazar_narinfo,
  bazar_guix_signature, bazar_trust_store, bazar_trust_bridge,
  { vy_card ÌÉÛÁ¤ÔØÓÑ ÚÁÒÁÄÉ ËÁÒÔËÉ (TCard, CardParse); ÇÒÁÍÁÔÉËÕ ID ÐÁËÅÔÁ
    ÍÅÎÅÄÖÅÒ ÂÅÒÅ ÎÁÐÒÑÍÕ Ú vy_package_id. }
  vy_card, vy_package_id;

const
  HashChars = 7;
  MaxPackageMetadataBytes = 1024 * 1024;

type
  TBazarOperationState = (bosFailed, bosChanged, bosUnchanged);

  TBazarInstalledPackage = record
    Id: string;
    { Package text in the internal API is KOI8-U/CP21866. }
    Title: RawByteString;
    Summary: RawByteString;
  end;
  TBazarInstalledPackages = array of TBazarInstalledPackage;

{ ðÕÂÌ¦ÞÎÉÊ ÎÉÚØËÏÒ¦×ÎÅ×ÉÊ API, ÑËÉÊ ×ÉËÏÒÉÓÔÏ×Õ¤ ÞÉÎÎÉÊ CLI self-test. }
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
function BazarKoi8UToUtf8(const Text: RawByteString): UTF8String;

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

function BazarKoi8UToUtf8(const Text: RawByteString): UTF8String;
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
    raise ENar.Create(Purpose + ': ÛÌÑÈ ÎÅ ÚÁÄÁÎÏ');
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
          ' ÎÅ ÍÏÖÅ ÂÕÔÉ ÓÉÍ×ÏÌØÎÉÍ ÐÏÓÉÌÁÎÎÑÍ: ' + CurrentPath);
      if (CurrentPath <> TargetPath) and not DirectoryExists(CurrentPath) then
        raise ENar.Create(Purpose +
          ' ÍÁ¤ ËÏÍÐÏÎÅÎÔ, ÑËÉÊ ÎÅ ¤ ËÁÔÁÌÏÇÏÍ: ' + CurrentPath);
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
    raise ENar.Create('ÎÅ ÚÁÄÁÎÏ ËÏÒ¦ÎØ ÓÈÏ×ÉÝÁ');
  Probe := ExpandFileName(Root);
  Probe := ExcludeTrailingPathDelimiter(Probe);
  if Probe = '' then
    Probe := PathDelim;
  RequireNoSymlinkPathComponents(Probe, 'ËÏÒ¦ÎØ ÓÈÏ×ÉÝÁ');
  if IsLink(Probe) then
    raise ENar.Create('ËÏÒ¦ÎØ ÓÈÏ×ÉÝÁ ÎÅ ÍÏÖÅ ÂÕÔÉ ÓÉÍ×ÏÌØÎÉÍ ÐÏÓÉÌÁÎÎÑÍ');
  if PathExistsNoFollow(Probe) and not DirectoryExists(Probe) then
    raise ENar.Create('ËÏÒ¦ÎØ ÓÈÏ×ÉÝÁ ¦ÓÎÕ¤, ÁÌÅ ÎÅ ¤ ËÁÔÁÌÏÇÏÍ');
  if RequireExisting and not DirectoryExists(Probe) then
    raise ENar.Create('ËÁÔÁÌÏÇ ÓÈÏ×ÉÝÁ ÎÅ ÚÎÁÊÄÅÎÏ: ' + Probe);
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
  { îÅ ÄÕÂÌÀ¤ÍÏ ÇÒÁÍÁÔÉËÕ: ËÁÒÔËÁ, ÍÅÎÅÄÖÅÒ ¦ ÍÁÎ¦ÆÅÓÔ ÍÁÀÔØ ÐÒÉÊÍÁÔÉ Ô¦ ÓÁÍ¦ ID.
    äÖÅÒÅÌÏ ÐÒÁ×ÉÌÁ ÏÄÎÅ - vy_package_id.PackageIdValid. }
  Result := PackageIdValid(Id);
end;

{ áÒÈ¦×É ×¦ÄËÒÉ×Á¤ÍÏ ÌÉÛÅ Ð¦ÓÌÑ lstat-ÐÅÒÅ×¦ÒËÉ: FIFO ÎÅ ÍÁ¤ ÐÒÁ×Á ÚÁ×ÉÓÉÔÉ install/unpack. }
procedure RequireRegularInputFile(const Path, Purpose: string);
begin
  if not IsRegularFile(Path) then
    raise ENar.Create(Purpose + ' ÍÁ¤ ÂÕÔÉ Ú×ÉÞÁÊÎÉÍ ÆÁÊÌÏÍ: ' + Path);
end;

{ ÷ÉÄÁÌÑ¤ ÌÉÛÅ ÔÏÞÎÉÊ ID ÐÁËÅÔÁ Ú ËÏÒÅÎÑ ÓÈÏ×ÉÝÁ; ÎÁÚ×É ÛÌÑÈ¦× ¦Ú ××ÏÄÕ ÎÅ ÐÒÉÊÍÁÀÔØÓÑ. }
procedure RemoveInstalled(const PackageId, Root: string);
var
  StoreRoot, Dest, Dependents, Problem: string;
begin
  StoreRoot := NormalizeBazarRoot(Root, True);
  if not ValidInstallId(PackageId) then
    raise ENar.Create('ÎÅÄÏÐÕÓÔÉÍÉÊ ID ÐÁËÅÔÁ: ÏÞ¦ËÕ¤ÔØÓÑ ¦Í''Ñ-×ÅÒÓ¦Ñ-7hex');
  Dest := StoreRoot + PackageId;
  if IsLink(Dest) then
    raise ENar.Create('×¦ÄÍÏ×ÌÅÎÏ: ÚÁÐÉÓ ÐÁËÅÔÁ ¤ ÓÉÍ×ÏÌØÎÉÍ ÐÏÓÉÌÁÎÎÑÍ');
  if not DirectoryExists(Dest) then
    raise ENar.Create('×ÓÔÁÎÏ×ÌÅÎÉÊ ÐÁËÅÔ ÎÅ ÚÎÁÊÄÅÎÏ: ' + PackageId);
  if not FindInstalledDependents(PackageId, StoreRoot, Dependents, Problem) then
    raise ENar.Create('ÎÅ ×ÄÁÌÏÓÑ ÐÅÒÅ×¦ÒÉÔÉ Ú×ÏÒÏÔÎ¦ ÚÁÌÅÖÎÏÓÔ¦: ' + Problem);
  if Dependents <> '' then
    raise ENar.Create('ÐÁËÅÔ ÐÏÔÒ¦ÂÅÎ ×ÓÔÁÎÏ×ÌÅÎÉÍ ÐÁËÅÔÁÍ: ' + Dependents);
  RemoveTree(Dest);
  if DirectoryExists(Dest) or FileExists(Dest) or IsLink(Dest) then
    raise ENar.Create('ÎÅ ×ÄÁÌÏÓØ ÐÏ×Î¦ÓÔÀ ×ÉÄÁÌÉÔÉ ÐÁËÅÔ: ' + PackageId);
end;

function InstalledNarHash(const Dir: string): string;
begin
  if IsLink(Dir) or not DirectoryExists(Dir) then
    raise ENar.Create('ÛÌÑÈ ×ÓÔÁÎÏ×ÌÅÎÎÑ ÎÅ ¤ Ú×ÉÞÁÊÎÉÍ ËÁÔÁÌÏÇÏÍ ÐÁËÅÔÁ: ' + Dir);
  Result := NarHash(Dir);
end;

{ îÅ ÄÏ×¦ÒÑ¤ÍÏ ËÁÒÔÃ¦ ÐÁËÅÔÁ, ÄÏËÉ ÓÁÍ ËÁÔÁÌÏÇ ÎÅ ÄÏ×¦× ×¦ÄÐÏ×¦ÄÎ¦ÓÔØ Ó×Ï¤ÍÕ ID. }
procedure RequirePackageContentId(const Dir, PackageId: string);
var
  ActualHash: string;
begin
  if not ValidInstallId(PackageId) then
    raise ENar.Create('ÎÅÄÏÐÕÓÔÉÍÉÊ ID ÐÁËÅÔÁ ÄÌÑ ÐÅÒÅ×¦ÒËÉ: ' + PackageId);
  ActualHash := InstalledNarHash(Dir);
  if Copy(ActualHash, 1, HashChars) <>
     Copy(PackageId, Length(PackageId) - HashChars + 1, HashChars) then
    raise ENar.Create('ÈÅÛ ×Í¦ÓÔÕ ÐÁËÅÔÁ ÎÅ ÚÂ¦ÇÁ¤ÔØÓÑ Ú ID ' + PackageId);
end;

{ ðÏÒ¦×ÎÀ¤ ×ÓÔÁÎÏ×ÌÅÎÉÊ ËÁÔÁÌÏÇ ¦Ú ËÏÎËÒÅÔÎÉÍ ÁÒÈ¦×ÏÍ ÚÁ ÐÏ×ÎÉÍ SHA-256.
  áÒÈ¦× ¤ ÅÔÁÌÏÎÏÍ ÌÉÛÅ ÔÏÄ¦, ËÏÌÉ ÊÏÇÏ ÏÔÒÉÍÁÎÏ Ú ÄÏ×¦ÒÅÎÏÇÏ ÄÖÅÒÅÌÁ. }
procedure RequirePackageMatchesArchive(const Dir, ArchiveFile: string);
var
  F: TFileStream;
  PackageId, ArchiveName, ExpectedHash, ActualHash: string;
begin
  if IsLink(Dir) or not DirectoryExists(Dir) then
    raise ENar.Create('ËÁÔÁÌÏÇ ÐÁËÅÔÁ ÎÅ ÚÎÁÊÄÅÎÏ ÁÂÏ ÃÅ ÓÉÍ×ÏÌØÎÅ ÐÏÓÉÌÁÎÎÑ: ' + Dir);
  RequireRegularInputFile(ArchiveFile, 'ÁÒÈ¦× ÄÌÑ ÐÏ×ÎÏ§ ÐÅÒÅ×¦ÒËÉ');

  PackageId := ExtractFileName(ExcludeTrailingPathDelimiter(ExpandFileName(Dir)));
  if not ValidInstallId(PackageId) then
    raise ENar.Create('ÎÅÄÏÐÕÓÔÉÍÉÊ ID ÐÁËÅÔÁ ÄÌÑ ÐÅÒÅ×¦ÒËÉ: ' + PackageId);

  ArchiveName := ExtractFileName(ArchiveFile);
  if (Length(ArchiveName) > 4) and
     (LowerCase(Copy(ArchiveName, Length(ArchiveName) - 3, 4)) = '.nar') then
    Delete(ArchiveName, Length(ArchiveName) - 3, 4);
  if not ValidPackageName(ArchiveName) then
    raise ENar.Create('ÎÅÄÏÐÕÓÔÉÍÅ ¦Í''Ñ ÁÒÈ¦×Õ ÄÌÑ ÐÅÒÅ×¦ÒËÉ: ' + ArchiveName);

  F := TFileStream.Create(ArchiveFile, fmOpenRead or fmShareDenyWrite);
  try
    ExpectedHash := Sha256Stream(F);
  finally
    F.Free;
  end;
  ActualHash := InstalledNarHash(Dir);

  if ActualHash <> ExpectedHash then
    raise ENar.Create('ÐÏ×ÎÉÊ SHA-256 ×ÓÔÁÎÏ×ÌÅÎÏÇÏ ÐÁËÅÔÁ ÎÅ ÚÂ¦ÇÁ¤ÔØÓÑ Ú ÁÒÈ¦×ÏÍ');
  if PackageId <> ArchiveName + '-' + Copy(ExpectedHash, 1, HashChars) then
    raise ENar.Create('ÁÒÈ¦× ÎÅ ×¦ÄÐÏ×¦ÄÁ¤ ¦ÍÅÎ¦ ÔÁ ID ×ÓÔÁÎÏ×ÌÅÎÏÇÏ ÐÁËÅÔÁ: ' + PackageId);
end;

{ òÅÚÅÒ×Õ¤ÍÏ ×ÌÁÓÎÉÊ staging-ËÁÔÁÌÏÇ ÁÔÏÍÁÒÎÉÍ CreateDir.
  î¦ËÏÌÉ ÎÅ ÐÒÉÂÉÒÁ¤ÍÏ ÐÅÒÅÄ ÃÉÍ ËÁÔÁÌÏÇ, ÑËÉÊ Í¦Ç ÎÁÌÅÖÁÔÉ ¦ÎÛÏÍÕ ÐÒÏÃÅÓÕ. }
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
      raise ENar.Create('ÎÅ ×ÄÁÌÏÓØ ÚÁÒÅÚÅÒ×Õ×ÁÔÉ staging-ËÁÔÁÌÏÇ: ' + Candidate);
  end;
  raise ENar.Create('ÎÅ ÚÎÁÊÄÅÎÏ ×¦ÌØÎÏÇÏ staging-ËÁÔÁÌÏÇÕ × ' + Parent);
end;

{ True: ×ÓÔÁÎÏ×ÌÅÎÏ ÝÏÊÎÏ; False: ÕÖÅ ÂÕÌÏ (ÔÁ ÓÁÍÁ ÐÁÐËÁ ÚÁ ÔÉÍ ÓÁÍÉÍ ÈÅÛÅÍ). Dest ÐÏ×ÅÒÔÁ¤ ÛÌÑÈ. }
{ þÉÔÁ¤ ÆÁÊÌ Ã¦ÌËÏÍ; ÐÏÒÏÖÎ¦Ê ÒÑÄÏË ¦ False, ÑËÝÏ ÆÁÊÌÁ ÎÅÍÁ. }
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
    raise ENar.Create('ÍÅÔÁÄÁÎ¦ ÐÁËÅÔÁ ÍÁÀÔØ ÂÕÔÉ Ú×ÉÞÁÊÎÉÍ ÆÁÊÌÏÍ: ' + Path);
{$ELSE}
  if IsLink(Path) or DirectoryExists(Path) then
    raise ENar.Create('ÍÅÔÁÄÁÎ¦ ÐÁËÅÔÁ ÍÁÀÔØ ÂÕÔÉ Ú×ÉÞÁÊÎÉÍ ÆÁÊÌÏÍ: ' + Path);
  if not FileExists(Path) then
    Exit(False);
{$ENDIF}
  Result := True;
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  try
    if F.Size > MaxPackageMetadataBytes then
      raise ENar.Create('ÆÁÊÌ ÍÅÔÁÄÁÎÉÈ ÐÁËÅÔÁ ÚÁ×ÅÌÉËÉÊ (ÐÏÎÁÄ 1 MiB): ' + Path);
    SetLength(Text, F.Size);
    if F.Size > 0 then
      F.ReadBuffer(Text[1], F.Size);
  finally
    F.Free;
  end;
end;

{ ðÅÒÅ×¦ÒÑ¤ ËÁÒÔËÕ ÐÁËÅÔÁ ÐÒÁ×ÉÌÁÍÉ ÓÉÓÔÅÍÉ (vy_card). ðÁËÅÔ ÂÅÚ ËÁÒÔËÉ ÃÅ ÐÁËÅÔ ÂÅÚ ÚÎÁÞËÁ Ê ×¦ËÏÎ
  (ÎÁÐÒÉËÌÁÄ, ÓÉÓÔÅÍÎÉÊ NAR Ú Guix): ÎÅ ÐÏÍÉÌËÁ. ëÁÒÔËÁ, ÝÏ ¤, ÍÕÓÉÔØ ÂÕÔÉ ÐÒÁ×ÉÌØÎÏÀ ÒÁÚÏÍ Ú¦ ÚÎÁÞËÏÍ.
  True: ËÁÒÔËÁ ¤ Ê Ä¦ÊÓÎÁ; False: ËÁÒÔËÉ ÎÅÍÁ. îÅÄ¦ÊÓÎÁ ËÁÒÔËÁ ÃÅ ENar. }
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
  { package.card is an external UTF-8 format; mark its bytes at the boundary. }
  SetCodePage(Text, 65001, False);
  if not CardParse(Text, Card, Err) then
    raise ENar.Create('package.card: ' + Err);
  if not ReadWhole(IncludeTrailingPathDelimiter(Dir) + Card.Icon, Text) then
    raise ENar.Create('package.card: ÎÅÍÁ¤ ÆÁÊÌÁ ÚÎÁÞËÁ ' + Card.Icon);
  if not CardIconParse(Text, Icon, Err) then
    raise ENar.Create(Card.Icon + ': ' + Err);
  if Card.Run <> '' then
  begin
    if not IsRegularFile(IncludeTrailingPathDelimiter(Dir) + Card.Run) then
      raise ENar.Create('package.card: ÐÒÏÇÒÁÍÁ ÍÁ¤ ÂÕÔÉ Ú×ÉÞÁÊÎÉÍ ÆÁÊÌÏÍ ÐÁËÅÔÁ: ' + Card.Run);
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
    raise ENar.Create('ÎÅ ×ÄÁÌÏÓÑ ÐÅÒÅ×¦ÒÉÔÉ ÚÁÌÅÖÎÏÓÔ¦: ' + Problem);
  if Cycle <> '' then
    raise ENar.Create('ÃÉËÌ¦ÞÎ¦ ÚÁÌÅÖÎÏÓÔ¦: ' + Cycle);
  if Missing <> '' then
    raise ENar.Create('ÎÅ ×ÓÔÁÎÏ×ÌÅÎÏ ÚÁÌÅÖÎÏÓÔ¦: ' + Missing);
end;

{ ¶ÎÓÐÅËÔÕ¤ÍÏ ÁÒÈ¦× ÄÏ ×ÉÂÏÒÕ: NAR ÍÕÓÉÔØ ×¦ÄÔ×ÏÒÀ×ÁÔÉÓÑ ÂÁÊÔ-Õ-ÂÁÊÔ, Á ËÁÒÔËÁ - ÂÕÔÉ ×ÁÌ¦ÄÎÏÀ. }
procedure InspectNarCandidate(const NarFile: string; out Card: TCard;
  out HasCard: Boolean; out ArchiveHash: string);
var
  F: TFileStream;
  Stage, Payload, TreeHash, Heading, Text, Err: string;
begin
  if IsLink(NarFile) or not IsRegularFile(NarFile) then
    raise ENar.Create('×ÁÒ¦ÁÎÔ NAR ÍÁ¤ ÂÕÔÉ Ú×ÉÞÁÊÎÉÍ ÆÁÊÌÏÍ: ' + NarFile);
  F := TFileStream.Create(NarFile, fmOpenRead or fmShareDenyWrite);
  Stage := '';
  try
    ArchiveHash := Sha256Stream(F);
    F.Position := 0;
    Stage := CreateStageDir(GetTempDir, '.bazar-inspect-');
    Payload := IncludeTrailingPathDelimiter(Stage) + 'payload';
    NarUnpack(F, Payload);
    if IsLink(Payload) or not DirectoryExists(Payload) then
      raise ENar.Create('×ÁÒ¦ÁÎÔ NAR ÎÅ Í¦ÓÔÉÔØ Ú×ÉÞÁÊÎÏÇÏ ËÁÔÁÌÏÇÕ');
    TreeHash := InstalledNarHash(Payload);
    if TreeHash <> ArchiveHash then
      raise ENar.Create('×ÁÒ¦ÁÎÔ NAR ÎÅ ÚÂ¦ÇÁ¤ÔØÓÑ Ú ÊÏÇÏ ÒÏÚÐÁËÏ×ÁÎÉÍ ×Í¦ÓÔÏÍ');
    HasCard := CheckCard(Payload, Heading);
    if HasCard then
    begin
      if not ReadWhole(IncludeTrailingPathDelimiter(Payload) + 'package.card', Text) then
        raise ENar.Create('package.card ÚÎÉË Ð¦Ä ÞÁÓ ¦ÎÓÐÅËÃ¦§ NAR');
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

{ ÷ÉÂÉÒÁ¤ ÎÁÊ×ÉÝÉÊ hw, ÎÅ ×ÉÝÉÊ ÚÁ ÍÏÖÌÉ×ÏÓÔ¦ CPU. ò¦×Î¦ ÞÉÓÅÌØÎÏ ÔÏÔÏÖÎ¦ WsmCpuLevel: 1..4. }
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
    Reason := 'Ò¦×ÅÎØ CPU ÍÁ¤ ÂÕÔÉ v1..v4';
    Exit;
  end;
  if IsLink(VariantsDir) or not DirectoryExists(VariantsDir) then
  begin
    Reason := 'ÔÅËÕ ×ÁÒ¦ÁÎÔ¦× ÎÅ ÚÎÁÊÄÅÎÏ ÁÂÏ ÃÅ ÓÉÍ×ÏÌØÎÅ ÐÏÓÉÌÁÎÎÑ: ' + VariantsDir;
    Exit;
  end;
  if not ValidPackageName(PackageStem) then
  begin
    Reason := 'ÎÅÄÏÐÕÓÔÉÍÅ ¦Í''Ñ ÐÁËÅÔÁ: ' + PackageStem;
    Exit;
  end;
  Dir := IncludeTrailingPathDelimiter(ExpandFileName(VariantsDir));
  CandidateCount := 0;
  MinAbove := 0;
  Found := FindFirst(Dir + '*.nar', faAnyFile, SR) = 0;
  if not Found then
  begin
    Reason := 'Õ ÔÅÃ¦ ×ÁÒ¦ÁÎÔ¦× ÎÅÍÁ¤ ÆÁÊÌ¦× *.nar';
    Exit;
  end;
  try
    repeat
      if (SR.Name <> '.') and (SR.Name <> '..') then
      begin
        Path := Dir + SR.Name;
        if IsLink(Path) or not IsRegularFile(Path) then
          raise ENar.Create('×ÁÒ¦ÁÎÔ ÎÅ ¤ Ú×ÉÞÁÊÎÉÍ NAR-ÆÁÊÌÏÍ: ' + Path);
        InspectNarCandidate(Path, Card, HasCard, Hash);
        Inc(CandidateCount);
        if not HasCard then
          raise ENar.Create('×ÁÒ¦ÁÎÔ ÎÅ ÍÁ¤ package.card: ' + Path);
        if Card.Id + '-' + Card.Version <> PackageStem then
          raise ENar.Create('×ÁÒ¦ÁÎÔ ÎÁÌÅÖÉÔØ ¦ÎÛÏÍÕ ÐÁËÅÔÕ: ' +
            Card.Id + '-' + Card.Version + ', ÏÞ¦ËÕ×Á×ÓÑ ' + PackageStem);
        if (Card.HardwareLevel < 1) or (Card.HardwareLevel > 4) then
          raise ENar.Create('×ÁÒ¦ÁÎÔ ÍÁ¤ ÎÅÄÏÐÕÓÔÉÍÉÊ ÁÐÁÒÁÔÎÉÊ ËÌÁÓ');
        { ÷ÉÑ×ÌÑ¤ÍÏ ÎÅÏÄÎÏÚÎÁÞÎ¦ÓÔØ ÄÌÑ ÷ó¶è Ò¦×Î¦×, Á ÎÅ ÌÉÛÅ ÄÌÑ
          ÎÁÊËÒÁÝÏÇÏ ÎÁ ÐÏÔÏÞÎÏÍÕ CPU. òÅÚÕÌØÔÁÔ ÎÅ ÚÁÌÅÖÉÔØ ×¦Ä ÐÏÒÑÄËÕ FindFirst. }
        if SeenLevel[Card.HardwareLevel] then
        begin
          if LevelHashes[Card.HardwareLevel] <> Hash then
            raise ENar.Create('ÎÅÏÄÎÏÚÎÁÞÎ¦ ×ÁÒ¦ÁÎÔÉ ' +
              CardHardwareLevelName(Card.HardwareLevel) + ': Ò¦ÚÎÉÊ ×Í¦ÓÔ ÄÌÑ ÏÄÎÏÇÏ ËÌÁÓÕ');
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
    Reason := 'Õ ÔÅÃ¦ ×ÁÒ¦ÁÎÔ¦× ÎÅÍÁ¤ ÐÒÉÄÁÔÎÉÈ NAR-ÆÁÊÌ¦×';
    Exit;
  end;
  if SelectedFile = '' then
  begin
    if MinAbove > 0 then
      Reason := 'ÄÌÑ ' + PackageStem + ' ÎÅÍÁ¤ ×ÁÒ¦ÁÎÔÁ, ÓÕÍ¦ÓÎÏÇÏ Ú ' +
        CardHardwareLevelName(CpuLevel) + '; ÎÁÊÎÉÖÞÉÊ ÎÁÑ×ÎÉÊ ÐÏÔÒÅÂÕ¤ ' +
        CardHardwareLevelName(MinAbove)
    else
      Reason := 'ÄÌÑ ' + PackageStem + ' ÎÅ ÚÎÁÊÄÅÎÏ ÓÕÍ¦ÓÎÏÇÏ ×ÁÒ¦ÁÎÔÁ';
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
    raise ENar.Create('--cpu-level ÍÁ¤ ÂÕÔÉ v1..v4');
  if (TrustedKeysDir <> '') and (NarInfoPath = '') then
    raise ENar.Create('--trusted-keys ÐÏÔÒÅÂÕ¤ --narinfo ÁÂÏ .narinfo ÐÏÒÕÞ ¦Ú NAR');
  if RequireSignature and ((NarInfoPath = '') or (TrustedKeysDir = '')) then
    raise ENar.Create('--require-signature ÐÏÔÒÅÂÕ¤ narinfo ÔÁ --trusted-keys');

  RequireRegularInputFile(NarFile, 'ÁÒÈ¦× ÐÁËÅÔÁ');
  InspectNarCandidate(NarFile, Card, HasCard, InspectedHash);
  if Card.HardwareLevel > CpuLevel then
    raise ENar.Create('ÐÁËÅÔ ÐÏÔÒÅÂÕ¤ ' + CardHardwareLevelName(Card.HardwareLevel) +
      ', ÍÁÛÉÎÁ ÍÁ¤ ÌÉÛÅ ' + CardHardwareLevelName(CpuLevel));

  if PackageStemOverride <> '' then
    Name := PackageStemOverride
  else
  begin
    Name := ExtractFileName(NarFile);
    if (Length(Name) > 4) and (LowerCase(Copy(Name, Length(Name) - 3, 4)) = '.nar') then
      Name := Copy(Name, 1, Length(Name) - 4);
  end;
  if not ValidPackageName(Name) then
    raise ENar.Create('ÎÅÄÏÐÕÓÔÉÍÅ ¦Í''Ñ ÐÁËÅÔÁ (Ì¦ÔÅÒÉ, ÃÉÆÒÉ, . _ + -): ' + Name);
  if Length(Name) > CardPackageIdMax - HashChars - 1 then
    raise ENar.Create('¦Í''Ñ ÐÁËÅÔÁ ÚÁ×ÅÌÉËÅ: ID ÐÅÒÅ×ÉÝÉÔØ ' +
      IntToStr(CardPackageIdMax) + ' ÓÉÍ×ÏÌÉ');
  { Fill the intended ID before card identity validation. A rejected install
    still reports its exact destination, but never creates or publishes it. }
  Dest := StoreRoot + Name + '-' +
    Copy(InspectedHash, 1, HashChars);
  if HasCard and (Card.Id + '-' + Card.Version <> Name) then
    raise ENar.Create('¦Í''Ñ ÐÁËÅÔÁ ÎÅ ÚÂ¦ÇÁ¤ÔØÓÑ Ú package.card: ÏÞ¦ËÕ¤ÔØÓÑ ' +
      Card.Id + '-' + Card.Version + ', ÏÔÒÉÍÁÎÏ ' + Name);
  if (not HasCard) and (PackageStemOverride <> '') then
    raise ENar.Create('×ÁÒ¦ÁÎÔÎÉÊ NAR ÚÏÂÏ×''ÑÚÁÎÉÊ Í¦ÓÔÉÔÉ package.card');

  F := TFileStream.Create(NarFile, fmOpenRead or fmShareDenyWrite);
  try
    Hash := Sha256Stream(F);
    if Hash <> InspectedHash then
      raise ENar.Create('ÁÒÈ¦× ÚÍ¦ÎÉ×ÓÑ Ð¦ÓÌÑ ¦ÎÓÐÅËÃ¦§; ÐÏ×ÔÏÒ¦ÔØ ×ÉÂ¦Ò ×ÁÒ¦ÁÎÔÁ');
    if NarInfoPath <> '' then
    begin
      if not ReadWhole(NarInfoPath, NarInfoText) then
        raise ENar.Create('narinfo ÎÅ ÚÎÁÊÄÅÎÏ: ' + NarInfoPath);
      if not NarInfoMatches(NarInfoText, Hash, QWord(F.Size), NarInfoError) then
        raise ENar.Create('narinfo ÎÅ Ð¦ÄÔ×ÅÒÄÖÕ¤ ÁÒÈ¦×: ' + NarInfoError);
      if HasSignatureField(RawByteString(NarInfoText)) then
      begin
        if TrustedKeysDir = '' then
          raise ENar.Create('narinfo ÍÁ¤ Signature, ÁÌÅ --trusted-keys ÎÅ ÚÁÄÁÎÏ');
        if not VerifyGuixNarInfoSignatureWithFingerprint(NarInfoText,
          TrustedKeysDir, SignerKeyName, SignerKeyFingerprint, SignatureError) then
          raise ENar.Create('Ð¦ÄÐÉÓ narinfo ÎÅ Ð¦ÄÔ×ÅÒÄÖÅÎÏ: ' + SignatureError);
      end
      else if RequireSignature then
        raise ENar.Create('narinfo ÎÅ Í¦ÓÔÉÔØ ÏÂÏ×''ÑÚËÏ×ÏÇÏ ÐÏÌÑ Signature');
    end;
    Want := LowerCase(WantHash);
    if Want <> '' then
    begin
      if (Length(Want) < HashChars) or (not IsHex(Want)) then
        raise ENar.Create('--hash ÍÁ¤ ÂÕÔÉ ÝÏÎÁÊÍÅÎÛÅ ' + IntToStr(HashChars) + ' hex-Ì¦ÔÅÒ');
      if Copy(Hash, 1, Length(Want)) <> Want then
        raise ENar.Create('ÈÅÛ ÁÒÈ¦×Õ ' + Hash + ' ÎÅ ÚÂ¦ÇÁ¤ÔØÓÑ Ú ÏÞ¦ËÕ×ÁÎÉÍ ' + Want);
    end;
    Dest := StoreRoot + Name + '-' + Copy(Hash, 1, HashChars);
    if IsLink(Dest) or FileExists(Dest) then
      raise ENar.Create('ÛÌÑÈ ×ÓÔÁÎÏ×ÌÅÎÎÑ ÚÁÊÎÑÔÉÊ ÎÅ-ËÁÔÁÌÏÇÏÍ ÐÁËÅÔÁ: ' + Dest);
    if DirectoryExists(Dest) then
    begin
      ExistingHash := InstalledNarHash(Dest);
      if ExistingHash <> Hash then
        raise ENar.Create('ÎÁÑ×ÎÉÊ ÐÁËÅÔ ÍÁ¤ ¦ÎÛÉÊ ×Í¦ÓÔ: ËÏÌ¦Ú¦Ñ ËÏÒÏÔËÏÇÏ ÈÅÛÁ ÁÂÏ ÚÍ¦ÎÅÎ¦ ÆÁÊÌÉ');
      CheckCard(Dest, Heading);
      PackageId := ExtractFileName(ExcludeTrailingPathDelimiter(Dest));
      RequireDependencies(Dest, PackageId, StoreRoot, CpuLevel);
      if SignerKeyName <> '' then
        if not WritePackageTrustReceipt(StoreRoot, PackageId, Hash, SignerKeyName,
          SignerKeyFingerprint, TrustError) then
          raise ENar.Create('ÐÁËÅÔ ÐÅÒÅ×¦ÒÅÎÏ, ÁÌÅ receipt Ð¦ÄÐÉÓÕ ÎÅ ÚÂÅÒÅÖÅÎÏ: ' + TrustError);
      Exit(False);
    end;
    if not ForceDirectories(StoreRoot) then
      raise ENar.Create('ÎÅ ×ÄÁÌÏÓØ ÓÔ×ÏÒÉÔÉ ÓÈÏ×ÉÝÅ ' + Root);
    TmpRoot := CreateStageDir(StoreRoot, '.bazar-stage-');
    Tmp := IncludeTrailingPathDelimiter(TmpRoot) + 'payload';
    F.Position := 0;
    try
      NarUnpack(F, Tmp);
      ExistingHash := InstalledNarHash(Tmp);
      if ExistingHash <> Hash then
        raise ENar.Create('ÒÏÚÐÁËÏ×ÁÎÅ ÄÅÒÅ×Ï ÎÅ ÚÂ¦ÇÁ¤ÔØÓÑ Ú SHA-256 ×È¦ÄÎÏÇÏ NAR');
      CheckCard(Tmp, Heading);
      RequireDependencies(Tmp, ExtractFileName(ExcludeTrailingPathDelimiter(Dest)), StoreRoot, CpuLevel);
      if not RenameFile(Tmp, Dest) then
      begin
        if IsLink(Dest) or not DirectoryExists(Dest) then
          raise ENar.Create('ÎÅ ×ÄÁÌÏÓØ ÐÏÓÔÁ×ÉÔÉ ÐÁËÅÔ ÎÁ Í¦ÓÃÅ: ' + Dest);
        if InstalledNarHash(Dest) <> Hash then
          raise ENar.Create('ÐÁÒÁÌÅÌØÎÏ ×ÓÔÁÎÏ×ÌÅÎÉÊ ÐÁËÅÔ ÍÁ¤ ¦ÎÛÉÊ ×Í¦ÓÔ: ' + Dest);
        CheckCard(Dest, Heading);
        PackageId := ExtractFileName(ExcludeTrailingPathDelimiter(Dest));
        RequireDependencies(Dest, PackageId, StoreRoot, CpuLevel);
        if SignerKeyName <> '' then
          if not WritePackageTrustReceipt(StoreRoot, PackageId, Hash, SignerKeyName,
            SignerKeyFingerprint, TrustError) then
            raise ENar.Create('ÐÁËÅÔ ÕÖÅ ×ÓÔÁÎÏ×ÌÅÎÏ, ÁÌÅ receipt Ð¦ÄÐÉÓÕ ÎÅ ÚÂÅÒÅÖÅÎÏ: ' + TrustError);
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
      raise ENar.Create('ÐÁËÅÔ ×ÓÔÁÎÏ×ÌÅÎÏ, ÁÌÅ receipt Ð¦ÄÐÉÓÕ ÎÅ ÚÂÅÒÅÖÅÎÏ: ' + TrustError);
  end;
  Result := True;
end;

{ ú×ÏÒÏÔÎÁ ÓÕÍ¦ÓÎ¦ÓÔØ ÌÏËÁÌØÎÉÈ ×ÉËÌÉË¦×: ÂÁÚÏ×ÉÊ ËÌÁÓ v1, ÂÅÚ ÚÍ¦Î Õ ÓÔÁÒÉÈ ÔÅÓÔÁÈ. }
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

{ òÏÚÐÁËÏ×Õ¤ÍÏ × ÐÒÉ×ÁÔÎÉÊ staging-ËÁÔÁÌÏÇ ¦ ÐÕÂÌ¦ËÕ¤ÍÏ ÌÉÛÅ ÐÏ×ÎÅ ÄÅÒÅ×Ï. }
procedure UnpackNarSafely(S: TStream; const DestPath: string);
var
  Dest, Parent, Stage, Payload, ArchiveHash, UnpackedHash: string;
begin
  Dest := ExpandFileName(DestPath);
  if IsLink(Dest) or DirectoryExists(Dest) or FileExists(Dest) then
    raise ENar.Create('ÐÒÉÚÎÁÞÅÎÎÑ ×ÖÅ ¦ÓÎÕ¤, ÎÅ ÐÅÒÅÚÁÐÉÓÕÀ: ' + Dest);
  Parent := ExtractFileDir(Dest);
  if Parent = '' then
    Parent := GetCurrentDir;
  if not ForceDirectories(Parent) then
    raise ENar.Create('ÎÅ ×ÄÁÌÏÓØ ÓÔ×ÏÒÉÔÉ ÂÁÔØË¦×ÓØËÉÊ ËÁÔÁÌÏÇ: ' + Parent);
  Stage := CreateStageDir(Parent, '.bazar-unpack-');
  Payload := IncludeTrailingPathDelimiter(Stage) + 'payload';
  try
    S.Position := 0;
    ArchiveHash := Sha256Stream(S);
    S.Position := 0;
    NarUnpack(S, Payload);
    if IsLink(Payload) or not DirectoryExists(Payload) then
      raise ENar.Create('ÁÒÈ¦× ÎÅ Í¦ÓÔÉÔØ Ú×ÉÞÁÊÎÏÇÏ ËÁÔÁÌÏÇÕ ×ÅÒÈÎØÏÇÏ Ò¦×ÎÑ');
    UnpackedHash := InstalledNarHash(Payload);
    if UnpackedHash <> ArchiveHash then
      raise ENar.Create('ÒÏÚÐÁËÏ×ÁÎÅ ÄÅÒÅ×Ï ÎÅ ÚÂ¦ÇÁ¤ÔØÓÑ Ú SHA-256 ×È¦ÄÎÏÇÏ NAR');
    if IsLink(Dest) or DirectoryExists(Dest) or FileExists(Dest) then
      raise ENar.Create('ÐÒÉÚÎÁÞÅÎÎÑ Ú''Ñ×ÉÌÏÓØ Ð¦Ä ÞÁÓ ÒÏÚÐÁËÕ×ÁÎÎÑ: ' + Dest);
    if not RenameFile(Payload, Dest) then
      raise ENar.Create('ÎÅ ×ÄÁÌÏÓØ ÏÐÕÂÌ¦ËÕ×ÁÔÉ ÒÏÚÐÁËÏ×ÁÎÉÊ ËÁÔÁÌÏÇ: ' + Dest);
  finally
    { Payload Ð¦ÓÌÑ ÕÓÐ¦ÈÕ ×ÖÅ ÐÅÒÅÊÍÅÎÏ×ÁÎÏ; Ð¦ÓÌÑ ÐÏÍÉÌËÉ ÔÕÔ ÌÉÛÁ¤ÔØÓÑ
      ÌÉÛÅ ÎÁÛ ÐÒÉ×ÁÔÎÉÊ stage, ÑËÉÊ ÂÅÚÐÅÞÎÏ ÐÒÉÂÒÁÔÉ. }
    RemoveTree(Stage);
  end;
end;

{ óÔ×ÏÒÀ¤ ÁÒÈ¦× ÏËÒÅÍÏ Ê ÐÕÂÌ¦ËÕ¤ ÊÏÇÏ ÌÉÛÅ Ð¦ÓÌÑ ÐÏ×ÎÏÇÏ ÚÁÐÉÓÕ. }
procedure PackNarSafely(const SourceDir, ArchivePath: string);
var
  Dest, Parent, Stage, Payload: string;
  F: TFileStream;
begin
  if IsLink(SourceDir) or not DirectoryExists(SourceDir) then
    raise ENar.Create('ÄÖÅÒÅÌÏ ÐÁËÕ×ÁÎÎÑ ÍÁ¤ ÂÕÔÉ Ú×ÉÞÁÊÎÉÍ ËÁÔÁÌÏÇÏÍ: ' + SourceDir);
  Dest := ExpandFileName(ArchivePath);
  if IsLink(Dest) or FileExists(Dest) or DirectoryExists(Dest) then
    raise ENar.Create('ÁÒÈ¦× ÕÖÅ ¦ÓÎÕ¤, ÎÅ ÐÅÒÅÚÁÐÉÓÕÀ: ' + Dest);
  Parent := ExtractFileDir(Dest);
  if Parent = '' then
    Parent := GetCurrentDir;
  if not ForceDirectories(Parent) then
    raise ENar.Create('ÎÅ ×ÄÁÌÏÓØ ÓÔ×ÏÒÉÔÉ ÂÁÔØË¦×ÓØËÉÊ ËÁÔÁÌÏÇ: ' + Parent);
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
      raise ENar.Create('ÐÒÉÚÎÁÞÅÎÎÑ Ú''Ñ×ÉÌÏÓØ Ð¦Ä ÞÁÓ ÐÁËÕ×ÁÎÎÑ: ' + Dest);
    if not RenameFile(Payload, Dest) then
      raise ENar.Create('ÎÅ ×ÄÁÌÏÓØ ÏÐÕÂÌ¦ËÕ×ÁÔÉ ÁÒÈ¦×: ' + Dest);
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
        WriteLn(L[I], ' - Ð¦ÄÐÉÓÁ×: ', SignerKeyName,
          ' (SHA-256 ËÌÀÞÁ ', SignerKeyFingerprint, ')')
      else if TrustError <> '' then
        WriteLn(L[I], ' - Ð¦ÄÐÉÓ ÎÅ Ð¦ÄÔ×ÅÒÄÖÅÎÏ: ', TrustError)
      else
        WriteLn(L[I], ' - Ð¦ÄÐÉÓ ÎÅ ÚÁÆ¦ËÓÏ×ÁÎÏ');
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
            { ëÁÔÁÌÏÇ ¤ ÐÁËÅÔÏÍ ÌÉÛÅ ÔÏÄ¦, ËÏÌÉ ÊÏÇÏ ¦Í'Ñ ×¦ÄÐÏ×¦ÄÁ¤ ÓÐ¦ÌØÎ¦Ê ÇÒÁÍÁÔÉÃ¦ ID. }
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
              raise ENar.Create('Package title is not representable in KOI8-U');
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
              $043F, $043E, $043C, $0438, $043B, $043A, $0430]);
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
      raise ENar.Create('ÎÅÄ¦ÊÓÎÉÊ ID ÐÁËÅÔÁ ÄÌÑ ÞÉÔÁÎÎÑ trust receipt');
    PackagePath := StoreRoot + PackageId;
    if IsLink(PackagePath) or not DirectoryExists(PackagePath) then
      raise ENar.Create('×ÓÔÁÎÏ×ÌÅÎÉÊ ÐÁËÅÔ ÎÅ ÚÎÁÊÄÅÎÏ ÁÂÏ ÃÅ ÓÉÍ×ÏÌØÎÅ ÐÏÓÉÌÁÎÎÑ: ' + PackageId);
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
      raise ENar.Create('ËÁÔÁÌÏÇ ÐÁËÅÔÁ ÎÅ ÚÎÁÊÄÅÎÏ ÁÂÏ ÃÅ ÓÉÍ×ÏÌØÎÅ ÐÏÓÉÌÁÎÎÑ: ' + PackageDir);
    PackageParent := IncludeTrailingPathDelimiter(ExtractFileDir(PackagePath));
    if PackageParent <> StoreRoot then
      raise ENar.Create('ÐÁËÅÔ ÍÁ¤ ÂÕÔÉ ÂÅÚÐÏÓÅÒÅÄÎ¦Í ÄÏÞ¦ÒÎ¦Í ËÁÔÁÌÏÇÏÍ ËÏÒÅÎÑ Bazar');
    PackageId := ExtractFileName(PackagePath);
    if ArchivePath <> '' then
      RequirePackageMatchesArchive(PackagePath, ArchivePath)
    else
      RequirePackageContentId(PackagePath, PackageId);

    if CheckCard(PackagePath, Heading) then
      Summary := 'ëÁÒÔËÁ Ä¦ÊÓÎÁ: ' + Heading
    else
      Summary := 'ðÁËÅÔ ÂÅÚ package.card.';
    if not DependencyStatus(PackagePath, PackageId, StoreRoot, Missing, Cycle, Problem) then
    begin
      if Problem <> '' then
        raise ENar.Create('ÎÅ ×ÄÁÌÏÓÑ ÐÅÒÅ×¦ÒÉÔÉ ÚÁÌÅÖÎÏÓÔ¦: ' + Problem);
      if Cycle <> '' then
        raise ENar.Create('ÃÉËÌ¦ÞÎ¦ ÚÁÌÅÖÎÏÓÔ¦: ' + Cycle);
      raise ENar.Create('ÂÒÁËÕ¤ ÚÁÌÅÖÎÏÓÔÅÊ: ' + Missing);
    end;

    if ReadPackageTrustReceiptForDir(StoreRoot, PackageId, PackagePath,
      SignerName, SignerFingerprint, TrustError) then
      Summary := Summary + '; Ð¦ÄÐÉÓ Ð¦ÄÔ×ÅÒÄÖÅÎÏ: ' + SignerName
    else if TrustError <> '' then
      raise ENar.Create('ÚÁÐÉÓ ÄÏ×¦ÒÉ ÎÅÄ¦ÊÓÎÉÊ: ' + TrustError)
    else
      Summary := Summary + '; Ð¦ÄÐÉÓ ÎÅ ÚÁÆ¦ËÓÏ×ÁÎÏ';
    Summary := Summary + '; SHA-256 ×Í¦ÓÔÕ ÚÂ¦ÇÁ¤ÔØÓÑ Ú ID';
    if ArchivePath <> '' then
      Summary := Summary + ' ÔÁ Ú ÁÒÈ¦×ÏÍ';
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
  { îÅÍÁ¤ ÒÁÔÉÆ¦ËÏ×ÁÎÏ§ ÐÏÌ¦ÔÉËÉ package roots: ÐÁËÅÔ ÂÅÚ reverse dependents
    ÍÏÖÅ ÂÕÔÉ ÓÁÍÅ ÔÉÍ ÐÁËÅÔÏÍ, ÑËÉÊ ÌÀÄÉÎÁ ×ÓÔÁÎÏ×ÉÌÁ ÎÁ×ÍÉÓÎÏ. î¦ÞÏÇÏ ÎÅ
    ÐÏÚÎÁÞÁ¤ÍÏ ÓÉÒÏÔÏÀ Ê Î¦ÞÏÇÏ ÎÅ ×ÉÄÁÌÑ¤ÍÏ, ÄÏËÉ ËÒÉÔÅÒ¦Ê ÎÅ ×ÉÚÎÁÞÅÎÉÊ.
    îÁ×¦ÔØ dry-run ÓÐÏÞÁÔËÕ ÐÅÒÅ×¦ÒÑ¤ ÔÏÊ ÓÁÍÉÊ root boundary, ÝÏ Ê install,
    remove ÔÁ verify: ÎÅËÏÒÅËÔÎÅ ÁÂÏ symlink-ÓÈÏ×ÉÝÅ ÎÅ ¤ ×ÁÌ¦ÄÎÏÀ Ã¦ÌÌÀ. }
  Report := '';
  ErrorText := '';
  Result := False;
  try
    StoreRoot := NormalizeBazarRoot(Root, False);
    Report := 'á×ÔÏÍÁÔÉÞÎÉÊ GC ÚÁÂÌÏËÏ×ÁÎÏ: ÎÅ ×ÉÚÎÁÞÅÎÏ Ñ×Î¦ ËÏÒÅÎÅ×¦ ÐÁËÅÔÉ. ' +
      'ëÏÒ¦ÎØ: ' + StoreRoot + '. ' +
      'öÏÄÅÎ ÐÁËÅÔ ÎÅ ÐÏÚÎÁÞÅÎÏ ËÁÎÄÉÄÁÔÏÍ. öÏÄÅÎ ÆÁÊÌ ÎÅ ÚÍ¦ÎÅÎÏ.';
  except
    on E: Exception do
    begin
      Report := 'GC ÎÅ ×ÉËÏÎÁÎÏ: ËÏÒ¦ÎØ ÓÈÏ×ÉÝÁ ×¦ÄÈÉÌÅÎÏ.';
      ErrorText := E.Message;
    end;
  end;
end;

end.
