{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program bazar_manifest_selftest;

uses
  SysUtils, bazar_manifest, cwstring, wsm_utf8_locale;

const
  CacheIndex =
    'bazar-0.1.0-1f7f00f 1sgik8qc9wc7s5fi1y9j7yizv4hfh6cr.narinfo' + #10 +
    'vyshnia-0.1.0-d174955 129lid6i7s6h6ks9b68rf3mw256w4gj4.narinfo' + #10 +
    'hodynnyk-1.0-b9b6ff8 0zzgjps6wax0cjzw13l66gyas7zp9vag.narinfo' + #10 +
    'fpc-3.3.1-a1739be 0ifg9ssihj4yv47xpkymczfwf5ishw8k.narinfo' + #10 +
    'kernel-0.1.0-3c5f803 16pxq3j6s1dxvqf62nb7agq7zy43zqcl.narinfo' + #10;

var
  Total, Failed: LongInt;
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
  I: LongInt;
begin
  FindNarInfo := '';
  for I := 0 to Value.PackageCount - 1 do
    if Value.Packages[I].Id = PackageId then
      begin FindNarInfo := Value.Packages[I].NarInfo; Exit; end;
end;

begin
  Total := 0;
  Failed := 0;

  SetLength(SubsetPackages, 2);
  SubsetPackages[0] := 'vyshnia-0.1.0-d174955';
  SubsetPackages[1] := 'bazar-0.1.0-1f7f00f';
  Check('маніфест містить лише явно вибрану підмножину',
    BazarManifestFromIndex(CacheIndex, 1, 'none', SubsetPackages,
      Parsed, ErrorText) and
    (Parsed.PackageCount = 2) and
    (Parsed.Packages[0].Id = 'bazar-0.1.0-1f7f00f') and
    (Parsed.Packages[1].Id = 'vyshnia-0.1.0-d174955'));

  SubsetPackages[1] := SubsetPackages[0];
  Check('повторний ID у списку вибору відхиляється',
    not BazarManifestFromIndex(CacheIndex, 1, 'none', SubsetPackages,
      Parsed, ErrorText));
  SetLength(SubsetPackages, 1);
  SubsetPackages[0] := 'intruder-1.0-deadbee';
  Check('ID, якого немає в index.txt, відхиляється',
    not BazarManifestFromIndex(CacheIndex, 1, 'none', SubsetPackages,
      Parsed, ErrorText));
  SetLength(SubsetPackages, 0);
  Check('порожній список вибору відхиляється',
    not BazarManifestFromIndex(CacheIndex, 1, 'none', SubsetPackages,
      Parsed, ErrorText));

  SetLength(SelectedPackages, 5);
  SelectedPackages[0] := 'vyshnia-0.1.0-d174955';
  SelectedPackages[1] := 'bazar-0.1.0-1f7f00f';
  SelectedPackages[2] := 'kernel-0.1.0-3c5f803';
  SelectedPackages[3] := 'fpc-3.3.1-a1739be';
  SelectedPackages[4] := 'hodynnyk-1.0-b9b6ff8';
  Check('явний список вибору будує перше покоління',
    BazarManifestFromIndex(CacheIndex, 1, 'none', SelectedPackages,
      Manifest, ErrorText));
  Check('маніфест містить лише п''ять явно вибраних пакетів',
    Manifest.PackageCount = 5);
  BadText := '';
  BadManifest := Manifest;
  BadManifest.Packages[1].NarInfo := BadManifest.Packages[0].NarInfo;
  ErrorText := '';
  Check('серіалізатор відхиляє повторне narinfo',
    not BazarManifestRender(BadManifest, BadText, ErrorText));
  Check('пакети впорядковані за точним ID',
    (Manifest.Packages[0].Id = 'bazar-0.1.0-1f7f00f') and
    (Manifest.Packages[1].Id = 'fpc-3.3.1-a1739be') and
    (Manifest.Packages[2].Id = 'hodynnyk-1.0-b9b6ff8') and
    (Manifest.Packages[3].Id = 'kernel-0.1.0-3c5f803') and
    (Manifest.Packages[4].Id = 'vyshnia-0.1.0-d174955'));
  Check('ядро зберігається як окремий пакет Bazar',
    (Manifest.PackageCount = 5) and
    (Manifest.Packages[3].Id = 'kernel-0.1.0-3c5f803') and
    (Manifest.Packages[3].NarInfo =
      '16pxq3j6s1dxvqf62nb7agq7zy43zqcl.narinfo'));
  Check('narinfo зв''язаний із точним ID кожного пакета',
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
  Check('побудова канонічного тексту',
    BazarManifestRender(Manifest, Text, ErrorText));
  ErrorText := '';
  Check('розбір щойно створеного маніфесту',
    BazarManifestParse(Text, Parsed, ErrorText));
  Check('повтор зберігає покоління, ID і narinfo',
    (Parsed.Generation = Manifest.Generation) and
    (Parsed.PackageCount = Manifest.PackageCount) and
    (Parsed.Packages[0].Id = Manifest.Packages[0].Id) and
    (Parsed.Packages[0].NarInfo = Manifest.Packages[0].NarInfo));

  BadText := StringReplace(Text, 'package.2=', 'package.5=', []);
  ErrorText := '';
  Check('дірка в package.N відхиляється',
    not BazarManifestParse(BadText, Parsed, ErrorText));

  BadText := StringReplace(CacheIndex,
    'vyshnia-0.1.0-d174955 129lid6i7s6h6ks9b68rf3mw256w4gj4.narinfo',
    'vyshnia-0.1.0-d174955 1sgik8qc9wc7s5fi1y9j7yizv4hfh6cr.narinfo', []);
  ErrorText := '';
  Check('індекс відхиляє спільне narinfo для різних ID',
    not BazarManifestFromIndex(BadText, 1, 'none', SelectedPackages,
      Manifest, ErrorText));

  BadText := StringReplace(Text,
    'package.1=bazar-0.1.0-1f7f00f', 'package.1=foreign-id', []);
  ErrorText := '';
  Check('чужий або некоректний ID відхиляється',
    not BazarManifestParse(BadText, Parsed, ErrorText));

  BadText := StringReplace(Text, 'narinfo.2=', 'narinfo.1=', []);
  ErrorText := '';
  Check('повторний індекс narinfo відхиляється',
    not BazarManifestParse(BadText, Parsed, ErrorText));

  BadText := StringReplace(Text,
    'package.1=bazar-0.1.0-1f7f00f',
    'package.1=fpc-3.3.1-a1739be', []);
  ErrorText := '';
  Check('неканонічний порядок пакетів відхиляється',
    not BazarManifestParse(BadText, Parsed, ErrorText));

  BadText := StringReplace(Text,
    'generation=1', 'generation=9223372036854775808', []);
  ErrorText := '';
  Check('переповнення покоління відхиляється',
    not BazarManifestParse(BadText, Parsed, ErrorText));

  BadText := Copy(Text, 1, Length(Text) - 1);
  ErrorText := '';
  Check('відсутній завершальний LF відхиляється',
    not BazarManifestParse(BadText, Parsed, ErrorText));

  BadText := StringReplace(Text,
    'previous=none', 'previous=' + StringOfChar('a', 64), []);
  ErrorText := '';
  Check('перше покоління не може мати попередника',
    not BazarManifestParse(BadText, Parsed, ErrorText));

  ParentHash := StringOfChar('a', 64);
  ErrorText := '';
  Check('наступне покоління приймає повний SHA-256 попередника',
    BazarManifestFromIndex(CacheIndex, 2, ParentHash, SelectedPackages,
      Manifest, ErrorText));
  ErrorText := '';
  Check('друге покоління серіалізується та розбирається',
    BazarManifestRender(Manifest, BadText, ErrorText) and
    BazarManifestParse(BadText, Parsed, ErrorText) and
    (Parsed.Generation = 2) and (Parsed.Previous = ParentHash));

  ErrorText := '';
  Check('розірване посилання попередника відхиляється',
    not BazarManifestFromIndex(CacheIndex, 2, 'deadbeef', SelectedPackages,
      Manifest, ErrorText));

  BadText := CacheIndex +
    'bazar-0.1.0-1f7f00f 1sgik8qc9wc7s5fi1y9j7yizv4hfh6cr.narinfo' + #10;
  ErrorText := '';
  Check('повторний ID у cache index відхиляється',
    not BazarManifestFromIndex(BadText, 1, 'none', SelectedPackages,
      Manifest, ErrorText));

  BadText := 'foreign-id not-a-narinfo' + #10;
  ErrorText := '';
  Check('індекс не приймає сторонній ID або довільний шлях',
    not BazarManifestFromIndex(BadText, 1, 'none', SelectedPackages,
      Manifest, ErrorText));

  if Failed <> 0 then
    Halt(1);
  WriteLn('Bazar manifest self-test: ', Total, ' перевірок пройдено.');
end.
