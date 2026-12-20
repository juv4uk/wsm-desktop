{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$codepage KOI8-U}{$ENDIF}
program bazar_manifest_selftest;

uses
  SysUtils, bazar_manifest;

const
  CacheIndex =
    'bazar-0.1.0-1f7f00f 1sgik8qc9wc7s5fi1y9j7yizv4hfh6cr.narinfo' + #10 +
    'vyshnia-0.1.0-d174955 129lid6i7s6h6ks9b68rf3mw256w4gj4.narinfo' + #10 +
    'hodynnyk-1.0-b9b6ff8 0zzgjps6wax0cjzw13l66gyas7zp9vag.narinfo' + #10 +
    'fpc-3.3.1-a1739be 0ifg9ssihj4yv47xpkymczfwf5ishw8k.narinfo' + #10 +
    'kernel-0.1.0-3c5f803 16pxq3j6s1dxvqf62nb7agq7zy43zqcl.narinfo' + #10;

var
  Total, Failed: Integer;
  Manifest, Parsed, BadManifest: TBazarManifest;
  SelectedPackages, SubsetPackages: array of string;
  Text, BadText, ErrorText, ParentHash: string;

procedure Check(const Name: string; Condition: Boolean);
begin
  Inc(Total);
  if Condition then
    WriteLn('ok    ', Name)
  else
  begin
    WriteLn('FAIL  ', Name);
    Inc(Failed);
  end;
end;

function FindNarInfo(const Value: TBazarManifest;
  const PackageId: string): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to Value.PackageCount - 1 do
    if Value.Packages[I].Id = PackageId then
      Exit(Value.Packages[I].NarInfo);
end;

begin
  Total := 0;
  Failed := 0;

  SetLength(SubsetPackages, 2);
  SubsetPackages[0] := 'vyshnia-0.1.0-d174955';
  SubsetPackages[1] := 'bazar-0.1.0-1f7f00f';
  Check('ман╕фест м╕стить лише явно вибрану п╕дмножину',
    BazarManifestFromIndex(CacheIndex, 1, 'none', SubsetPackages,
      Parsed, ErrorText) and
    (Parsed.PackageCount = 2) and
    (Parsed.Packages[0].Id = 'bazar-0.1.0-1f7f00f') and
    (Parsed.Packages[1].Id = 'vyshnia-0.1.0-d174955'));

  SubsetPackages[1] := SubsetPackages[0];
  Check('повторний ID у списку вибору в╕дхиля╓ться',
    not BazarManifestFromIndex(CacheIndex, 1, 'none', SubsetPackages,
      Parsed, ErrorText));
  SetLength(SubsetPackages, 1);
  SubsetPackages[0] := 'intruder-1.0-deadbee';
  Check('ID, якого нема╓ в index.txt, в╕дхиля╓ться',
    not BazarManifestFromIndex(CacheIndex, 1, 'none', SubsetPackages,
      Parsed, ErrorText));
  SetLength(SubsetPackages, 0);
  Check('порожн╕й список вибору в╕дхиля╓ться',
    not BazarManifestFromIndex(CacheIndex, 1, 'none', SubsetPackages,
      Parsed, ErrorText));

  SetLength(SelectedPackages, 5);
  SelectedPackages[0] := 'vyshnia-0.1.0-d174955';
  SelectedPackages[1] := 'bazar-0.1.0-1f7f00f';
  SelectedPackages[2] := 'kernel-0.1.0-3c5f803';
  SelectedPackages[3] := 'fpc-3.3.1-a1739be';
  SelectedPackages[4] := 'hodynnyk-1.0-b9b6ff8';
  Check('явний список вибору буду╓ перше покол╕ння',
    BazarManifestFromIndex(CacheIndex, 1, 'none', SelectedPackages,
      Manifest, ErrorText));
  Check('ман╕фест м╕стить лише п''ять явно вибраних пакет╕в',
    Manifest.PackageCount = 5);
  BadText := '';
  BadManifest := Manifest;
  BadManifest.Packages[1].NarInfo := BadManifest.Packages[0].NarInfo;
  ErrorText := '';
  Check('сер╕ал╕затор в╕дхиля╓ повторне narinfo',
    not BazarManifestRender(BadManifest, BadText, ErrorText));
  Check('пакети впорядкован╕ за точним ID',
    (Manifest.Packages[0].Id = 'bazar-0.1.0-1f7f00f') and
    (Manifest.Packages[1].Id = 'fpc-3.3.1-a1739be') and
    (Manifest.Packages[2].Id = 'hodynnyk-1.0-b9b6ff8') and
    (Manifest.Packages[3].Id = 'kernel-0.1.0-3c5f803') and
    (Manifest.Packages[4].Id = 'vyshnia-0.1.0-d174955'));
  Check('ядро збер╕га╓ться як окремий пакет Bazar',
    (Manifest.PackageCount = 5) and
    (Manifest.Packages[3].Id = 'kernel-0.1.0-3c5f803') and
    (Manifest.Packages[3].NarInfo =
      '16pxq3j6s1dxvqf62nb7agq7zy43zqcl.narinfo'));
  Check('narinfo зв''язаний ╕з точним ID кожного пакета',
    (FindNarInfo(Manifest, 'bazar-0.1.0-1f7f00f') =
      '1sgik8qc9wc7s5fi1y9j7yizv4hfh6cr.narinfo') and
    (FindNarInfo(Manifest, 'fpc-3.3.1-a1739be') =
      '0ifg9ssihj4yv47xpkymczfwf5ishw8k.narinfo') and
    (FindNarInfo(Manifest, 'hodynnyk-1.0-b9b6ff8') =
      '0zzgjps6wax0cjzw13l66gyas7zp9vag.narinfo') and
    (FindNarInfo(Manifest, 'kernel-0.1.0-3c5f803') =
      '16pxq3j6s1dxvqf62nb7agq7zy43zqcl.narinfo') and
    (FindNarInfo(Manifest, 'vyshnia-0.1.0-d174955') =
      '129lid6i7s6h6ks9b68rf3mw256w4gj4.narinfo'));

  ErrorText := '';
  Check('побудова канон╕чного тексту',
    BazarManifestRender(Manifest, Text, ErrorText));
  ErrorText := '';
  Check('розб╕р щойно створеного ман╕фесту',
    BazarManifestParse(Text, Parsed, ErrorText));
  Check('повтор збер╕га╓ покол╕ння, ID ╕ narinfo',
    (Parsed.Generation = Manifest.Generation) and
    (Parsed.PackageCount = Manifest.PackageCount) and
    (Parsed.Packages[0].Id = Manifest.Packages[0].Id) and
    (Parsed.Packages[0].NarInfo = Manifest.Packages[0].NarInfo));

  BadText := StringReplace(Text, 'package.2=', 'package.5=', []);
  ErrorText := '';
  Check('д╕рка в package.N в╕дхиля╓ться',
    not BazarManifestParse(BadText, Parsed, ErrorText));

  BadText := StringReplace(CacheIndex,
    'vyshnia-0.1.0-d174955 129lid6i7s6h6ks9b68rf3mw256w4gj4.narinfo',
    'vyshnia-0.1.0-d174955 1sgik8qc9wc7s5fi1y9j7yizv4hfh6cr.narinfo', []);
  ErrorText := '';
  Check('╕ндекс в╕дхиля╓ сп╕льне narinfo для р╕зних ID',
    not BazarManifestFromIndex(BadText, 1, 'none', SelectedPackages,
      Manifest, ErrorText));

  BadText := StringReplace(Text,
    'package.1=bazar-0.1.0-1f7f00f', 'package.1=foreign-id', []);
  ErrorText := '';
  Check('чужий або некоректний ID в╕дхиля╓ться',
    not BazarManifestParse(BadText, Parsed, ErrorText));

  BadText := StringReplace(Text, 'narinfo.2=', 'narinfo.1=', []);
  ErrorText := '';
  Check('повторний ╕ндекс narinfo в╕дхиля╓ться',
    not BazarManifestParse(BadText, Parsed, ErrorText));

  BadText := StringReplace(Text,
    'package.1=bazar-0.1.0-1f7f00f',
    'package.1=fpc-3.3.1-a1739be', []);
  ErrorText := '';
  Check('неканон╕чний порядок пакет╕в в╕дхиля╓ться',
    not BazarManifestParse(BadText, Parsed, ErrorText));

  BadText := StringReplace(Text,
    'generation=1', 'generation=9223372036854775808', []);
  ErrorText := '';
  Check('переповнення покол╕ння в╕дхиля╓ться',
    not BazarManifestParse(BadText, Parsed, ErrorText));

  BadText := Copy(Text, 1, Length(Text) - 1);
  ErrorText := '';
  Check('в╕дсутн╕й завершальний LF в╕дхиля╓ться',
    not BazarManifestParse(BadText, Parsed, ErrorText));

  BadText := StringReplace(Text,
    'previous=none', 'previous=' + StringOfChar('a', 64), []);
  ErrorText := '';
  Check('перше покол╕ння не може мати попередника',
    not BazarManifestParse(BadText, Parsed, ErrorText));

  ParentHash := StringOfChar('a', 64);
  ErrorText := '';
  Check('наступне покол╕ння прийма╓ повний SHA-256 попередника',
    BazarManifestFromIndex(CacheIndex, 2, ParentHash, SelectedPackages,
      Manifest, ErrorText));
  ErrorText := '';
  Check('друге покол╕ння сер╕ал╕зу╓ться та розбира╓ться',
    BazarManifestRender(Manifest, BadText, ErrorText) and
    BazarManifestParse(BadText, Parsed, ErrorText) and
    (Parsed.Generation = 2) and (Parsed.Previous = ParentHash));

  ErrorText := '';
  Check('роз╕рване посилання попередника в╕дхиля╓ться',
    not BazarManifestFromIndex(CacheIndex, 2, 'deadbeef', SelectedPackages,
      Manifest, ErrorText));

  BadText := CacheIndex +
    'bazar-0.1.0-1f7f00f 1sgik8qc9wc7s5fi1y9j7yizv4hfh6cr.narinfo' + #10;
  ErrorText := '';
  Check('повторний ID у cache index в╕дхиля╓ться',
    not BazarManifestFromIndex(BadText, 1, 'none', SelectedPackages,
      Manifest, ErrorText));

  BadText := 'foreign-id not-a-narinfo' + #10;
  ErrorText := '';
  Check('╕ндекс не прийма╓ сторонн╕й ID або дов╕льний шлях',
    not BazarManifestFromIndex(BadText, 1, 'none', SelectedPackages,
      Manifest, ErrorText));

  if Failed <> 0 then
    Halt(1);
  WriteLn('Bazar manifest self-test: ', Total, ' перев╕рок пройдено.');
end.
