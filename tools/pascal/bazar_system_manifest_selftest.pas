{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Self-tests for the Bazar system generation manifest. }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program bazar_system_manifest_selftest;

uses
  SysUtils, Classes, bazar_system_manifest, cwstring, wsm_utf8_locale;

const
  FixtureIndex =
    'bazar-0.1.0-1f7f00f 1sgik8qc9wc7s5fi1y9j7yizv4hfh6cr.narinfo' + #10 +
    'vyshnia-0.1.0-a1b3fb3 1sc03mxdyinwimnj60zfpqlj6qgb7my4.narinfo' + #10 +
    'hodynnyk-1.0-b9b6ff8 0zzgjps6wax0cjzw13l66gyas7zp9vag.narinfo' + #10 +
    'fpc-3.3.1-a1739be 0ifg9ssihj4yv47xpkymczfwf5ishw8k.narinfo' + #10;

var
  Checks, Failures, I: LongInt;
  IndexText, ManifestText, RebuiltText, BadText, ErrorText, IndexPath: string;
  HwText, HwBlock, HwDigest: string;
  Manifest, HwManifest: TSystemManifest;
  Hw: TSystemHw;
  PackageIds: TSystemPackageIds;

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

function ReadTextFile(const Path: string; var Text: string): Boolean;
var
  Stream: TFileStream;
begin
  ReadTextFile := False;
  Text := '';
  if (Path = '') or not FileExists(Path) then
    Exit;
  { У FPC mode немає try..finally (#3417): потік звільняється на кожному шляху. }
  Stream := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  if Stream.Size > 1024 * 1024 then
  begin
    Stream.Free;
    Exit;
  end;
  SetLength(Text, Stream.Size);
  if Stream.Size > 0 then
    Stream.ReadBuffer(Text[1], Stream.Size);
  Stream.Free;
  ReadTextFile := True;
end;

function ReplaceOnce(const Source, OldValue, NewValue: string): string;
var
  At: SizeInt;
begin
  At := Pos(OldValue, Source);
  if At = 0 then
    Exit(Source);
  ReplaceOnce := Copy(Source, 1, At - 1) + NewValue +
    Copy(Source, At + Length(OldValue), MaxInt);
end;

function ParseRejects(const Text: string): Boolean;
var
  Parsed: TSystemManifest;
  Problem: string;
begin
  ParseRejects := not BazarSystemManifestParse(Text, IndexText, Parsed, Problem);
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
    BazarSystemManifestBuild(IndexText, 2, 1, True, ManifestText, ErrorText));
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
  Check('rebuilding the same input is byte-for-byte deterministic',
    BazarSystemManifestBuild(IndexText, 2, 1, True, RebuiltText, ErrorText) and
    (RebuiltText = ManifestText));
  Check('first generation omits previous link',
    BazarSystemManifestBuild(IndexText, 1, 0, False, RebuiltText, ErrorText) and
    (Pos('previous=none' + #10, RebuiltText) > 0));
  Check('same generation cannot be its own previous generation',
    not BazarSystemManifestBuild(IndexText, 2, 2, True, RebuiltText, ErrorText));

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

  { --- блок заліза (ADR 0050): hw.* + hw-digest --- }
  Check('manifest без блоку hw не має HasHw',
    BazarSystemManifestParse(ManifestText, IndexText, HwManifest, ErrorText) and
    not HwManifest.HasHw);

  Hw.CpuLevel := 2;
  Hw.Screen := '1920x1080';
  Hw.MemoryMib := 8192;
  Hw.Board := 'x86_64-generic';
  SetLength(Hw.Devices, 1);
  SetLength(Hw.Drivers, 1);
  Hw.Devices[0] := 'pci:8086:1234';
  Hw.Drivers[0] := 'wsm.kernel_hw';
  Hw.BlockText := '';
  Hw.Digest := '';
  Check('канонічний блок hw збирається',
    BazarSystemHwBlockBuild(Hw, HwBlock, ErrorText));
  HwDigest := BazarSystemHwBlockDigest(HwBlock);
  Check('digest блоку hw має вигляд sha256:<64 hex>',
    (Length(HwDigest) = 71) and (Copy(HwDigest, 1, 7) = 'sha256:'));

  HwText := ManifestText + HwBlock + 'hw-digest=' + HwDigest + #10;
  Check('маніфест із блоком hw розбирається',
    BazarSystemManifestParse(HwText, IndexText, HwManifest, ErrorText));
  Check('HasHw і поля заліза прочитані',
    HwManifest.HasHw and (HwManifest.Hw.CpuLevel = 2) and
    (HwManifest.Hw.Screen = '1920x1080') and
    (HwManifest.Hw.MemoryMib = 8192) and
    (HwManifest.Hw.Board = 'x86_64-generic') and
    (Length(HwManifest.Hw.Devices) = 1) and
    (HwManifest.Hw.Devices[0] = 'pci:8086:1234') and
    (HwManifest.Hw.Drivers[0] = 'wsm.kernel_hw'));
  Check('hw-digest зберігся',
    HwManifest.Hw.Digest = HwDigest);
  { Раніші перевірки могли зіпсувати PackageIds — беремо індекс знову. }
  Check('індекс знову розбирається для запису',
    BazarCacheIndexParse(IndexText, PackageIds, ErrorText));
  Check('запис із блоком hw повертає той самий текст',
    BazarSystemManifestSerialize(HwManifest, PackageIds, RebuiltText,
      ErrorText) and (RebuiltText = HwText));

  Check('хибний hw-digest відхиляється',
    ParseRejects(ManifestText + HwBlock +
      'hw-digest=sha256:' + StringOfChar('0', 64) + #10));
  Check('блок hw без hw-digest відхиляється',
    ParseRejects(ManifestText + HwBlock));
  Check('hw-digest без блоку hw відхиляється',
    ParseRejects(ManifestText + 'hw-digest=' + HwDigest + #10));
  Check('неканонічний порядок у блоці hw відхиляється',
    ParseRejects(ManifestText +
      ReplaceOnce(HwBlock, 'hw.cpu-level=v2' + #10 + 'hw.screen=1920x1080' + #10,
        'hw.screen=1920x1080' + #10 + 'hw.cpu-level=v2' + #10) +
      'hw-digest=' + HwDigest + #10));
  Check('hw.device.1 без hw.driver.1 відхиляється',
    ParseRejects(ManifestText +
      ReplaceOnce(HwBlock, 'hw.driver.1=wsm.kernel_hw' + #10, '') +
      'hw-digest=' + HwDigest + #10));
  Check('hw.device.2 за межами hw.count відхиляється',
    ParseRejects(HwText + 'hw.device.2=pci:8086:5678' + #10));
  Check('hw.screen=100x100 відхиляється',
    ParseRejects(ManifestText +
      ReplaceOnce(HwBlock, 'hw.screen=1920x1080', 'hw.screen=100x100') +
      'hw-digest=' + HwDigest + #10));

  Hw.CpuLevel := 0;
  Hw.Screen := '';
  Hw.MemoryMib := 0;
  Hw.Board := '';
  SetLength(Hw.Devices, 0);
  SetLength(Hw.Drivers, 0);
  Check('порожній блок hw не збирається',
    not BazarSystemHwBlockBuild(Hw, HwBlock, ErrorText));

  WriteLn;
  WriteLn('Bazar system manifest: ', Checks, ' checks, ', Failures, ' failures');
  if Failures > 0 then
    Halt(1);
end.
