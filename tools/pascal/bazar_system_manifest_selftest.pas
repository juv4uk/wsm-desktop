{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Self-tests for the Bazar system generation manifest. }
{$mode objfpc}{$H+}
program bazar_system_manifest_selftest;

uses
  SysUtils, Classes, bazar_system_manifest;

const
  FixtureIndex =
    'bazar-0.1.0-1f7f00f 1sgik8qc9wc7s5fi1y9j7yizv4hfh6cr.narinfo' + #10 +
    'vyshnia-0.1.0-a1b3fb3 1sc03mxdyinwimnj60zfpqlj6qgb7my4.narinfo' + #10 +
    'hodynnyk-1.0-b9b6ff8 0zzgjps6wax0cjzw13l66gyas7zp9vag.narinfo' + #10 +
    'fpc-3.3.1-a1739be 0ifg9ssihj4yv47xpkymczfwf5ishw8k.narinfo' + #10;

var
  Checks, Failures, I: LongInt;
  IndexText, ManifestText, RebuiltText, BadText, ErrorText, IndexPath: string;
  Manifest, SelectedManifest: TSystemManifest;
  PackageIds, SelectedIds: TSystemPackageIds;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Checks);
  if Condition then
    WriteLn('PASS: ', Name)
  else
  begin
    Inc(Failures);
    WriteLn(StdErr, 'FAIL: ', Name);
  end;
end;

function ReadTextFile(const Path: string; out Text: string): Boolean;
var
  Stream: TFileStream;
begin
  Result := False;
  Text := '';
  if (Path = '') or not FileExists(Path) then
    Exit;
  Stream := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  try
    if Stream.Size > 1024 * 1024 then
      Exit;
    SetLength(Text, Stream.Size);
    if Stream.Size > 0 then
      Stream.ReadBuffer(Text[1], Stream.Size);
    Result := True;
  finally
    Stream.Free;
  end;
end;

function ReplaceOnce(const Source, OldValue, NewValue: string): string;
var
  At: SizeInt;
begin
  At := Pos(OldValue, Source);
  if At = 0 then
    Exit(Source);
  Result := Copy(Source, 1, At - 1) + NewValue +
    Copy(Source, At + Length(OldValue), MaxInt);
end;

function ParseRejects(const Text: string): Boolean;
var
  Parsed: TSystemManifest;
  Problem: string;
begin
  Result := not BazarSystemManifestParse(Text, IndexText, Parsed, Problem);
end;

begin
  Checks := 0;
  Failures := 0;
  IndexText := FixtureIndex;
  if ParamCount > 1 then
  begin
    WriteLn(StdErr, 'usage: bazar-system-manifest-selftest [bazar-cache/index.txt]');
    Halt(2);
  end;
  if ParamCount = 1 then
  begin
    IndexPath := ParamStr(1);
    if not ReadTextFile(IndexPath, IndexText) then
    begin
      WriteLn(StdErr, 'не вдалося прочитати index.txt: ', IndexPath);
      Halt(2);
    end;
  end;

  Check('cache index parses and yields package IDs',
    BazarCacheIndexParse(IndexText, PackageIds, ErrorText));
  if Length(PackageIds) = 0 then
  begin
    WriteLn(StdErr, 'index fixture has no packages: ', ErrorText);
    Halt(2);
  end;

  Check('manifest builds from the exact cache index',
    BazarSystemManifestBuild(IndexText, 2, 1, True, PackageIds, ManifestText, ErrorText));
  if ManifestText = '' then
  begin
    WriteLn(StdErr, 'manifest build failed: ', ErrorText);
    Halt(2);
  end;

  Check('manifest parses against the same cache index',
    BazarSystemManifestParse(ManifestText, IndexText, Manifest, ErrorText));
  Check('generation and previous-generation link survive parsing',
    (Manifest.Generation = 2) and Manifest.HasPrevious and
    (Manifest.PreviousGeneration = 1));
  Check('every cache package is recorded in stable index order',
    Length(Manifest.PackageIds) = Length(PackageIds));
  if Length(Manifest.PackageIds) = Length(PackageIds) then
  begin
    for I := 0 to Length(PackageIds) - 1 do
      Check('package order ' + IntToStr(I + 1),
        Manifest.PackageIds[I] = PackageIds[I]);
  end;

  Check('parsed manifest serializes back to identical bytes',
    BazarSystemManifestSerialize(Manifest, PackageIds, RebuiltText, ErrorText) and
    (RebuiltText = ManifestText));

  SetLength(SelectedIds, 1);
  SelectedIds[0] := PackageIds[High(PackageIds)];
  Check('builder accepts an exact installed-package selection',
    BazarSystemManifestBuild(IndexText, 3, 2, True, SelectedIds,
      RebuiltText, ErrorText));
  Check('single-package selection does not absorb cache-only packages',
    BazarSystemManifestParse(RebuiltText, IndexText, SelectedManifest, ErrorText) and
    (Length(SelectedManifest.PackageIds) = 1) and
    (SelectedManifest.PackageIds[0] = SelectedIds[0]));

  if Length(PackageIds) > 1 then
  begin
    SetLength(SelectedIds, 2);
    SelectedIds[0] := PackageIds[1];
    SelectedIds[1] := PackageIds[0];
    Check('subset order is canonicalized to cache-index order',
      BazarSystemManifestBuild(IndexText, 3, 2, True, SelectedIds,
        RebuiltText, ErrorText) and
      BazarSystemManifestParse(RebuiltText, IndexText, SelectedManifest, ErrorText) and
      (Length(SelectedManifest.PackageIds) = 2) and
      (SelectedManifest.PackageIds[0] = PackageIds[0]) and
      (SelectedManifest.PackageIds[1] = PackageIds[1]));
    SelectedIds[1] := SelectedIds[0];
    Check('duplicate IDs in the installed selection are rejected',
      not BazarSystemManifestBuild(IndexText, 3, 2, True, SelectedIds,
        RebuiltText, ErrorText));
  end;

  SetLength(SelectedIds, 1);
  SelectedIds[0] := 'foreign-1.0-abcdef0';
  Check('foreign IDs are rejected before manifest serialization',
    not BazarSystemManifestBuild(IndexText, 3, 2, True, SelectedIds,
      RebuiltText, ErrorText));
  Check('rebuilding the same input is byte-for-byte deterministic',
    BazarSystemManifestBuild(IndexText, 2, 1, True, PackageIds, RebuiltText, ErrorText) and
    (RebuiltText = ManifestText));
  Check('first generation omits previous link',
    BazarSystemManifestBuild(IndexText, 1, 0, False, PackageIds, RebuiltText, ErrorText) and
    (Pos('previous=none' + #10, RebuiltText) > 0));
  Check('same generation cannot be its own previous generation',
    not BazarSystemManifestBuild(IndexText, 2, 2, True, PackageIds, RebuiltText, ErrorText));

  if Length(PackageIds) > 1 then
    BadText := ReplaceOnce(ManifestText,
      'package.2=' + PackageIds[1], '')
  else
    BadText := ReplaceOnce(ManifestText,
      'package.1=' + PackageIds[0], '');
  Check('a hole in package.N numbering is rejected',
    (BadText <> ManifestText) and ParseRejects(BadText));

  if Length(PackageIds) > 1 then
    BadText := ReplaceOnce(ManifestText,
      'package.2=' + PackageIds[1], 'package.2=' + PackageIds[0])
  else
  begin
    BadText := ReplaceOnce(ManifestText, 'package.count=1' + #10,
      'package.count=2' + #10);
    BadText := BadText + 'package.2=' + PackageIds[0] + #10;
  end;
  Check('a repeated package ID is rejected',
    (BadText <> ManifestText) and ParseRejects(BadText));

  BadText := ReplaceOnce(ManifestText,
    'package.1=' + PackageIds[0], 'package.1=foreign-1.0-abcdef0');
  Check('a well-formed but foreign package ID is rejected',
    (BadText <> ManifestText) and ParseRejects(BadText));

  Check('a duplicate manifest key is rejected',
    ParseRejects(ManifestText + 'generation=2' + #10));
  BadText := ReplaceOnce(ManifestText, 'previous=1' + #10, 'previous=2' + #10);
  Check('a non-previous generation link is rejected',
    (BadText <> ManifestText) and ParseRejects(BadText));

  Check('a duplicate cache-index entry is rejected',
    not BazarCacheIndexParse(IndexText + Copy(IndexText, 1,
      Pos(#10, IndexText)), PackageIds, ErrorText));
  Check('an invalid narinfo filename in the cache index is rejected',
    not BazarCacheIndexParse(
      'demo-1.0-0123456 ../escape.narinfo' + #10, PackageIds, ErrorText));

  WriteLn;
  WriteLn('Bazar system manifest: ', Checks, ' checks, ', Failures, ' failures');
  if Failures > 0 then
    Halt(1);
end.
