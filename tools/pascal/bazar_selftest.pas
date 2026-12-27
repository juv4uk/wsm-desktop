{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Самоперевірка bazar у тимчасовій теці: команди "bazar test" і "bazar narinfo-test".
}
{$mode objfpc}{$H+}{$CODEPAGE UTF8}
unit bazar_selftest;

interface

procedure SelfTest;
procedure RunNarInfoSelfTest;

implementation

uses
  SysUtils, Classes{$IFDEF UNIX}, BaseUnix{$ENDIF}, bazar_nar, bazar_sha256,
  bazar_cpu_build, bazar_dependencies, bazar_narinfo, bazar_guix_signature,
  bazar_trust_store, bazar_manager, bazar_build, vy_card;

{ bazar_nar тепер повертає Boolean + Err; самотест кидає ENar, як і раніше. }
procedure NarPackOrRaise(const Dir: string; S: TStream);
var
  Err: string;
begin
  if not NarPack(Dir, S, Err) then
    raise ENar.Create(Err);
end;

procedure NarUnpackOrRaise(S: TStream; const Dir: string);
var
  Err: string;
begin
  if not NarUnpack(S, Dir, Err) then
    raise ENar.Create(Err);
end;

procedure PutStrOrRaise(S: TStream; const T: string);
var
  Err: string;
begin
  if not PutStr(S, T, Err) then
    raise ENar.Create(Err);
end;


{ bazar_manager тепер повертає Boolean + Err і не кидає винятків. Ці тонкі
  обгортки лишають виклики в цьому файлі такими самими: відмова знову стає
  ENar з тим самим текстом. }

function CheckCardOrRaise(const Dir: string; out Title: string): Boolean;
var
  Err: string;
begin
  CheckCardOrRaise := CheckCard(Dir, Title, Err);
  if Err <> '' then
    raise ENar.Create(Err);
end;

procedure PackNarSafelyOrRaise(const SourceDir, ArchivePath: string);
var
  Err: string;
begin
  if not PackNarSafely(SourceDir, ArchivePath, Err) then
    raise ENar.Create(Err);
end;

procedure UnpackNarSafelyOrRaise(S: TStream; const DestPath: string);
var
  Err: string;
begin
  if not UnpackNarSafely(S, DestPath, Err) then
    raise ENar.Create(Err);
end;

function InstallNarOrRaise(const NarFile, Root, WantHash: string;
  out Dest: string): Boolean;
var
  Err: string;
begin
  InstallNarOrRaise := InstallNar(NarFile, Root, WantHash, Dest, Err);
  if Err <> '' then
    raise ENar.Create(Err);
end;

function InstallNarWithTrustOrRaise(const NarFile, Root, WantHash: string;
  out Dest: string; const NarInfoPath, TrustedKeysDir: string;
  RequireSignature: Boolean; out SignerKeyName: string): Boolean;
var
  Err: string;
begin
  InstallNarWithTrustOrRaise := InstallNarWithTrust(NarFile, Root, WantHash,
    Dest, NarInfoPath, TrustedKeysDir, RequireSignature, SignerKeyName, Err);
  if Err <> '' then
    raise ENar.Create(Err);
end;

function InstallNarWithHardwareOrRaise(const NarFile, Root, WantHash: string;
  out Dest: string; const NarInfoPath, TrustedKeysDir: string;
  RequireSignature: Boolean; out SignerKeyName: string; CpuLevel: Byte;
  const PackageStemOverride: string): Boolean;
var
  Err: string;
begin
  InstallNarWithHardwareOrRaise := InstallNarWithHardware(NarFile, Root,
    WantHash, Dest, NarInfoPath, TrustedKeysDir, RequireSignature,
    SignerKeyName, CpuLevel, PackageStemOverride, Err);
  if Err <> '' then
    raise ENar.Create(Err);
end;

function ReadWholeOrRaise(const Path: string; out Text: string): Boolean;
var
  Err: string;
begin
  ReadWholeOrRaise := ReadWhole(Path, Text, Err);
  if Err <> '' then
    raise ENar.Create(Err);
end;

procedure RequirePackageContentIdOrRaise(const Dir, PackageId: string);
var
  Err: string;
begin
  if not RequirePackageContentId(Dir, PackageId, Err) then
    raise ENar.Create(Err);
end;

procedure RemoveInstalledOrRaise(const PackageId, Root: string);
var
  Err: string;
begin
  if not RemoveInstalled(PackageId, Root, Err) then
    raise ENar.Create(Err);
end;

procedure RequirePackageMatchesArchiveOrRaise(const Dir, ArchiveFile: string);
var
  Err: string;
begin
  if not RequirePackageMatchesArchive(Dir, ArchiveFile, Err) then
    raise ENar.Create(Err);
end;

procedure RequireRegularInputFileOrRaise(const Path, Purpose: string);
var
  Err: string;
begin
  if not RequireRegularInputFile(Path, Purpose, Err) then
    raise ENar.Create(Err);
end;

procedure ListBazarOrRaise(const Root: string; ShowTrust: Boolean);
var
  Err: string;
begin
  if not ListBazar(Root, ShowTrust, Err) then
    raise ENar.Create(Err);
end;

procedure InspectNarCandidateOrRaise(const NarFile: string; out Card: TCard;
  out HasCard: Boolean; out ArchiveHash: string);
var
  Err: string;
begin
  if not InspectNarCandidate(NarFile, Card, HasCard, ArchiveHash, Err) then
    raise ENar.Create(Err);
end;

function SelectBestVariantOrRaise(const VariantsDir, PackageStem: string;
  CpuLevel: Byte; out SelectedFile, SelectedHash: string;
  out SelectedLevel: Byte; out Reason: string): Boolean;
var
  Err: string;
begin
  SelectBestVariantOrRaise := SelectBestVariant(VariantsDir, PackageStem,
    CpuLevel, SelectedFile, SelectedHash, SelectedLevel, Reason, Err);
  if Err <> '' then
    raise ENar.Create(Err);
end;

const
  HashChars = bazar_manager.HashChars;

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
    NarPackOrRaise(Dir, M);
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
      NarUnpackOrRaise(M, Dir);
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
    PutStrOrRaise(M, T);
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
    CheckCardOrRaise(Dir, Title);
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
    CheckCardOrRaise(Dir, Title);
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
    CheckCardOrRaise(Dir, Title);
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
      NarPackOrRaise(PackRoot, M);
    except
      on ENar do
        Refused := True;
    end;
    Check('NAR pack: надмірна глибина дерева відхиляється',
          Refused and (M.Size > 0));
  finally
    M.Free;
  end;

  { PackNarSafelyOrRaise не публікує частковий NAR і прибирає власний stage. }
  Dest := Root + PathDelim + 'nar-pack-depth.nar';
  Refused := False;
  try
    PackNarSafelyOrRaise(PackRoot, Dest);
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
      NarPackOrRaise(SpecialRoot, M);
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
      NarPackOrRaise(SpecialRoot, M);
    except
      on ENar do
        Refused := True;
    end;
    Check('NAR pack: непереносиме ім''я з backslash відхиляється', Refused);
  finally
    M.Free;
  end;
  RemoveTree(SpecialRoot);

  { Немає права читати вкладений каталог - не можна мовчки хешувати його як порожній. }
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
        NarPackOrRaise(LockedRoot, M);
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
    PutStrOrRaise(F, Data);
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
      PutStrOrRaise(F, Data);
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
      UnpackNarSafelyOrRaise(M, Dest);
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
    PutStrOrRaise(M, Magic);
    PutStrOrRaise(M, '(');
    PutStrOrRaise(M, 'type');
    PutStrOrRaise(M, 'directory');
    for I := 1 to NarMaxNodes do
    begin
      Name := IntToStr(I);
      while Length(Name) < 8 do
        Name := '0' + Name;
      Name := 'n' + Name;
      PutStrOrRaise(M, 'entry');
      PutStrOrRaise(M, '(');
      PutStrOrRaise(M, 'name');
      PutStrOrRaise(M, Name);
      PutStrOrRaise(M, 'node');
      PutStrOrRaise(M, '(');
      PutStrOrRaise(M, 'type');
      PutStrOrRaise(M, 'directory');
      PutStrOrRaise(M, ')');
      PutStrOrRaise(M, ')');
    end;
    PutStrOrRaise(M, ')');
    M.Position := 0;
    Dest := Root + PathDelim + 'nar-node-limit';
    Refused := False;
    try
      UnpackNarSafelyOrRaise(M, Dest);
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
    NarPackOrRaise(DepSource, F);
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
    NarPackOrRaise(MismatchSource, F);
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
    NarPackOrRaise(InvalidIconSource, F);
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
    NarPackOrRaise(InvalidRunSource, F);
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
    CheckCardOrRaise(FifoCardDir, Problem);
  except
    on ENar do
      Refused := True;
  end;
  Check('bazar check: FIFO замість package.card відхиляється без блокування', Refused);

  Refused := False;
  try
    CheckCardOrRaise(FifoIconDir, Problem);
  except
    on ENar do
      Refused := True;
  end;
  Check('bazar check: FIFO замість значка відхиляється без блокування', Refused);

  Refused := False;
  try
    CheckCardOrRaise(FifoRunDir, Problem);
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
    NarPackOrRaise(TransitSource, F);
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
    NarPackOrRaise(Src, F);
  finally
    F.Free;
  end;
  InstallRoot := Root + PathDelim + 'install';
  Refused := False;
  Dest := '';
  try
    InstallNarOrRaise(Archive, InstallRoot, '', Dest);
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
    NarPackOrRaise(Src, F);
  finally
    F.Free;
  end;
  Refused := False;
  Dest := '';
  try
    InstallNarOrRaise(Archive, InstallRoot, '', Dest);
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
    NarPackOrRaise(Src, F);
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
  Fresh := InstallNarOrRaise(Archive, InstallRoot, '', Dest);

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
    NarPackOrRaise(Src, F);
  finally
    F.Free;
  end;
  Fresh := InstallNarOrRaise(Archive, InstallRoot, '', Dest);
  Check('install: пакет із наявною точною залежністю встановлюється',
        Fresh and DirectoryExists(Dest));
  RequiresId := ExtractFileName(ExcludeTrailingPathDelimiter(Dest));
  Check('install: точний хеш наявної залежності збігається',
        DependencyStatus(Dest, RequiresId, InstallRoot, Missing, Cycle, Problem));

  { check не має довіряти зміненій package.card навіть тоді, коли вона синтаксично дійсна.
    Інакше після встановлення можна прибрати needs і приховати залежність. }
  CardPath := Dest + PathDelim + 'package.card';
  if not ReadWholeOrRaise(CardPath, OriginalCard) then
    raise ENar.Create('не вдалося прочитати тестову картку залежного пакета');
  RequirePackageContentIdOrRaise(Dest, RequiresId);
  WriteFile(CardPath, StringReplace(OriginalCard, 'needs.1=' + DepId + #10, '', []));
  Refused := False;
  try
    RequirePackageContentIdOrRaise(Dest, RequiresId);
  except
    on ENar do
      Refused := True;
  end;
  Check('check: змінена package.card не може приховати needs', Refused);

  { Зворотний індекс не має довіряти підміненій картці споживача. }
  Refused := False;
  try
    RemoveInstalledOrRaise(DepId, InstallRoot);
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
    RemoveInstalledOrRaise(DepId, InstallRoot);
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
    InstallNarOrRaise(Archive, InstallRoot, '', Dest);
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
    RemoveInstalledOrRaise(DepId, InstallRoot);
  except
    on ENar do
      Refused := True;
  end;
  Check('remove: залежність захищено від видалення', Refused and DirectoryExists(DepDir));

  { Спочатку видаляємо споживача, а тоді стає можливим видалити залежність. }
  RemoveInstalledOrRaise(RequiresId, InstallRoot);
  Check('remove: залежний пакет видалено', not DirectoryExists(Dest));
  RemoveInstalledOrRaise(DepId, InstallRoot);
  Check('remove: більше не потрібна залежність видалена', not DirectoryExists(DepDir));

  RemoveTree(Root);
end;

procedure InstallSelfTest;
var
  Root, Src, ReorderedSrc, NarF, Dest, Dest2, Full, BazarRoot, Outside, ForeignStage, AtomicOut, AtomicStage, Heading: string;
  PackOut, PackExisting, PackStage, PackedHash, ExpectedHash, HashErr: string;
  LongSource, LongArchive, LongName, LongRoot, LongDest: string;
  TooLongSource, TooLongArchive, TooLongName, TooLongRoot, TooLongDest: string;
  NulTarget, ArchiveLink, ArchiveFifo, RejectedRoot, FifoPath: string;
  StoreRootLink, StoreParentLink, StoreAlias, StorePackageId,
  StoreTrustLinkId, StoreVerifySummary, StoreSignerName,
  StoreSignerFingerprint, StoreError: string;
  StorePackages: TBazarInstalledPackages;
  StoreListTruncated, StoreVerifyOk, StoreTrustOk: Boolean;
  F: TFileStream;
  Fresh, Refused: Boolean;
  Icon: TCardIcon;
  Row: Integer;
begin
  Check('sha256 порожнього рядка',
        Sha256String('') = 'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855');
  Check('sha256 "abc"',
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
  PackNarSafelyOrRaise(Src, PackOut);

{$IFDEF UNIX}
  { install must reject archive path indirection/special nodes before opening. }
  ArchiveLink := Root + PathDelim + 'archive-link.nar';
  if fpSymlink(PChar(PackOut), PChar(ArchiveLink)) <> 0 then
    raise ENar.Create('не вдалося створити symlink архіву для self-test');
  RejectedRoot := Root + PathDelim + 'install-symlink-archive';
  Refused := False;
  try
    InstallNarWithTrustOrRaise(ArchiveLink, RejectedRoot, '', Dest, '', '', False, Full);
  except
    on ENar do
      Refused := True;
  end;
  Check('install: symlink замість NAR відхиляється до відкриття',
        Refused and not DirectoryExists(RejectedRoot));

  Refused := False;
  try
    RequirePackageMatchesArchiveOrRaise(Src, ArchiveLink);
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
    InstallNarWithTrustOrRaise(ArchiveFifo, RejectedRoot, '', Dest, '', '', False, Full);
  except
    on ENar do
      Refused := True;
  end;
  Check('install: FIFO замість NAR відхиляється без блокування',
        Refused and not DirectoryExists(RejectedRoot));

  Refused := False;
  try
    RequirePackageMatchesArchiveOrRaise(Src, ArchiveFifo);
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
        NarHash(Src, HashErr) = ExpectedHash);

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
    PackNarSafelyOrRaise(Src, PackExisting);
  except
    on ENar do
      Refused := True;
  end;
  Check('pack: наявний архів не перезаписується',
        Refused and (ReadFileText(PackExisting) = 'preserve-existing-archive'));

  PackOut := Root + PathDelim + 'failed.nar';
  Refused := False;
  try
    PackNarSafelyOrRaise(Root + PathDelim + 'missing-source', PackOut);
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
    NarPackOrRaise(LongSource, F);
  finally
    F.Free;
  end;
  LongRoot := Root + PathDelim + 'long-store';
  Fresh := InstallNarOrRaise(LongArchive, LongRoot, '', LongDest);
  Check('install: ID рівно 103 символи приймається й має спільну граматику',
        Fresh and (Length(ExtractFileName(LongDest)) = CardPackageIdMax) and
        CardPackageIdValid(ExtractFileName(LongDest)) and DirectoryExists(LongDest));
  RemoveInstalledOrRaise(ExtractFileName(LongDest), LongRoot);
  Check('remove: пакет граничної довжини залишається видалимим', not DirectoryExists(LongDest));

  { Один зайвий байт у basename робив би ID неканонічним та невидалимим. }
  TooLongName := StringOfChar('a', 64) + '-' + StringOfChar('b', 31);
  TooLongSource := Root + PathDelim + 'too-long-source';
  ForceDirectories(TooLongSource);
  WriteFile(TooLongSource + PathDelim + 'payload', 'too long');
  TooLongArchive := Root + PathDelim + TooLongName + '.nar';
  F := TFileStream.Create(TooLongArchive, fmCreate);
  try
    NarPackOrRaise(TooLongSource, F);
  finally
    F.Free;
  end;
  TooLongRoot := Root + PathDelim + 'too-long-store';
  TooLongDest := '';
  Refused := False;
  try
    InstallNarOrRaise(TooLongArchive, TooLongRoot, '', TooLongDest);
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
    NarPackOrRaise(Src, F);
  finally
    F.Free;
  end;
  try
    BazarRoot := Root + PathDelim + 'bazar';
    ForceDirectories(BazarRoot);
    ForeignStage := BazarRoot + PathDelim + '.bazar-stage-' + IntToStr(GetProcessID);
    ForceDirectories(ForeignStage);
    WriteFile(ForeignStage + PathDelim + 'keep', 'must survive');
    Fresh := InstallNarOrRaise(NarF, BazarRoot, '', Dest);
    Full := Sha256String(PackToString(Src));
    Check('install: зайнятий staging-ID не очищає чужий каталог',
          FileExists(ForeignStage + PathDelim + 'keep'));
    RemoveTree(ForeignStage);
    Check('install: пакет у папці ім''я-версія-7hex хеша архіву',
          Fresh and (ExtractFileName(Dest) = 'hello-1.0-' + Copy(Full, 1, 7)) and
          FileExists(Dest + PathDelim + 'README') and FileExists(Dest + PathDelim + 'bin' + PathDelim + 'hello'));

    StorePackageId := ExtractFileName(Dest);
    StoreVerifySummary := '';
    StoreSignerName := '';
    StoreSignerFingerprint := '';
    StoreError := '';
    StoreVerifyOk := BazarManagerVerify(Dest, IncludeTrailingPathDelimiter(BazarRoot), '',
      StoreVerifySummary, StoreSignerName, StoreSignerFingerprint, StoreError);
    Check('verify: пакет безпосередньо у сховищі проходить перевірку',
          StoreVerifyOk and (StoreError = ''));

    StoreError := '';
    StoreTrustOk := BazarManagerTrust(StorePackageId, BazarRoot,
      StoreSignerName, StoreSignerFingerprint, StoreError);
    Check('trust: відсутній receipt не видається за недійсний підпис',
      (not StoreTrustOk) and (StoreError = ''));

    StoreError := '';
    Check('trust: тестовий receipt записано для точного NAR-хешу',
      WritePackageTrustReceipt(BazarRoot, StorePackageId, Full,
        'bazar-selftest', StringOfChar('a', 64), StoreError));
    StoreTrustOk := BazarManagerTrust(StorePackageId, BazarRoot,
      StoreSignerName, StoreSignerFingerprint, StoreError);
    Check('trust: manager повертає підписанта лише для точного встановленого пакета',
      StoreTrustOk and (StoreSignerName = 'bazar-selftest') and
      (StoreSignerFingerprint = StringOfChar('a', 64)) and (StoreError = ''));

    StoreError := '';
    StoreTrustOk := BazarManagerTrust('../escape', BazarRoot,
      StoreSignerName, StoreSignerFingerprint, StoreError);
    Check('trust: ID із переходом до батьківського каталогу відхиляється',
      (not StoreTrustOk) and (StoreError <> '') and
      (StoreSignerName = '') and (StoreSignerFingerprint = ''));

    StoreError := '';
    StoreVerifyOk := BazarManagerVerify(Outside, BazarRoot, '',
      StoreVerifySummary, StoreSignerName, StoreSignerFingerprint, StoreError);
    Check('verify: зовнішній каталог поза коренем Bazar відхиляється',
          (not StoreVerifyOk) and (Pos('дочірнім каталогом', StoreError) > 0));

{$IFDEF UNIX}
    StoreTrustLinkId := 'trust-link-1.0-' + Copy(Full, 1, 7);
    if fpSymlink(PChar(Dest),
      PChar(BazarRoot + PathDelim + StoreTrustLinkId)) <> 0 then
      raise ENar.Create('не вдалося створити symlink каталогу пакета для trust self-test');
    StoreError := '';
    StoreTrustOk := BazarManagerTrust(StoreTrustLinkId, BazarRoot,
      StoreSignerName, StoreSignerFingerprint, StoreError);
    Check('trust: symlink каталогу пакета відхиляється',
      (not StoreTrustOk) and
      (Pos('символьне посилання', StoreError) > 0) and
      (StoreSignerName = '') and (StoreSignerFingerprint = ''));
    if fpUnlink(PChar(BazarRoot + PathDelim + StoreTrustLinkId)) <> 0 then
      raise ENar.Create('не вдалося прибрати symlink каталогу пакета після trust self-test');

    StoreRootLink := Root + PathDelim + 'bazar-root-link';
    if fpSymlink(PChar(BazarRoot), PChar(StoreRootLink)) <> 0 then
      raise ENar.Create('не вдалося створити symlink кореня Bazar для self-test');

    StoreListTruncated := False;
    StoreError := '';
    Refused := not BazarManagerList(IncludeTrailingPathDelimiter(StoreRootLink),
      StorePackages, StoreListTruncated, StoreError);
    Check('list API: symlink-корінь з кінцевим роздільником відхиляється',
          Refused and (Pos('символьним посиланням', StoreError) > 0));

    StoreError := '';
    StoreTrustOk := BazarManagerTrust(StorePackageId,
      IncludeTrailingPathDelimiter(StoreRootLink), StoreSignerName,
      StoreSignerFingerprint, StoreError);
    Check('trust: symlink-корінь відхиляється перед читанням receipt',
      (not StoreTrustOk) and
      (Pos('символьним посиланням', StoreError) > 0));

    Refused := False;
    try
      ListBazarOrRaise(IncludeTrailingPathDelimiter(StoreRootLink), False);
    except
      on ENar do
        Refused := True;
    end;
    Check('list CLI: symlink-корінь з кінцевим роздільником відхиляється', Refused);

    RejectedRoot := '';
    Refused := False;
    try
      InstallNarOrRaise(NarF, IncludeTrailingPathDelimiter(StoreRootLink), '', RejectedRoot);
    except
      on ENar do
        Refused := True;
    end;
    Check('install: symlink-корінь відхиляється до публікації пакета',
          Refused and (RejectedRoot = '') and DirectoryExists(Dest));

    StoreError := '';
    Refused := False;
    try
      RemoveInstalledOrRaise(StorePackageId, IncludeTrailingPathDelimiter(StoreRootLink));
    except
      on ENar do
        Refused := True;
    end;
    Check('remove: symlink-корінь з кінцевим роздільником не видаляє пакет',
          Refused and DirectoryExists(Dest));
    if fpUnlink(PChar(StoreRootLink)) <> 0 then
      raise ENar.Create('не вдалося прибрати symlink кореня Bazar після self-test');

    { A symlink in an ancestor component must be rejected even when the
      final store directory itself is a real directory. }
    StoreParentLink := Root + PathDelim + 'bazar-parent-link';
    if fpSymlink(PChar(Root), PChar(StoreParentLink)) <> 0 then
      raise ENar.Create('не вдалося створити symlink батьківського каталогу для self-test');
    StoreAlias := StoreParentLink + PathDelim + 'bazar';

    StoreListTruncated := False;
    StoreError := '';
    Refused := not BazarManagerList(StoreAlias, StorePackages,
      StoreListTruncated, StoreError);
    Check('list API: symlink батьківського каталогу відхиляється',
      Refused and (Pos('символьним посиланням', StoreError) > 0));

    Refused := False;
    try
      ListBazarOrRaise(StoreAlias, False);
    except
      on ENar do
        Refused := True;
    end;
    Check('list CLI: symlink батьківського каталогу відхиляється', Refused);

    RejectedRoot := '';
    Refused := False;
    try
      InstallNarOrRaise(NarF, StoreAlias, '', RejectedRoot);
    except
      on ENar do
        Refused := True;
    end;
    Check('install: symlink батьківського каталогу відхиляється без публікації',
      Refused and (RejectedRoot = '') and DirectoryExists(Dest));

    StoreError := '';
    StoreVerifyOk := BazarManagerVerify(
      IncludeTrailingPathDelimiter(StoreAlias) + StorePackageId,
      StoreAlias, '', StoreVerifySummary, StoreSignerName,
      StoreSignerFingerprint, StoreError);
    Check('verify: symlink батьківського каталогу відхиляється',
      (not StoreVerifyOk) and
      (Pos('символьним посиланням', StoreError) > 0));

    StoreError := '';
    StoreTrustOk := BazarManagerTrust(StorePackageId, StoreAlias,
      StoreSignerName, StoreSignerFingerprint, StoreError);
    Check('trust: symlink батьківського каталогу відхиляється перед читанням receipt',
      (not StoreTrustOk) and
      (Pos('символьним посиланням', StoreError) > 0));

    Refused := False;
    try
      RemoveInstalledOrRaise(StorePackageId, StoreAlias);
    except
      on ENar do
        Refused := True;
    end;
    Check('remove: symlink батьківського каталогу не видаляє пакет',
      Refused and DirectoryExists(Dest));
    if fpUnlink(PChar(StoreParentLink)) <> 0 then
      raise ENar.Create('не вдалося прибрати symlink батьківського каталогу після self-test');
{$ENDIF}

    Check('install: повторне встановлення нічого не міняє',
          (not InstallNarOrRaise(NarF, Root + PathDelim + 'bazar', Copy(Full, 1, 12), Dest2)) and (Dest2 = Dest));
    Refused := False;
    try
      RequirePackageMatchesArchiveOrRaise(Dest, NarF);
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
      RequirePackageMatchesArchiveOrRaise(Dest, FifoPath);
    except
      on ENar do
        Refused := True;
    end;
    Check('check --archive: FIFO відхиляється до відкриття', Refused);

    Refused := False;
    try
      RequireRegularInputFileOrRaise(FifoPath, 'архів для unpack');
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
      RequirePackageMatchesArchiveOrRaise(Dest, NarF);
    except
      on ENar do
        Refused := True;
    end;
    Check('check --archive: повний SHA-256 виявляє змінений вміст', Refused);
    Refused := False;
    try
      InstallNarOrRaise(NarF, Root + PathDelim + 'bazar', '', Dest2);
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
      InstallNarOrRaise(NarF, Root + PathDelim + 'bazar2', 'deadbeef', Dest2);
    except
      on ENar do
        Refused := True;
    end;
    Check('install: чужий --hash відхиляється до розпакування, сховище не створюється',
          Refused and (not DirectoryExists(Root + PathDelim + 'bazar2')));

    WriteFile(Root + PathDelim + 'broken.nar', Copy(PackToString(Src), 1, 100));
    Refused := False;
    try
      InstallNarOrRaise(Root + PathDelim + 'broken.nar', Root + PathDelim + 'bazar3', '', Dest2);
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
      UnpackNarSafelyOrRaise(F, AtomicOut);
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
        UnpackNarSafelyOrRaise(F, AtomicOut);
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
        UnpackNarSafelyOrRaise(F, AtomicOut);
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

{$IFDEF UNIX}
    { NarUnpack must not resolve a symlink in the destination's parent path. }
    AtomicStage := Root + PathDelim + 'unpack-parent-link';
    if fpSymlink(PChar(Root), PChar(AtomicStage)) <> 0 then
      raise ENar.Create('не вдалося створити symlink батьківського каталогу для self-test');
    AtomicOut := AtomicStage + PathDelim + 'escaped-output';
    F := TFileStream.Create(NarF, fmOpenRead or fmShareDenyWrite);
    Refused := False;
    try
      try
        NarUnpackOrRaise(F, AtomicOut);
      except
        on ENar do
          Refused := True;
      end;
    finally
      F.Free;
    end;
    Check('unpack: symlink у батьківському шляху відхиляється', Refused and
      (not DirectoryExists(Root + PathDelim + 'escaped-output')) and
      (not FileExists(Root + PathDelim + 'escaped-output')));
    if fpUnlink(PChar(AtomicStage)) <> 0 then
      raise ENar.Create('не вдалося прибрати symlink батьківського каталогу після self-test');
{$ENDIF}

    F := TFileStream.Create(NarF, fmOpenRead or fmShareDenyWrite);
    try
      Refused := False;
      try
        UnpackNarSafelyOrRaise(F, Outside);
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
      InstallNarOrRaise(Root + PathDelim + '..bad.nar', Root + PathDelim + 'bazar4', '', Dest2);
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
      NarPackOrRaise(Src, F);
    finally
      F.Free;
    end;
    Refused := False;
    try
      InstallNarOrRaise(NarF, Root + PathDelim + 'bazar5', '', Dest2);
    except
      on ENar do
        Refused := True;
    end;
    Check('install: картка без файла значка відхиляється й не лишає пакета',
          Refused and (not DirectoryExists(Dest2)));

    WriteFile(Src + PathDelim + 'icon.txt', StringOfChar('.', 32) + #10);   { один рядок замість 32 }
    F := TFileStream.Create(NarF, fmCreate);
    try
      NarPackOrRaise(Src, F);
    finally
      F.Free;
    end;
    Refused := False;
    try
      InstallNarOrRaise(NarF, Root + PathDelim + 'bazar5', '', Dest2);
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
      NarPackOrRaise(Src, F);
    finally
      F.Free;
    end;
    Check('install: пакет з дійсною карткою й значком ставиться',
          InstallNarOrRaise(NarF, Root + PathDelim + 'bazar5', '', Dest2) and
          FileExists(Dest2 + PathDelim + 'package.card'));
    Check('check: дійсна картка дає заголовок "Картка 1.0"',
          CheckCardOrRaise(Dest2, Heading) and (Heading = 'Картка 1.0'));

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
      NarPackOrRaise(Src, F);
    finally
      F.Free;
    end;
    Refused := False;
    try
      InstallNarOrRaise(NarF, Root + PathDelim + 'bazar5', '', Dest2);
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
      NarPackOrRaise(Src, F);
    finally
      F.Free;
    end;
    Refused := False;
    try
      InstallNarOrRaise(NarF, Root + PathDelim + 'bazar5', '', Dest2);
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
      NarPackOrRaise(Src, F);
    finally
      F.Free;
    end;
    Refused := False;
    try
      InstallNarOrRaise(NarF, Root + PathDelim + 'bazar5', '', Dest2);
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
      CheckCardOrRaise(Src, Heading);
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
    RemoveInstalledOrRaise(ExtractFileName(Dest), BazarRoot);
    Check('remove: каталог пакета видалено, корінь сховища збережено',
          (not DirectoryExists(Dest)) and DirectoryExists(BazarRoot));
{$IFDEF UNIX}
    Check('remove: символьне посилання видалено без видалення його зовнішньої цілі',
          (not FileExists(Dest + PathDelim + 'outside-link')) and
          FileExists(Outside + PathDelim + 'keep'));
{$ENDIF}
    Refused := False;
    try
      RemoveInstalledOrRaise('../outside', BazarRoot);
    except
      on ENar do
        Refused := True;
    end;
    Check('remove: шлях traversal відхиляється', Refused and FileExists(Outside + PathDelim + 'keep'));

    Refused := False;
    try
      RemoveInstalledOrRaise('hello-0123456', BazarRoot);
    except
      on ENar do
        Refused := True;
    end;
    Check('remove: ID без сегмента версії відхиляється', Refused);

    Refused := False;
    try
      RemoveInstalledOrRaise('hello-1.0-fffffff', BazarRoot);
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
    NarPackOrRaise(SourceDir, F);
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
    InstallNarWithTrustOrRaise(Archive, InstallRoot, '', Dest, InfoPath, '', False,
      SignerKeyName) and DirectoryExists(Dest));

  BadInfo := StringReplace(InfoText, 'NarHash: sha256:' + NixHash,
    'NarHash: sha256:' + Copy(NixHash, 2, Length(NixHash)) + '0', []);
  WriteFile(InfoPath, BadInfo);
  Refused := False;
  try
    InstallNarWithTrustOrRaise(Archive, Root + PathDelim + 'install-bad-hash',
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
    InstallNarWithTrustOrRaise(Archive, Root + PathDelim + 'install-bad-size',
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
    InstallNarWithTrustOrRaise(Archive, Root + PathDelim + 'install-signature-required',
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
    InstallNarWithTrustOrRaise(Archive, Root + PathDelim + 'install-untrusted-signature',
      '', Dest, InfoPath, '', False, SignerKeyName);
  except
    on ENar do
      Refused := True;
  end;
  Check('install: Signature не ігнорується без каталогу довірених ключів',
    Refused and not DirectoryExists(Root + PathDelim + 'install-untrusted-signature'));

  Refused := False;
  try
    InstallNarWithTrustOrRaise(Archive, Root + PathDelim + 'install-invalid-signature',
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
  FalsePositiveSignatureStore: string;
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
      NarPackOrRaise(SourceDir, G);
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

    InspectNarCandidateOrRaise(V1File, Card, HasCard, V1Hash);
    InspectNarCandidateOrRaise(V3File, Card, HasCard, V3Hash);
    Check('NAR-хеш змінюється разом з апаратним класом', V1Hash <> V3Hash);

    CheckWithReason('CPU v2 вибирає v1 серед v1/v3',
      SelectBestVariantOrRaise(Variants, 'hello-1.0', 2,
        SelectedFile, SelectedHash, SelectedLevel, Reason) and
      (ExtractFileName(SelectedFile) = 'candidate-v1.nar') and
      (SelectedLevel = 1), Reason);
    CheckWithReason('CPU v3 вибирає v3 серед v1/v3',
      SelectBestVariantOrRaise(Variants, 'hello-1.0', 3,
        SelectedFile, SelectedHash, SelectedLevel, Reason) and
      (ExtractFileName(SelectedFile) = 'candidate-v3.nar') and
      (SelectedLevel = 3), Reason);
    CheckWithReason('CPU v4 вибирає найкращий наявний v3, а не шукає v4',
      SelectBestVariantOrRaise(Variants, 'hello-1.0', 4,
        SelectedFile, SelectedHash, SelectedLevel, Reason) and
      (ExtractFileName(SelectedFile) = 'candidate-v3.nar') and
      (SelectedLevel = 3), Reason);
    { Ambiguity is a deliberate ENar rejection; capture it as a passing assertion. }
    Refused := False;
    try
      SelectBestVariantOrRaise(Ambiguous, 'hello-1.0', 3,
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
      (not SelectBestVariantOrRaise(OnlyV4, 'hello-1.0', 3,
        SelectedFile, SelectedHash, SelectedLevel, Reason)) and
      (Pos('x86-64-v4', Reason) > 0));
    StoreV4 := Root + PathDelim + 'store-v3';
    Refused := False;
    try
      InstallNarWithHardwareOrRaise(V4File, StoreV4, '', Dest, '', '', False,
        SignerKeyName, 3, 'hello-1.0');
    except
      on ENar do
        Refused := True;
    end;
    Check('install не публікує v4 на CPU v3',
      Refused and not DirectoryExists(StoreV4));

    if SelectBestVariantOrRaise(Variants, 'hello-1.0', 3,
      SelectedFile, SelectedHash, SelectedLevel, Reason) then
    begin
      { Metadata for a variant is bound to the selected NAR basename, not
        to the package stem or another CPU level. }
      SelectedNarInfo := ChangeFileExt(SelectedFile, '.narinfo');
      WriteVariantNarInfo(SelectedFile, SelectedHash, SelectedNarInfo);
      Fresh := InstallNarWithHardwareOrRaise(SelectedFile, Root + PathDelim + 'store',
        SelectedHash, Dest, SelectedNarInfo, '', False, SignerKeyName, 3, 'hello-1.0');
      Check('install приймає sidecar narinfo із точними hash і size',
        Fresh and DirectoryExists(Dest) and
        (ExtractFileName(Dest) = 'hello-1.0-' + Copy(SelectedHash, 1, HashChars)));

      { A sidecar for the wrong archive must stop publication before staging. }
      BadNarInfoStore := Root + PathDelim + 'store-bad-narinfo';
      WriteVariantNarInfo(SelectedFile, V1Hash, SelectedNarInfo);
      Refused := False;
      try
        InstallNarWithHardwareOrRaise(SelectedFile, BadNarInfoStore, SelectedHash,
          RejectedDest, SelectedNarInfo, '', False, SignerKeyName, 3, 'hello-1.0');
      except
        on ENar do
          Refused := True;
      end;
      Check('install відхиляє narinfo від іншого апаратного варіанта',
        Refused and not DirectoryExists(BadNarInfoStore));

      { A field value containing "Signature:" is not a Signature field. }
      FalsePositiveSignatureStore := Root + PathDelim + 'store-false-signature-substring';
      WriteVariantNarInfo(SelectedFile, SelectedHash, SelectedNarInfo);
      WriteFile(SelectedNarInfo, ReadFileText(SelectedNarInfo) +
        'URL: nar/Signature: fake' + #10);
      Fresh := InstallNarWithHardwareOrRaise(SelectedFile, FalsePositiveSignatureStore,
        SelectedHash, RejectedDest, SelectedNarInfo, '', False,
        SignerKeyName, 3, 'hello-1.0');
      Check('install не вважає Signature: усередині URL полем підпису',
        Fresh and DirectoryExists(RejectedDest) and (SignerKeyName = ''));

      { Missing or unsigned sidecars may never bypass --require-signature. }
      TrustedRoot := Root + PathDelim + 'trusted-keys';
      ForceDirectories(TrustedRoot);
      MissingSignatureStore := Root + PathDelim + 'store-missing-sidecar';
      DeleteFile(SelectedNarInfo);
      Refused := False;
      try
        InstallNarWithHardwareOrRaise(SelectedFile, MissingSignatureStore, SelectedHash,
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
        InstallNarWithHardwareOrRaise(SelectedFile, MissingSignatureStore, SelectedHash,
          RejectedDest, SelectedNarInfo, TrustedRoot, True, SignerKeyName, 3, 'hello-1.0');
      except
        on ENar do
          Refused := True;
      end;
      Check('install --require-signature відхиляє sidecar без Signature',
        Refused and not DirectoryExists(MissingSignatureStore));
      CheckWithReason('встановлена package.card зберігає апаратний клас v3',
        CheckCardOrRaise(Dest, Heading) and
        ReadWholeOrRaise(IncludeTrailingPathDelimiter(Dest) + 'package.card', CardText) and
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
        NarPackOrRaise(AppSource, F);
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
        InstallNarWithHardwareOrRaise(AppArchive, Store, '', AppDest, '', '', False,
          SignerKeyName, 2, 'client-1.0');
      except
        on ENar do
          Refused := True;
      end;
      Check('install не публікує батьківський пакет із несумісною v3-залежністю',
        Refused and (AppDest <> '') and not DirectoryExists(AppDest));

      Fresh := InstallNarWithHardwareOrRaise(AppArchive, Store, '', AppDest, '', '', False,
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
    Err := '';
    if InstallVariantOrBuild(VariantsDir, 'cpu-build-smoke-1.0',
      PackageDir, 'smoke.lpr', StoreDir, '', '', False, 1, 'fpc',
      Dest, SignerKeyName, SelectedLevel, BuiltLocally, Err) then
      BuildOk := BuiltLocally and (SelectedLevel = 1)
    else
      WriteLn('      local build fallback integration: ', Err);
    Err := '';
    if InstallVariantOrBuild(VariantsDir, 'cpu-build-smoke-1.0',
      PackageDir, 'smoke.lpr', StoreDir, '', '', False, 1, 'fpc',
      Dest, SignerKeyName, SelectedLevel, BuiltLocally, Err) then
      CacheOk := BuiltLocally and (SelectedLevel = 1)
    else
      WriteLn('      local build fallback integration: ', Err);
    Check('Bazar install --variants: коли готового варіанта немає, збирає з джерел',
      BuildOk);
    Check('Bazar install --variants: повторний fallback повторно використовує кеш',
      CacheOk);

    { The manual ceiling must remain binding for a local-source fallback. }
    WriteFile(IncludeTrailingPathDelimiter(PackageDir) + 'package.card',
      StringReplace(CardText, 'hw=v1', 'hw=v3', []));
    CeilingRefused := False;
    Err := '';
    if not InstallVariantOrBuild(VariantsDir, 'cpu-build-smoke-1.0',
      PackageDir, 'smoke.lpr', StoreDir, '', '', False, 2, 'fpc',
      Dest, SignerKeyName, SelectedLevel, BuiltLocally, Err) then
      CeilingRefused := True;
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
    { формат на найменшому прикладі: один файл "hi" }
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
          FileExists(A + PathDelim + 'b.txt') and (SizeOfFile(A + PathDelim + 'b.txt') = Length(AnsiString('привіт' + #10))));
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
    Check('ім''я ".." в архіві відхиляється', not Unpacks(Evil, Root + PathDelim + 'out3'));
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

end.
