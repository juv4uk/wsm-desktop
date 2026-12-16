{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 VOLNOSTI authors }
{
  Незмінний маніфест покоління системи.

  Маніфест зберігає точні ID пакетів із /bazar, а не шляхи, назви
  чи припущені ролі. Доступність пакетів звіряється з індексом bazar-cache.
  Підписи та повний хеш вмісту перевіряє Bazar; цей модуль є інвентарем,
  а не доказом автентичності архівів.
}
{$mode objfpc}{$H+}
unit wsm_system_manifest;

interface

uses
  SysUtils;

const
  SystemManifestFormat = 'volnosti-system-manifest/1';
  SystemManifestMaxPackages = 256;
  SystemManifestMaxMetadataBytes = 1024 * 1024;

type
  TSystemPackageIds = array of string;

  TSystemManifest = record
    Generation: QWord;
    { 'none' for the first generation; otherwise SHA-256 of the prior manifest. }
    PreviousManifestSha256: string;
    Packages: TSystemPackageIds;
  end;

{ SHA-256 of the exact canonical manifest bytes, including the final LF. }
function SystemManifestSha256(const ManifestText: string): string;

{ Return canonical IDs admitted by the two-column bazar-cache index. }
function ParseBazarCachePackageIds(const CacheIndexText: string;
  out PackageIds: TSystemPackageIds; out ErrorText: string): Boolean;

{ Build a canonical manifest for exactly SelectedPackages, not every package
  that happens to be available in the cache. The selected IDs are sorted. }
function BuildSystemManifestFromIndex(const CacheIndexText: string;
  Generation: QWord; const PreviousManifestSha256: string;
  const SelectedPackages: TSystemPackageIds;
  out ManifestText, ErrorText: string): Boolean;

{ Read-only acceptance path for a checked-out bazar-cache branch. Only the
  selected generation must have ordinary narinfo files and NAR archives. }
function BuildSystemManifestFromCache(const CacheRoot: string;
  Generation: QWord; const PreviousManifestSha256: string;
  const SelectedPackages: TSystemPackageIds;
  out ManifestText, ErrorText: string): Boolean;

{ Parse only canonical manifests whose package IDs occur in CacheIndexText. }
function ParseSystemManifest(const ManifestText, CacheIndexText: string;
  out Manifest: TSystemManifest; out ErrorText: string): Boolean;

{ Serialize a validated in-memory generation in the canonical LF format. }
function RenderSystemManifest(const Manifest: TSystemManifest;
  out ManifestText, ErrorText: string): Boolean;

implementation

uses
  Classes, vy_card, bazar_sha256
{$IFDEF UNIX}
  , BaseUnix
{$ENDIF};

type
  TCacheEntry = record
    PackageId: string;
    NarInfoName: string;
  end;
  TCacheEntries = array of TCacheEntry;

function ByteCompare(const A, B: string): LongInt;
var
  I, N: SizeInt;
begin
  N := Length(A);
  if Length(B) < N then
    N := Length(B);
  for I := 1 to N do
    if Ord(A[I]) <> Ord(B[I]) then
      Exit(Ord(A[I]) - Ord(B[I]));
  Result := Length(A) - Length(B);
end;

function SplitCanonicalLines(const Text, Purpose: string;
  out Lines: TStringList; out ErrorText: string): Boolean;
var
  StartAt, BreakAt, LineLength: SizeInt;
  Tail, Line: string;
begin
  Lines := TStringList.Create;
  ErrorText := '';
  Result := False;

  if Text = '' then
  begin
    ErrorText := Purpose + ': порожній текст';
    Exit;
  end;
  if Length(Text) > SystemManifestMaxMetadataBytes then
  begin
    ErrorText := Purpose + ': розмір перевищує ліміт 1 MiB';
    Exit;
  end;
  if Pos(#0, Text) > 0 then
  begin
    ErrorText := Purpose + ': NUL у тексті';
    Exit;
  end;
  if Pos(#13, Text) > 0 then
  begin
    ErrorText := Purpose + ': дозволено лише канонічний LF, не CR/CRLF';
    Exit;
  end;
  if Text[Length(Text)] <> #10 then
  begin
    ErrorText := Purpose + ': бракує завершального LF';
    Exit;
  end;

  StartAt := 1;
  while StartAt <= Length(Text) do
  begin
    Tail := Copy(Text, StartAt, MaxInt);
    BreakAt := Pos(#10, Tail);
    if BreakAt = 0 then
    begin
      ErrorText := Purpose + ': незавершений рядок';
      Exit;
    end;
    LineLength := BreakAt - 1;
    if LineLength <= 0 then
    begin
      ErrorText := Purpose + ': порожній рядок';
      Exit;
    end;
    Line := Copy(Tail, 1, LineLength);
    Lines.Add(Line);
    StartAt := StartAt + BreakAt;
  end;

  Result := Lines.Count > 0;
  if not Result then
    ErrorText := Purpose + ': немає рядків';
end;

function IsNixBase32Name(const Name: string): Boolean;
const
  Alphabet = '0123456789abcdfghijklmnpqrsvwxyz';
var
  I: LongInt;
begin
  Result := False;
  if Length(Name) <> 40 then
    Exit;
  if Copy(Name, 33, 8) <> '.narinfo' then
    Exit;
  for I := 1 to 32 do
    if Pos(Name[I], Alphabet) = 0 then
      Exit;
  Result := True;
end;

procedure SortCacheEntries(var Entries: TCacheEntries);
var
  I, J: SizeInt;
  Temp: TCacheEntry;
begin
  for I := 1 to High(Entries) do
  begin
    J := I;
    while (J > 0) and
      (ByteCompare(Entries[J - 1].PackageId, Entries[J].PackageId) > 0) do
    begin
      Temp := Entries[J - 1];
      Entries[J - 1] := Entries[J];
      Entries[J] := Temp;
      Dec(J);
    end;
  end;
end;

function ParseCacheIndex(const IndexText: string; out Entries: TCacheEntries;
  out ErrorText: string): Boolean;
var
  Lines: TStringList;
  I, J, Separator: SizeInt;
  Line, PackageId, NarInfoName: string;
begin
  Entries := nil;
  ErrorText := '';
  Result := False;
  Lines := nil;
  if not SplitCanonicalLines(IndexText, 'bazar-cache index.txt',
    Lines, ErrorText) then
  begin
    Lines.Free;
    Exit;
  end;
  try
    if Lines.Count > SystemManifestMaxPackages then
    begin
      ErrorText := 'bazar-cache: забагато пакетів (понад ' +
        IntToStr(SystemManifestMaxPackages) + ')';
      Exit;
    end;

    for I := 0 to Lines.Count - 1 do
    begin
      Line := Lines[I];
      if Pos(#9, Line) > 0 then
      begin
        ErrorText := 'bazar-cache: табуляція замість одного пробілу в рядку ' +
          IntToStr(I + 1);
        Exit;
      end;
      Separator := Pos(' ', Line);
      if (Separator <= 1) or (Separator >= Length(Line)) or
         (Pos(' ', Copy(Line, Separator + 1, MaxInt)) > 0) then
      begin
        ErrorText := 'bazar-cache: очікується рівно два поля в рядку ' +
          IntToStr(I + 1);
        Exit;
      end;

      PackageId := Copy(Line, 1, Separator - 1);
      NarInfoName := Copy(Line, Separator + 1, MaxInt);
      if not CardPackageIdValid(PackageId) then
      begin
        ErrorText := 'bazar-cache: некоректний ID пакета: ' + PackageId;
        Exit;
      end;
      if not IsNixBase32Name(NarInfoName) then
      begin
        ErrorText := 'bazar-cache: некоректне ім''я narinfo для ' + PackageId;
        Exit;
      end;

      for J := 0 to High(Entries) do
      begin
        if Entries[J].PackageId = PackageId then
        begin
          ErrorText := 'bazar-cache: повторний ID пакета: ' + PackageId;
          Exit;
        end;
        if Entries[J].NarInfoName = NarInfoName then
        begin
          ErrorText := 'bazar-cache: повторне ім''я narinfo: ' + NarInfoName;
          Exit;
        end;
      end;

      SetLength(Entries, Length(Entries) + 1);
      Entries[High(Entries)].PackageId := PackageId;
      Entries[High(Entries)].NarInfoName := NarInfoName;
    end;

    if Length(Entries) = 0 then
    begin
      ErrorText := 'bazar-cache: індекс не містить пакетів';
      Exit;
    end;

    SortCacheEntries(Entries);
    Result := True;
  finally
    Lines.Free;
  end;
end;

function ParseBazarCachePackageIds(const CacheIndexText: string;
  out PackageIds: TSystemPackageIds; out ErrorText: string): Boolean;
var
  Entries: TCacheEntries;
  I: SizeInt;
begin
  PackageIds := nil;
  Result := False;
  if not ParseCacheIndex(CacheIndexText, Entries, ErrorText) then
    Exit;
  SetLength(PackageIds, Length(Entries));
  for I := 0 to High(Entries) do
    PackageIds[I] := Entries[I].PackageId;
  Result := True;
end;

function ParseCanonicalQWord(const Value: string; out Number: QWord): Boolean;
var
  I: SizeInt;
  Digit: QWord;
begin
  Number := 0;
  Result := False;
  if Value = '' then
    Exit;
  if (Length(Value) > 1) and (Value[1] = '0') then
    Exit;
  for I := 1 to Length(Value) do
  begin
    if not (Value[I] in ['0'..'9']) then
      Exit;
    Digit := Ord(Value[I]) - Ord('0');
    if Number > (High(QWord) - Digit) div 10 then
      Exit;
    Number := Number * 10 + Digit;
  end;
  Result := True;
end;

function IsLowerSha256(const Value: string): Boolean;
var
  I: SizeInt;
begin
  Result := Length(Value) = 64;
  if not Result then
    Exit;
  for I := 1 to Length(Value) do
    if not (Value[I] in ['0'..'9', 'a'..'f']) then
      Exit(False);
end;

function ValidGenerationLink(Generation: QWord;
  const PreviousManifestSha256: string): Boolean;
begin
  Result := Generation > 0;
  if not Result then
    Exit;
  if Generation = 1 then
    Result := PreviousManifestSha256 = 'none'
  else
    Result := IsLowerSha256(PreviousManifestSha256);
end;

function SystemManifestSha256(const ManifestText: string): string;
begin
  Result := Sha256String(ManifestText);
end;

function CacheEntryIndex(const Entries: TCacheEntries;
  const PackageId: string): SizeInt;
var
  I: SizeInt;
begin
  for I := 0 to High(Entries) do
    if Entries[I].PackageId = PackageId then
      Exit(I);
  Result := -1;
end;

procedure SortPackageIds(var PackageIds: TSystemPackageIds);
var
  I, J: SizeInt;
  Temp: string;
begin
  for I := 1 to High(PackageIds) do
  begin
    J := I;
    while (J > 0) and
      (ByteCompare(PackageIds[J - 1], PackageIds[J]) > 0) do
    begin
      Temp := PackageIds[J - 1];
      PackageIds[J - 1] := PackageIds[J];
      PackageIds[J] := Temp;
      Dec(J);
    end;
  end;
end;

function PrepareManifestFromEntries(const Entries: TCacheEntries;
  Generation: QWord; const PreviousManifestSha256: string;
  const SelectedPackages: TSystemPackageIds;
  out Manifest: TSystemManifest; out ErrorText: string): Boolean;
var
  I, J: SizeInt;
begin
  Manifest.Generation := 0;
  Manifest.PreviousManifestSha256 := '';
  Manifest.Packages := nil;
  ErrorText := '';
  Result := False;

  if not ValidGenerationLink(Generation, PreviousManifestSha256) then
  begin
    ErrorText := 'неправильний зв''язок поколінь';
    Exit;
  end;
  if (Length(SelectedPackages) = 0) or
     (Length(SelectedPackages) > SystemManifestMaxPackages) then
  begin
    ErrorText := 'кількість вибраних пакетів має бути в межах 1..' +
      IntToStr(SystemManifestMaxPackages);
    Exit;
  end;

  SetLength(Manifest.Packages, Length(SelectedPackages));
  for I := 0 to High(SelectedPackages) do
  begin
    if not CardPackageIdValid(SelectedPackages[I]) then
    begin
      ErrorText := 'некоректний ID вибраного пакета: ' + SelectedPackages[I];
      Exit;
    end;
    if CacheEntryIndex(Entries, SelectedPackages[I]) < 0 then
    begin
      ErrorText := 'вибраний пакет не належить індексу bazar-cache: ' +
        SelectedPackages[I];
      Exit;
    end;
    for J := 0 to I - 1 do
      if SelectedPackages[J] = SelectedPackages[I] then
      begin
        ErrorText := 'повторний ID у виборі встановлених пакетів: ' +
          SelectedPackages[I];
        Exit;
      end;
    Manifest.Packages[I] := SelectedPackages[I];
  end;
  SortPackageIds(Manifest.Packages);
  Manifest.Generation := Generation;
  Manifest.PreviousManifestSha256 := PreviousManifestSha256;
  Result := True;
end;

function RenderSystemManifest(const Manifest: TSystemManifest;
  out ManifestText, ErrorText: string): Boolean;
var
  I: SizeInt;
begin
  ManifestText := '';
  ErrorText := '';
  Result := False;

  if not ValidGenerationLink(Manifest.Generation,
    Manifest.PreviousManifestSha256) then
  begin
    ErrorText := 'покоління має бути додатним; перше не має previous, ' +
      'кожне наступне посилається на давніше покоління';
    Exit;
  end;
  if (Length(Manifest.Packages) = 0) or
     (Length(Manifest.Packages) > SystemManifestMaxPackages) then
  begin
    ErrorText := 'кількість пакетів має бути в межах 1..' +
      IntToStr(SystemManifestMaxPackages);
    Exit;
  end;

  for I := 0 to High(Manifest.Packages) do
  begin
    if not CardPackageIdValid(Manifest.Packages[I]) then
    begin
      ErrorText := 'некоректний ID пакета: ' + Manifest.Packages[I];
      Exit;
    end;
    if (I > 0) and
       (ByteCompare(Manifest.Packages[I - 1], Manifest.Packages[I]) >= 0) then
    begin
      ErrorText := 'ID пакетів мають бути унікальними й відсортованими';
      Exit;
    end;
  end;

  ManifestText :=
    'format=' + SystemManifestFormat + #10 +
    'generation=' + UIntToStr(Manifest.Generation) + #10 +
    'previous=' + Manifest.PreviousManifestSha256 + #10 +
    'package-count=' + IntToStr(Length(Manifest.Packages)) + #10;
  for I := 0 to High(Manifest.Packages) do
    ManifestText := ManifestText + 'package.' + IntToStr(I + 1) + '=' +
      Manifest.Packages[I] + #10;

  Result := True;
end;

function BuildSystemManifestFromIndex(const CacheIndexText: string;
  Generation: QWord; const PreviousManifestSha256: string;
  const SelectedPackages: TSystemPackageIds;
  out ManifestText, ErrorText: string): Boolean;
var
  Entries: TCacheEntries;
  Manifest: TSystemManifest;
begin
  ManifestText := '';
  ErrorText := '';
  Result := False;
  if not ParseCacheIndex(CacheIndexText, Entries, ErrorText) then
    Exit;
  if not PrepareManifestFromEntries(Entries, Generation, PreviousManifestSha256,
    SelectedPackages, Manifest, ErrorText) then
    Exit;
  Result := RenderSystemManifest(Manifest, ManifestText, ErrorText);
end;

function CacheContains(const Entries: TCacheEntries;
  const PackageId: string): Boolean;
var
  I: SizeInt;
begin
  for I := 0 to High(Entries) do
    if Entries[I].PackageId = PackageId then
      Exit(True);
  Result := False;
end;

function IsOrdinaryFile(const Path: string): Boolean;
{$IFDEF UNIX}
var
  St: Stat;
begin
  Result := fpLStat(PChar(Path), St) = 0;
  if Result then
    Result := fpS_ISREG(St.st_mode);
end;
{$ELSE}
begin
  Result := FileExists(Path) and not DirectoryExists(Path);
end;
{$ENDIF}

function IsOrdinaryDirectory(const Path: string): Boolean;
{$IFDEF UNIX}
var
  St: Stat;
begin
  Result := fpLStat(PChar(Path), St) = 0;
  if Result then
    Result := fpS_ISDIR(St.st_mode);
end;
{$ELSE}
begin
  Result := DirectoryExists(Path);
end;
{$ENDIF}

function ReadOrdinaryTextFile(const Path, Purpose: string;
  out Text, ErrorText: string): Boolean;
var
  F: TFileStream;
begin
  Text := '';
  ErrorText := '';
  Result := False;
  if not IsOrdinaryFile(Path) then
  begin
    ErrorText := Purpose + ' має бути звичайним файлом: ' + Path;
    Exit;
  end;
  F := nil;
  try
    F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
    if (F.Size <= 0) or
       (F.Size > SystemManifestMaxMetadataBytes) then
      ErrorText := Purpose + ' порожній або завеликий: ' + Path
    else
    begin
      SetLength(Text, SizeInt(F.Size));
      F.ReadBuffer(Text[1], LongInt(F.Size));
      Result := True;
    end;
  except
    on E: Exception do
    begin
      Text := '';
      ErrorText := Purpose + ': ' + E.Message;
      Result := False;
    end;
  end;
  F.Free;
end;

function HasNonEmptyOrdinaryFile(const Path: string): Boolean;
var
  F: TFileStream;
begin
  Result := False;
  if not IsOrdinaryFile(Path) then
    Exit;
  F := nil;
  try
    F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
    Result := F.Size > 0;
  except
    Result := False;
  end;
  F.Free;
end;

function ValidateNarInfo(const Text, PackageId, NarInfoName: string;
  out ErrorText: string): Boolean;
var
  Lines: TStringList;
  I, StoreCount, UrlCount, CompressionCount: SizeInt;
  StorePathValue, UrlValue: string;
  Line: string;
begin
  ErrorText := '';
  Result := False;
  Lines := nil;
  if not SplitCanonicalLines(Text, 'narinfo ' + NarInfoName,
    Lines, ErrorText) then
  begin
    Lines.Free;
    Exit;
  end;
  try
    StoreCount := 0;
    UrlCount := 0;
    CompressionCount := 0;
    StorePathValue := '';
    UrlValue := '';
    for I := 0 to Lines.Count - 1 do
    begin
      Line := Lines[I];
      if Copy(Line, 1, Length('StorePath: ')) = 'StorePath: ' then
      begin
        Inc(StoreCount);
        StorePathValue := Copy(Line, Length('StorePath: ') + 1, MaxInt);
      end
      else if Copy(Line, 1, Length('URL: ')) = 'URL: ' then
      begin
        Inc(UrlCount);
        UrlValue := Copy(Line, Length('URL: ') + 1, MaxInt);
      end
      else if Copy(Line, 1, Length('Compression: ')) = 'Compression: ' then
      begin
        Inc(CompressionCount);
        if Copy(Line, Length('Compression: ') + 1, MaxInt) <> 'xz' then
        begin
          ErrorText := 'narinfo має непідтримуване стиснення для ' + PackageId;
          Exit;
        end;
      end;
    end;
    if (StoreCount <> 1) or
       (StorePathValue <> '/bazar/' + PackageId) then
    begin
      ErrorText := 'StorePath narinfo не відповідає пакету ' + PackageId;
      Exit;
    end;
    if (UrlCount <> 1) or
       (UrlValue <> 'nar/' + PackageId + '.nar.xz') then
    begin
      ErrorText := 'URL narinfo не відповідає пакету ' + PackageId;
      Exit;
    end;
    if CompressionCount <> 1 then
    begin
      ErrorText := 'narinfo має містити рівно один Compression: xz для ' +
        PackageId;
      Exit;
    end;
    Result := True;
  finally
    Lines.Free;
  end;
end;

function BuildSystemManifestFromCache(const CacheRoot: string;
  Generation: QWord; const PreviousManifestSha256: string;
  const SelectedPackages: TSystemPackageIds;
  out ManifestText, ErrorText: string): Boolean;
var
  Root, NarDir, IndexPath, NarInfoPath, NarPath: string;
  IndexText, NarInfoText: string;
  Entries: TCacheEntries;
  Manifest: TSystemManifest;
  I, EntryIndex: SizeInt;
begin
  ManifestText := '';
  ErrorText := '';
  Result := False;
  if Trim(CacheRoot) = '' then
  begin
    ErrorText := 'не задано теку bazar-cache';
    Exit;
  end;

  Root := ExcludeTrailingPathDelimiter(ExpandFileName(CacheRoot));
  if (Root = '') or not IsOrdinaryDirectory(Root) then
  begin
    ErrorText := 'корінь bazar-cache має бути звичайним каталогом: ' + Root;
    Exit;
  end;
  IndexPath := IncludeTrailingPathDelimiter(Root) + 'index.txt';
  if not ReadOrdinaryTextFile(IndexPath, 'bazar-cache index.txt',
    IndexText, ErrorText) then
    Exit;
  if not ParseCacheIndex(IndexText, Entries, ErrorText) then
    Exit;
  if not PrepareManifestFromEntries(Entries, Generation, PreviousManifestSha256,
    SelectedPackages, Manifest, ErrorText) then
    Exit;

  NarDir := IncludeTrailingPathDelimiter(Root) + 'nar';
  if not IsOrdinaryDirectory(NarDir) then
  begin
    ErrorText := 'bazar-cache/nar має бути звичайним каталогом';
    Exit;
  end;

  for I := 0 to High(Manifest.Packages) do
  begin
    EntryIndex := CacheEntryIndex(Entries, Manifest.Packages[I]);
    if EntryIndex < 0 then
    begin
      ErrorText := 'вибраний пакет зник з індексу bazar-cache';
      Exit;
    end;
    NarInfoPath := IncludeTrailingPathDelimiter(Root) +
      Entries[EntryIndex].NarInfoName;
    if not ReadOrdinaryTextFile(NarInfoPath, 'narinfo',
      NarInfoText, ErrorText) then
      Exit;
    if not ValidateNarInfo(NarInfoText, Manifest.Packages[I],
      Entries[EntryIndex].NarInfoName, ErrorText) then
      Exit;

    NarPath := IncludeTrailingPathDelimiter(NarDir) +
      Manifest.Packages[I] + '.nar.xz';
    if not HasNonEmptyOrdinaryFile(NarPath) then
    begin
      ErrorText := 'немає звичайного непорожнього NAR-архіву: ' + NarPath;
      Exit;
    end;
  end;

  Result := RenderSystemManifest(Manifest, ManifestText, ErrorText);
end;

function ParseSystemManifest(const ManifestText, CacheIndexText: string;
  out Manifest: TSystemManifest; out ErrorText: string): Boolean;
var
  Lines: TStringList;
  Entries: TCacheEntries;
  Generation, PackageCount: QWord;
  PreviousManifestSha256: string;
  I: SizeInt;
  Prefix, PackageId, CanonicalText, RenderError: string;
begin
  Manifest.Generation := 0;
  Manifest.PreviousManifestSha256 := '';
  Manifest.Packages := nil;
  ErrorText := '';
  Result := False;

  if not ParseCacheIndex(CacheIndexText, Entries, ErrorText) then
    Exit;
  Lines := nil;
  if not SplitCanonicalLines(ManifestText, 'системний маніфест',
    Lines, ErrorText) then
  begin
    Lines.Free;
    Exit;
  end;
  try
    if Lines.Count < 5 then
    begin
      ErrorText := 'маніфест неповний';
      Exit;
    end;
    if Lines[0] <> 'format=' + SystemManifestFormat then
    begin
      ErrorText := 'невідома версія формату системного маніфесту';
      Exit;
    end;
    if Copy(Lines[1], 1, Length('generation=')) <> 'generation=' then
    begin
      ErrorText := 'друге поле має бути generation';
      Exit;
    end;
    if not ParseCanonicalQWord(Copy(Lines[1],
      Length('generation=') + 1, MaxInt), Generation) or
       (Generation = 0) then
    begin
      ErrorText := 'generation має бути канонічним додатним цілим';
      Exit;
    end;

    if Copy(Lines[2], 1, Length('previous=')) <> 'previous=' then
    begin
      ErrorText := 'третє поле має бути previous';
      Exit;
    end;
    Prefix := Copy(Lines[2], Length('previous=') + 1, MaxInt);
    PreviousManifestSha256 := Prefix;
    if not ValidGenerationLink(Generation, PreviousManifestSha256) then
    begin
      ErrorText := 'previous має бути none для першого покоління або 64 малі hex-цифри SHA-256';
      Exit;
    end;

    if Copy(Lines[3], 1, Length('package-count=')) <> 'package-count=' then
    begin
      ErrorText := 'четверте поле має бути package-count';
      Exit;
    end;
    if not ParseCanonicalQWord(Copy(Lines[3],
      Length('package-count=') + 1, MaxInt), PackageCount) or
       (PackageCount = 0) or
       (PackageCount > SystemManifestMaxPackages) then
    begin
      ErrorText := 'package-count поза межами 1..' +
        IntToStr(SystemManifestMaxPackages);
      Exit;
    end;
    if Lines.Count <> 4 + SizeInt(PackageCount) then
    begin
      ErrorText := 'кількість рядків не відповідає package-count (дірка або зайве поле)';
      Exit;
    end;

    Manifest.Generation := Generation;
    Manifest.PreviousManifestSha256 := PreviousManifestSha256;
    SetLength(Manifest.Packages, SizeInt(PackageCount));
    for I := 0 to SizeInt(PackageCount) - 1 do
    begin
      Prefix := 'package.' + IntToStr(I + 1) + '=';
      if Copy(Lines[I + 4], 1, Length(Prefix)) <> Prefix then
      begin
        ErrorText := 'пропущено або переставлено номер package.' +
          IntToStr(I + 1);
        Exit;
      end;
      PackageId := Copy(Lines[I + 4], Length(Prefix) + 1, MaxInt);
      if not CardPackageIdValid(PackageId) then
      begin
        ErrorText := 'некоректний ID пакета: ' + PackageId;
        Exit;
      end;
      if not CacheContains(Entries, PackageId) then
      begin
        ErrorText := 'пакет не належить індексу bazar-cache: ' + PackageId;
        Exit;
      end;
      if (I > 0) and
         (ByteCompare(Manifest.Packages[I - 1], PackageId) >= 0) then
      begin
        ErrorText := 'ID пакетів повторюються або не відсортовані';
        Exit;
      end;
      Manifest.Packages[I] := PackageId;
    end;

    if not RenderSystemManifest(Manifest, CanonicalText, RenderError) then
    begin
      ErrorText := RenderError;
      Exit;
    end;
    if CanonicalText <> ManifestText then
    begin
      ErrorText := 'маніфест не є канонічним поданням';
      Exit;
    end;
    Result := True;
  finally
    Lines.Free;
  end;
end;

end.
