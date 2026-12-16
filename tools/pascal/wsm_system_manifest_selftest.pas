{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 VOLNOSTI authors }
{ Самотест маніфесту покоління системи й індексу гілки bazar-cache. }
{$mode objfpc}{$H+}
program wsm_system_manifest_selftest;

uses
  SysUtils, Classes, wsm_system_manifest;

const
  CacheIndexFixture =
    'bazar-0.1.0-1f7f00f 1sgik8qc9wc7s5fi1y9j7yizv4hfh6cr.narinfo' + #10 +
    'vyshnia-0.1.0-d174955 129lid6i7s6h6ks9b68rf3mw256w4gj4.narinfo' + #10 +
    'hodynnyk-1.0-b9b6ff8 0zzgjps6wax0cjzw13l66gyas7zp9vag.narinfo' + #10 +
    'fpc-3.3.1-a1739be 0ifg9ssihj4yv47xpkymczfwf5ishw8k.narinfo' + #10;

var
  Checks, Failures: LongInt;
  ManifestText, RepeatedText, PreviousManifestText: string;
  PreviousHash, ErrorText, BadText, CacheIndexText: string;
  SelectedIds, SubsetIds: TSystemPackageIds;
  Parsed: TSystemManifest;
  ParsedOk: Boolean;
  F: TFileStream;

procedure Check(const Name: string; Ok: Boolean);
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    Inc(Failures);
    WriteLn('  FAIL  ', Name);
  end;
end;

function ReplaceFirst(const Source, OldValue, NewValue: string): string;
var
  AtPos: SizeInt;
begin
  AtPos := Pos(OldValue, Source);
  if AtPos = 0 then
    Exit(Source);
  Result := Copy(Source, 1, AtPos - 1) + NewValue +
    Copy(Source, AtPos + Length(OldValue), MaxInt);
end;

function ReadTextFile(const Path: string): string;
begin
  Result := '';
  F := nil;
  try
    F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
    SetLength(Result, F.Size);
    if F.Size > 0 then
      F.ReadBuffer(Result[1], F.Size);
  except
    Result := '';
  end;
  F.Free;
end;

procedure TestFixture;
const
  Sha256Abc = 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';
begin
  Check('SHA-256 відповідає відомому вектору abc',
    SystemManifestSha256('abc') = Sha256Abc);

  Check('індекс повертає лише канонічні package ID',
    ParseBazarCachePackageIds(CacheIndexFixture, SelectedIds, ErrorText));
  Check('індекс кешу не стає автоматично складом системи',
    BuildSystemManifestFromIndex(CacheIndexFixture, 1, 'none',
      Copy(SelectedIds, 0, 2), ManifestText, ErrorText) and
      (Pos('package-count=2' + #10, ManifestText) > 0) and
      (Pos('package.1=bazar-0.1.0-1f7f00f' + #10, ManifestText) > 0) and
      (Pos('package.2=fpc-3.3.1-a1739be' + #10, ManifestText) > 0));

  Check('вибраний склад будує перше покоління',
    BuildSystemManifestFromIndex(CacheIndexFixture, 1, 'none', SelectedIds,
      ManifestText, ErrorText));
  Check('перше покоління має previous=none',
    Pos('previous=none' + #10, ManifestText) > 0);
  Check('інвентар містить чотири точні ID з fixture',
    (Pos('package-count=4' + #10, ManifestText) > 0) and
    (Pos('bazar-0.1.0-1f7f00f', ManifestText) > 0) and
    (Pos('fpc-3.3.1-a1739be', ManifestText) > 0) and
    (Pos('hodynnyk-1.0-b9b6ff8', ManifestText) > 0) and
    (Pos('vyshnia-0.1.0-d174955', ManifestText) > 0));

  Check('повторна побудова дає ті самі байти',
    BuildSystemManifestFromIndex(CacheIndexFixture, 1, 'none', SelectedIds,
      RepeatedText, ErrorText) and (RepeatedText = ManifestText));

  ParsedOk := ParseSystemManifest(ManifestText, CacheIndexFixture,
    Parsed, ErrorText);
  Check('маніфест читається назад проти того самого індексу', ParsedOk);
  if ParsedOk then
  begin
    Check('розбір зберігає номер покоління, none та відсортовані ID',
      (Parsed.Generation = 1) and
      (Parsed.PreviousManifestSha256 = 'none') and
      (Length(Parsed.Packages) = 4) and
      (Parsed.Packages[0] = 'bazar-0.1.0-1f7f00f') and
      (Parsed.Packages[1] = 'fpc-3.3.1-a1739be') and
      (Parsed.Packages[2] = 'hodynnyk-1.0-b9b6ff8') and
      (Parsed.Packages[3] = 'vyshnia-0.1.0-d174955'));
    Check('серіалізація після розбору повторює точні байти',
      RenderSystemManifest(Parsed, RepeatedText, ErrorText) and
      (RepeatedText = ManifestText));
  end
  else
  begin
    Check('розбір зберігає номер покоління, none та відсортовані ID', False);
    Check('серіалізація після розбору повторює точні байти', False);
  end;

  PreviousHash := SystemManifestSha256(ManifestText);
  Check('хеш попереднього покоління має 64 малі hex-цифри',
    (Length(PreviousHash) = 64) and
    (PreviousHash = LowerCase(PreviousHash)));

  Check('наступне покоління посилається на SHA-256 точних байтів попереднього',
    BuildSystemManifestFromIndex(CacheIndexFixture, 2, PreviousHash,
      SelectedIds, RepeatedText, ErrorText) and
    (Pos('generation=2' + #10, RepeatedText) > 0) and
    (Pos('previous=' + PreviousHash + #10, RepeatedText) > 0));

  ParsedOk := ParseSystemManifest(RepeatedText, CacheIndexFixture,
    Parsed, ErrorText);
  Check('наступне покоління проходить round-trip із SHA-256 попередника',
    ParsedOk and (Parsed.Generation = 2) and
    (Parsed.PreviousManifestSha256 = PreviousHash) and
    RenderSystemManifest(Parsed, BadText, ErrorText) and
    (BadText = RepeatedText));

  Check('generation 2 не приймає previous=none',
    not BuildSystemManifestFromIndex(CacheIndexFixture, 2, 'none',
      SelectedIds, BadText, ErrorText));
  Check('generation 1 не приймає хеш замість none',
    not BuildSystemManifestFromIndex(CacheIndexFixture, 1, PreviousHash,
      SelectedIds, BadText, ErrorText));
  Check('попередній SHA-256 не приймає uppercase hex',
    not BuildSystemManifestFromIndex(CacheIndexFixture, 2,
      UpperCase(PreviousHash), SelectedIds, BadText, ErrorText));
  Check('попередній SHA-256 не приймає звичайний номер покоління',
    not BuildSystemManifestFromIndex(CacheIndexFixture, 2, '1',
      SelectedIds, BadText, ErrorText));

  if Length(SelectedIds) > 1 then
  begin
    SetLength(SubsetIds, 2);
    SubsetIds[0] := SelectedIds[High(SelectedIds)];
    SubsetIds[1] := SelectedIds[0];
    Check('маніфест будується лише з переданої підмножини',
      BuildSystemManifestFromIndex(CacheIndexFixture, 2, PreviousHash,
        SubsetIds, RepeatedText, ErrorText) and
      (Pos('package-count=2' + #10, RepeatedText) > 0) and
      (Pos('package.1=' + SelectedIds[0] + #10, RepeatedText) > 0) and
      (Pos('package.2=' + SelectedIds[High(SelectedIds)] + #10,
        RepeatedText) > 0));

    SetLength(SubsetIds, 2);
    SubsetIds[0] := SelectedIds[0];
    SubsetIds[1] := SelectedIds[0];
    Check('повтор у виборі встановлених пакетів відхиляється',
      not BuildSystemManifestFromIndex(CacheIndexFixture, 2, PreviousHash,
        SubsetIds, RepeatedText, ErrorText));
  end;

  SetLength(SubsetIds, 1);
  SubsetIds[0] := 'intruder-1.0-deadbee';
  Check('чужий ID у виборі встановлених пакетів відхиляється',
    not BuildSystemManifestFromIndex(CacheIndexFixture, 2, PreviousHash,
      SubsetIds, RepeatedText, ErrorText));

  BadText := ReplaceFirst(ManifestText, 'package.2=', 'package.3=');
  Check('дірка в нумерації package.N відхиляється',
    (BadText <> ManifestText) and
    (not ParseSystemManifest(BadText, CacheIndexFixture, Parsed, ErrorText)) and
    (ErrorText <> ''));

  BadText := ReplaceFirst(ManifestText, 'bazar-0.1.0-1f7f00f',
    'intruder-1.0-deadbee');
  Check('чужий, але синтаксично правильний ID відхиляється',
    (BadText <> ManifestText) and
    (not ParseSystemManifest(BadText, CacheIndexFixture, Parsed, ErrorText)) and
    (Pos('не належить', ErrorText) > 0));

  BadText := ReplaceFirst(RepeatedText, 'previous=' + PreviousHash,
    'previous=ABCDEF');
  Check('маніфест із некоректним predecessor SHA-256 відхиляється',
    (BadText <> RepeatedText) and
    not ParseSystemManifest(BadText, CacheIndexFixture, Parsed, ErrorText));

  Check('повторний ID у cache index відхиляється',
    not BuildSystemManifestFromIndex(CacheIndexFixture +
      'bazar-0.1.0-1f7f00f 1sgik8qc9wc7s5fi1y9j7yizv4hfh6cr.narinfo' + #10,
      1, 'none', SelectedIds, BadText, ErrorText));

  Check('маніфест без завершального LF відхиляється',
    not ParseSystemManifest(Copy(ManifestText, 1,
      Length(ManifestText) - 1), CacheIndexFixture, Parsed, ErrorText));

  BadText := StringOfChar('x', SystemManifestMaxMetadataBytes + 1) + #10;
  Check('надмірний індекс понад 1 MiB відхиляється',
    not ParseBazarCachePackageIds(BadText, SelectedIds, ErrorText));
  Check('надмірний маніфест понад 1 MiB відхиляється',
    not ParseSystemManifest(BadText, CacheIndexFixture, Parsed, ErrorText));
end;

function WriteTextFile(const Path, Value: string): Boolean;
var
  Stream: TFileStream;
begin
  Result := False;
  Stream := nil;
  try
    Stream := TFileStream.Create(Path, fmCreate);
    if Value <> '' then
      Stream.WriteBuffer(Value[1], LongInt(Length(Value)));
    Result := True;
  except
    Result := False;
  end;
  Stream.Free;
end;

procedure TestSelectedCacheSubset;
const
  FirstId = 'bazar-0.1.0-1f7f00f';
  FirstNarInfo = '1sgik8qc9wc7s5fi1y9j7yizv4hfh6cr.narinfo';
  SecondId = 'vyshnia-0.1.0-d174955';
  SecondNarInfo = '129lid6i7s6h6ks9b68rf3mw256w4gj4.narinfo';
var
  Root, NarDir, IndexPath, NarInfoPath, NarPath: string;
  Selection: TSystemPackageIds;
  LocalManifest, LocalError, LocalPreviousHash: string;
  Created: Boolean;
begin
  Root := GetTempFileName(GetTempDir(False), 'wsm-manifest-');
  Created := Root <> '';
  if Created and FileExists(Root) then
    DeleteFile(Root);
  if Created then
    Created := not FileExists(Root) and CreateDir(Root);
  if not Created then
  begin
    Check('тимчасовий кеш для тесту створюється', False);
    Exit;
  end;
  NarDir := IncludeTrailingPathDelimiter(Root) + 'nar';
  if not CreateDir(NarDir) then
  begin
    Check('підкаталог NAR для тесту створюється', False);
    RemoveDir(Root);
    Exit;
  end;

  try
    IndexPath := IncludeTrailingPathDelimiter(Root) + 'index.txt';
    NarInfoPath := IncludeTrailingPathDelimiter(Root) + FirstNarInfo;
    NarPath := IncludeTrailingPathDelimiter(NarDir) + FirstId + '.nar.xz';
    Created := WriteTextFile(IndexPath,
      FirstId + ' ' + FirstNarInfo + #10 +
      SecondId + ' ' + SecondNarInfo + #10) and
      WriteTextFile(NarInfoPath,
        'StorePath: /bazar/' + FirstId + #10 +
        'URL: nar/' + FirstId + '.nar.xz' + #10 +
        'Compression: xz' + #10) and
      WriteTextFile(NarPath, 'fixture archive');
    Check('тимчасовий кеш містить файли лише одного з двох пакетів', Created);
    if not Created then
      Exit;

    SetLength(Selection, 1);
    Selection[0] := FirstId;
    Check('необраний пакет без narinfo/NAR не блокує покоління',
      BuildSystemManifestFromCache(Root, 1, 'none', Selection,
        LocalManifest, LocalError) and
      (Pos('package-count=1' + #10, LocalManifest) > 0) and
      (Pos('package.1=' + FirstId + #10, LocalManifest) > 0));

    LocalPreviousHash := SystemManifestSha256(LocalManifest);
    Selection[0] := SecondId;
    Check('вибраний пакет без narinfo/NAR відхиляється',
      not BuildSystemManifestFromCache(Root, 2, LocalPreviousHash, Selection,
        LocalManifest, LocalError) and (LocalManifest = ''));
  finally
    DeleteFile(NarInfoPath);
    DeleteFile(NarPath);
    DeleteFile(IndexPath);
    RemoveDir(NarDir);
    RemoveDir(Root);
  end;
end;

procedure TestRealCache(const CacheRoot: string);
begin
  CacheIndexText := ReadTextFile(
    IncludeTrailingPathDelimiter(CacheRoot) + 'index.txt');
  ParsedOk := (CacheIndexText <> '') and
    ParseBazarCachePackageIds(CacheIndexText, SelectedIds, ErrorText);
  Check('список ID реального bazar-cache читається', ParsedOk);
  if not ParsedOk or (Length(SelectedIds) = 0) then
    Exit;

  Check('перший маніфест реального кешу будується з явного вибору',
    BuildSystemManifestFromIndex(CacheIndexText, 1, 'none', SelectedIds,
      PreviousManifestText, ErrorText));
  if PreviousManifestText = '' then
  begin
    Check('хеш попереднього маніфесту реального кешу обчислюється', False);
    Exit;
  end;
  PreviousHash := SystemManifestSha256(PreviousManifestText);
  Check('хеш попереднього маніфесту реального кешу обчислюється',
    Length(PreviousHash) = 64);

  if Length(SelectedIds) > 1 then
  begin
    SetLength(SubsetIds, 2);
    SubsetIds[0] := SelectedIds[0];
    SubsetIds[1] := SelectedIds[High(SelectedIds)];
  end
  else
    SubsetIds := SelectedIds;

  Check('реальний кеш перевіряє narinfo і NAR лише вибраних пакетів',
    BuildSystemManifestFromCache(CacheRoot, 2, PreviousHash, SubsetIds,
      ManifestText, ErrorText));
  if ManifestText = '' then
    WriteLn('        ', ErrorText)
  else
  begin
    Check('маніфест реального кеша проходить перевірку проти index.txt',
      ParseSystemManifest(ManifestText, CacheIndexText, Parsed, ErrorText));
    Check('маніфест містить рівно вибрані пакети й SHA-256 попередника',
      (Parsed.Generation = 2) and
      (Parsed.PreviousManifestSha256 = PreviousHash) and
      (Length(Parsed.Packages) = Length(SubsetIds)));
    Check('реальний кеш відтворюється тим самим вибором',
      BuildSystemManifestFromIndex(CacheIndexText, 2, PreviousHash,
        SubsetIds, RepeatedText, ErrorText) and
      (RepeatedText = ManifestText));
  end;
end;

begin
  Checks := 0;
  Failures := 0;
  TestFixture;
  TestSelectedCacheSubset;

  if ParamCount > 1 then
  begin
    WriteLn(StdErr, 'usage: wsm-system-manifest-selftest [bazar-cache-directory]');
    Halt(2);
  end;
  if ParamCount = 1 then
    TestRealCache(ParamStr(1));

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Failures]));
  if Failures > 0 then
    Halt(1);
  WriteLn('WSM_SYSTEM_MANIFEST_SELFTEST_OK');
end.
