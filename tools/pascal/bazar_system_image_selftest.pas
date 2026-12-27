{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Образ системи з покоління (ADR 0049, крок 2; #3530): тека кешу з system.manifest,
  index.txt і narinfo у тимчасовій теці. Перевіряє: план із маніфеста детермінований,
  хибний маніфест, чужий ID, відсутній narinfo й хибна згода відхиляються до запису,
  план нічого не пише, а з правильною згодою образ справді з'являється. Нічого поза
  TMP не чіпає. }
program bazar_system_image_selftest;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

uses
  SysUtils, Classes, bazar_sha256, bazar_nar, bazar_narinfo, bazar_system_manifest,
  bazar_install_plan, bazar_system_image, cwstring, wsm_utf8_locale;

const
  { Найменший образ, який приймає план для UEFI: 12 МіБ кореня + 512 МіБ ESP + 1 МіБ. }
  TestDiskMib = 12 * 1024 + 513;
  TestIdentity = 'image-uuid:selftest-0001';
  { Факти машини (ADR 0050, п.3): /proc/cpuinfo рівня v3 і /proc/meminfo.
    HwReportConfirmed у плані - наслідок звірки з ними, не обіцянка. }
  TestCpuFlags = 'sse2 lm cx16 lahf_lm popcnt pni ssse3 sse4_1 sse4_2 ' +
    'avx avx2 bmi1 bmi2 f16c fma abm movbe xsave';
  TestCpuInfo = 'processor'#9': 0'#10'flags'#9#9': ' + TestCpuFlags + #10#10;
  TestMemInfo = 'MemTotal:       16384000 kB'#10'MemFree: 1024 kB'#10;

type
  TCache = record
    Dir: string;
    Img: string;
    Loader, Kernel: string;
    IdKernel, IdBazar, IdVyshnia: string;
    ManifestText: string;
  end;

var
  Total, Failed: LongInt;
  Work: string;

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

procedure WriteText(const Path, Text: string);
var
  F: TFileStream;
begin
  ForceDirectories(ExtractFileDir(Path));
  F := TFileStream.Create(Path, fmCreate);
  if Text <> '' then
    F.WriteBuffer(Text[1], Length(Text));
  F.Free;
end;

function ReadText(const Path: string): string;
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  SetLength(ReadText, F.Size);
  if F.Size > 0 then
    F.ReadBuffer(ReadText[1], F.Size);
  F.Free;
end;

{ Narinfo без підпису: образ його не перевіряє, але мусить мати NarHash і NarSize. }
function NarInfoText(const Id, NarHex: string; NarSize: QWord): string;
var
  Nix32: string;
begin
  Nix32 := 'sha256:' + NarInfoHashNixBase32(NarHex);
  NarInfoText := 'StorePath: /bazar/' + Id + #10 +
    'URL: nar/' + Id + '.nar.xz' + #10 +
    'Compression: xz' + #10 +
    'FileHash: ' + Nix32 + #10 +
    'FileSize: ' + IntToStr(NarSize) + #10 +
    'NarHash: ' + Nix32 + #10 +
    'NarSize: ' + IntToStr(NarSize) + #10;
end;

{ Тека кешу: три пакети. Mode: 'ok', 'bad-id' (7 hex ID не від NarHash),
  'no-narinfo' (нема narinfo останнього пакета). }
function BuildCache(const Dir, Mode: string): TCache;
var
  Names: array[0..2] of string;
  Sizes: array[0..2] of QWord;
  Ids: array[0..2] of string;
  Hex, Nix, InfoName, IndexText, ManifestText, Err: string;
  I: LongInt;
begin
  BuildCache.Dir := Dir;
  BuildCache.Img := Dir + '.img';
  BuildCache.Loader := Dir + '.loader.efi';
  BuildCache.Kernel := Dir + '.kernel';
  BuildCache.IdKernel := '';
  BuildCache.IdBazar := '';
  BuildCache.IdVyshnia := '';
  BuildCache.ManifestText := '';

  Names[0] := 'kernel-0.1.0';
  Names[1] := 'bazar-0.1.0';
  Names[2] := 'vyshnia-0.1.0';
  Sizes[0] := 3000000;
  Sizes[1] := 5000000;
  Sizes[2] := 7000000;

  ForceDirectories(Dir);
  IndexText := '';
  for I := 0 to 2 do
  begin
    Hex := Sha256String(Names[I] + '/seed');
    Ids[I] := Names[I] + '-' + Copy(Hex, 1, 7);
    if (Mode = 'bad-id') and (I = 0) then
      Ids[I] := Names[I] + '-aaaaaaa';
    Nix := NarInfoHashNixBase32(Hex);
    InfoName := Copy(Nix, 1, 32) + '.narinfo';
    if not ((Mode = 'no-narinfo') and (I = 2)) then
      WriteText(IncludeTrailingPathDelimiter(Dir) + InfoName,
        NarInfoText(Ids[I], Hex, Sizes[I]));
    IndexText := IndexText + Ids[I] + ' ' + InfoName + #10;
  end;
  WriteText(IncludeTrailingPathDelimiter(Dir) + 'index.txt', IndexText);

  Err := '';
  if not BazarSystemManifestBuild(IndexText, 3, 2, True, ManifestText, Err) then
  begin
    WriteLn(StdErr, 'маніфест фікстури не склався: ', Err);
    Halt(1);
  end;
  BuildCache.ManifestText := ManifestText;
  WriteText(IncludeTrailingPathDelimiter(Dir) + 'system.manifest', ManifestText);
  BuildCache.IdKernel := Ids[0];
  BuildCache.IdBazar := Ids[1];
  BuildCache.IdVyshnia := Ids[2];
end;

function GoodTarget(const C: TCache): TSystemImageTarget;
begin
  GoodTarget.Path := C.Img;
  GoodTarget.Identity := TestIdentity;
  GoodTarget.DiskMib := TestDiskMib;
  GoodTarget.Firmware := 'uefi';
  GoodTarget.CpuLevel := 2;
  GoodTarget.HwReportConfirmed := True;
  GoodTarget.CpuInfoText := TestCpuInfo;
  GoodTarget.MemInfoText := TestMemInfo;
end;

function Refused(const C: TCache; const T: TSystemImageTarget;
  const Needle: string): Boolean;
var
  P: TInstallPlan;
  Err: string;
begin
  Refused := (not BazarSystemImagePlan(C.Dir, T, P, Err)) and (Err <> '') and
    (P.Text = '') and (P.Digest = '') and (Pos(Needle, Err) > 0);
  if not Refused then
    WriteLn('      очікувано "', Needle, '", отримано "', Err, '"');
end;

function RefusedApply(const C: TCache; const T: TSystemImageTarget;
  const Consent, Loader, Kernel, Needle: string): Boolean;
var
  Err: string;
begin
  RefusedApply := (not BazarSystemImageApply(C.Dir, T, Consent, Loader, Kernel,
    nil, Err)) and (Err <> '') and (Pos(Needle, Err) > 0) and
    (not FileExists(T.Path));
  if not RefusedApply then
    WriteLn('      очікувано "', Needle, '", отримано "', Err, '"');
end;

function FileBytes(const Path: string): Int64;
var
  F: TFileStream;
begin
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  FileBytes := F.Size;
  F.Free;
end;

function GptSignature(const Path: string): string;
var
  F: TFileStream;
  B: array[0..1023] of AnsiChar;
begin
  GptSignature := '';
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  F.ReadBuffer(B[0], 1024);
  F.Free;
  GptSignature := Copy(string(PAnsiChar(@B[512])), 1, 8);
end;

var
  C: TCache;
  T, T2: TSystemImageTarget;
  P, P2: TInstallPlan;
  Err, Digest, Token, Consent: string;
  Size: Int64;
begin
  Total := 0;
  Failed := 0;
  Work := IncludeTrailingPathDelimiter(GetTempDir(False)) +
    'bazar-system-image-selftest-' + IntToStr(GetTickCount64);
  ForceDirectories(Work);

  { --- план із маніфеста --- }
  C := BuildCache(Work + '/cache', 'ok');
  T := GoodTarget(C);
  Check('план складається з теки кешу',
    BazarSystemImagePlan(C.Dir, T, P, Err) and (Err = ''));
  Check('digest це sha256: + 64 hex',
    (Copy(P.Digest, 1, 7) = 'sha256:') and (Length(P.Digest) = 71));
  Check('digest це SHA-256 канонічного тексту',
    P.Digest = 'sha256:' + Sha256String(P.Text));
  Check('план повторюється байт-ідентично',
    BazarSystemImagePlan(C.Dir, T, P2, Err) and (P.Text = P2.Text) and
    (P.Digest = P2.Digest));
  Check('SHA-256 маніфеста в плані - SHA-256 його тексту',
    Pos('manifest.sha256=' + Sha256String(C.ManifestText) + #10, P.Text) > 0);
  Check('покоління маніфеста в плані', Pos('manifest.generation=3' + #10, P.Text) > 0);
  Check('пакети в порядку маніфеста',
    (Pos('package.1=' + C.IdKernel + ' ', P.Text) > 0) and
    (Pos('package.2=' + C.IdBazar + ' ', P.Text) > 0) and
    (Pos('package.3=' + C.IdVyshnia + ' ', P.Text) > 0) and
    (Pos('packages.count=3' + #10, P.Text) > 0));
  Check('завантажувальний запис указує на kernel-',
    Pos('boot.kernel=' + C.IdKernel + #10, P.Text) > 0);
  Check('розмір і прошивка в плані',
    (Pos('target.size=' + IntToStr(Int64(TestDiskMib) * 1024 * 1024) + #10, P.Text) > 0) and
    (Pos('firmware=uefi' + #10, P.Text) > 0));
  Check('план не створив образу', not FileExists(C.Img));
  Check('токен згоди це 64 hex',
    (Length(BazarSystemImageConsent(P, T)) = 64) and
    (BazarSystemImageConsent(P, T) = InstallPlanConsent(P, T.Identity)));

  { --- відмови плану --- }
  T := GoodTarget(C); T.Firmware := 'UEFI';
  Check('прошивка лише малими літерами', Refused(C, T, 'прошивка'));
  T := GoodTarget(C); T.CpuInfoText := '';
  Check('без фактів машини плану нема',
    Refused(C, T, 'немає фактів машини'));
  T := GoodTarget(C); T.CpuLevel := 4;
  Check('ціль вища за підтверджений клас машини відхиляється',
    Refused(C, T, 'вища за підтверджений клас машини'));
  T := GoodTarget(C); T.CpuLevel := 3;
  Check('ціль v3 на машині v3 приймається',
    BazarSystemImagePlan(C.Dir, T, P, Err));
  T := GoodTarget(C); T.CpuLevel := 0;
  Check('клас процесора 0 відхиляється', Refused(C, T, 'клас процесора'));
  T := GoodTarget(C); T.DiskMib := TestDiskMib - 1;
  Check('образ на 1 МіБ менший за мінімум відхиляється', Refused(C, T, 'замала'));
  T := GoodTarget(C); T.Path := '/dev/sda';
  Check('блоковий пристрій відхиляється', Refused(C, T, 'пристрій'));
  T := GoodTarget(C); T.Identity := '';
  Check('без ідентичності цілі плану нема', Refused(C, T, 'ідентичність'));

  T := GoodTarget(C);
  Check('немає теки кешу - відмова',
    not BazarSystemImagePlan(Work + '/нема', T, P2, Err) and (Err <> ''));

  { --- хибні дані кешу --- }
  C := BuildCache(Work + '/badid', 'bad-id');
  T := GoodTarget(C);
  Check('7 hex ID не з NarHash відхиляється', Refused(C, T, 'короткий ID'));
  C := BuildCache(Work + '/nonarinfo', 'no-narinfo');
  T := GoodTarget(C);
  Check('відсутній narinfo відхиляється', Refused(C, T, 'немає звичайного файла'));

  { --- хибний маніфест: пакет поза index.txt --- }
  C := BuildCache(Work + '/badmanifest', 'ok');
  WriteText(IncludeTrailingPathDelimiter(C.Dir) + 'system.manifest',
    'manifest=1' + #10 + 'source=bazar-cache' + #10 + 'generation=3' + #10 +
    'previous=2' + #10 + 'package.count=1' + #10 +
    'package.1=evil-9.9.9-0000000' + #10);
  T := GoodTarget(C);
  Check('маніфест із пакетом поза index.txt відхиляється',
    Refused(C, T, 'index.txt'));
  WriteText(IncludeTrailingPathDelimiter(C.Dir) + 'system.manifest',
    'manifest=2' + #10 + 'generation=3' + #10);
  Check('маніфест невідомої версії відхиляється', Refused(C, T, 'маніфест'));

  { --- згода --- }
  C := BuildCache(Work + '/apply', 'ok');
  T := GoodTarget(C);
  Check('план для згоди складено', BazarSystemImagePlan(C.Dir, T, P, Err));
  Digest := P.Digest;
  Token := BazarSystemImageConsent(P, T);
  WriteText(C.Loader, 'loader-bytes');
  WriteText(C.Kernel, 'kernel-bytes');

  Check('порожня згода відхиляється',
    RefusedApply(C, T, '', C.Loader, C.Kernel, 'потрібна згода'));
  Check('чужий digest плану відхиляється',
    RefusedApply(C, T, 'sha256:' + StringOfChar('0', 64), C.Loader, C.Kernel,
      'показаний'));
  Check('чужий токен згоди відхиляється',
    RefusedApply(C, T, StringOfChar('0', 64), C.Loader, C.Kernel, 'недійсна'));
  Check('токен іншої ідентичності не проходить',
    (not BazarSystemImageApply(C.Dir, T,
      InstallPlanConsent(P, 'image-uuid:other'), C.Loader, C.Kernel, nil, Err)) and
    (Pos('недійсна', Err) > 0) and (not FileExists(C.Img)));
  T2 := GoodTarget(C);
  T2.Identity := 'image-uuid:other';
  Check('токен доброї цілі на іншій цілі не проходить',
    (not BazarSystemImageApply(C.Dir, T2, Token, C.Loader, C.Kernel, nil, Err)) and
    (Err <> '') and (not FileExists(C.Img)));
  T2 := GoodTarget(C);
  T2.Path := '/dev/sda';
  Check('пристрій як ціль - відмова без запису',
    (not BazarSystemImageApply(C.Dir, T2, Digest, C.Loader, C.Kernel, nil, Err)) and
    (Pos('пристрій', Err) > 0) and (not FileExists(T2.Path)));
  Check('немає завантажувача - відмова writer',
    (not BazarSystemImageApply(C.Dir, T, Digest, C.Loader + '.нема', C.Kernel,
      nil, Err)) and (Pos('нема завантажувача', Err) > 0) and (not FileExists(C.Img)));
  Check('немає ядра - відмова writer',
    (not BazarSystemImageApply(C.Dir, T, Digest, C.Loader, C.Kernel + '.нема',
      nil, Err)) and (Pos('нема ядра', Err) > 0) and (not FileExists(C.Img)));

  { Наявний файл не перезаписується. }
  WriteText(C.Img, 'existing-image-bytes');
  Check('наявний файл відхиляється',
    (not BazarSystemImageApply(C.Dir, T, Digest, C.Loader, C.Kernel, nil, Err)) and
    (Pos('уже існує', Err) > 0) and (ReadText(C.Img) = 'existing-image-bytes'));
  DeleteFile(C.Img);

  { --- правильна згода: образ з'являється --- }
  Consent := Digest;
  Check('з правильним digest образ записується',
    BazarSystemImageApply(C.Dir, T, Consent, C.Loader, C.Kernel, nil, Err));
  if not FileExists(C.Img) then
    WriteLn('      ', Err);
  Check('образ створено', FileExists(C.Img));
  Size := 0;
  if FileExists(C.Img) then
  begin
    Size := FileBytes(C.Img);
  end;
  Check('розмір образу дорівнює --disk-mib',
    Size = Int64(TestDiskMib) * 1024 * 1024);
  Check('у образі є таблиця GPT', GptSignature(C.Img) = 'EFI PART');
  Check('повторний запис у той самий файл відхиляється',
    (not BazarSystemImageApply(C.Dir, T, Consent, C.Loader, C.Kernel, nil, Err)) and
    (Pos('уже існує', Err) > 0));
  DeleteFile(C.Img);

  { Той самий план дає той самий digest і після запису: згода не «згоріла». }
  Check('digest плану не змінився після запису',
    BazarSystemImagePlan(C.Dir, T, P2, Err) and (P2.Digest = Digest));

  RemoveTree(Work);
  WriteLn('перевірок: ', Total, ', невдач: ', Failed);
  if Failed <> 0 then
    Halt(1);
  WriteLn('BAZAR_SYSTEM_IMAGE_SELFTEST_OK');
end.
