{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{
  Образ системи з покоління (ADR 0049, крок 2; #3530).

  Свого списку пакетів немає: єдиний опис - system.manifest у теці кешу, той самий, що
  його пише збірка. З нього й лише з нього складається план (bazar_install_plan) і за ним
  же пишеться образ (wsm_install_system). Два кроки, як у фазах плану:

    BazarSystemImagePlan   лише читає теку кешу: system.manifest, index.txt і narinfo
                           кожного пакета. Нічого не пише й не відкриває. Вихід -
                           канонічний текст плану і його digest.
    BazarSystemImageApply  будує той самий план із тієї самої теки, звіряє згоду (digest
                           плану або токен згоди) і лише тоді кличе InstallSystemImage.

  SHA-256 маніфеста - це SHA-256 його тексту: зміна будь-якого байта маніфеста змінює
  план і скасовує стару згоду. Пакети беруться в порядку package.N, як у маніфесті.

  Чого модуль не робить і не вдає, що робить: NarHash/NarSize звіряються з narinfo, але
  сам NAR.xz не читається й не хешується (це робить BazarSourceVerify перед розгортанням),
  і пакети в образ writer не кладе - в образ ідуть завантажувач, ядро й порожній стан.
  Будь-яка відмова має причину; ціль-образ лишається новим звичайним файлом.
}
{$mode fpc}{$H+}{$CODEPAGE UTF8}
unit bazar_system_image;

interface

uses
  bazar_install_plan, wsm_install_system;

const
  SystemImageManifestName = 'system.manifest';
  SystemImageIndexName = 'index.txt';
  SystemImageMib = 1024 * 1024;
  SystemImageTextMax = 1024 * 1024;

type
  { Той самий тип, що й у writer: база його не переписує. }
  TSystemImageProgress = TInstallProgress;

  TSystemImageTarget = record
    Path: string;              { новий файл-образ; пристрої й наявні файли відхиляються }
    Identity: string;          { підтверджений факт про ціль, не basename шляху }
    DiskMib: LongInt;          { розмір образу в МіБ }
    Firmware: string;          { uefi або bios }
    CpuLevel: Byte;            { 1..4 }
    { Поле лишилось для сумісності; план його більше не питає: факти
      машини - це CpuInfoText і MemInfoText, а HwReportConfirmed у плані
      стає наслідком звірки з ними (ADR 0050, п.3). }
    HwReportConfirmed: Boolean;
    CpuInfoText: string;       { текст /proc/cpuinfo цілі }
    MemInfoText: string;       { текст /proc/meminfo цілі }
  end;

{ Крок 1: лише читає. Plan порожній при відмові, ErrorText тоді непорожній. }
function BazarSystemImagePlan(const CacheDir: string;
  const Target: TSystemImageTarget; var Plan: TInstallPlan;
  var ErrorText: string): Boolean;

{ Токен згоди для цього плану й цієї цілі (InstallPlanConsent). }
function BazarSystemImageConsent(const Plan: TInstallPlan;
  const Target: TSystemImageTarget): string;

{ Крок 2: той самий план із тієї самої теки, згода, і аж потім запис.
  Consent - або digest плану ('sha256:' + 64 hex), або 64 hex токена згоди.
  Згода з іншого плану, інша ідентичність цілі, наявний файл чи пристрій -
  відмова з причиною, образ не створюється. }
function BazarSystemImageApply(const CacheDir: string;
  const Target: TSystemImageTarget; const Consent, LoaderPath, KernelPath: string;
  Progress: TSystemImageProgress; var ErrorText: string): Boolean;

implementation

uses
  SysUtils, Classes, bazar_sha256, bazar_nar, bazar_narinfo,
  bazar_system_manifest, bazar_system_hw;

const
  Nix32Alphabet = '0123456789abcdfghijklmnpqrsvwxyz';
  HexDigits = '0123456789abcdef';

{ Читання невеликого звичайного файла без try/except (їх у fpc mode немає). }
function ReadText(const Path: string; var Text, ErrorText: string): Boolean;
var
  F: TFileStream;
begin
  ReadText := False;
  Text := '';
  ErrorText := '';
  if IsLink(Path) or not IsRegularFile(Path) then
  begin
    ErrorText := 'немає звичайного файла: ' + Path;
    Exit;
  end;
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyWrite);
  if (F.Size <= 0) or (F.Size > SystemImageTextMax) then
  begin
    ErrorText := 'розмір файла має бути в межах 1..1 МіБ: ' + Path;
    F.Free;
    Exit;
  end;
  SetLength(Text, F.Size);
  F.ReadBuffer(Text[1], F.Size);
  F.Free;
  ReadText := True;
end;

{ Рядок index.txt "ID <nix32>.narinfo" для цього ID. Сам index.txt уже перевірено
  BazarCacheIndexParse усередині BazarSystemManifestParse. }
function IndexNarInfoName(const IndexText, Id: string; var Name: string): Boolean;
var
  StartAt, LineEnd, Space: SizeInt;
  Line: string;
begin
  IndexNarInfoName := False;
  Name := '';
  StartAt := 1;
  while StartAt <= Length(IndexText) do
  begin
    LineEnd := StartAt;
    while (LineEnd <= Length(IndexText)) and (IndexText[LineEnd] <> #10) do
      Inc(LineEnd);
    Line := Copy(IndexText, StartAt, LineEnd - StartAt);
    if (Line <> '') and (Line[Length(Line)] = #13) then
      Delete(Line, Length(Line), 1);
    StartAt := LineEnd + 1;
    Space := Pos(' ', Line);
    if (Space > 1) and (Copy(Line, 1, Space - 1) = Id) then
    begin
      Name := Copy(Line, Space + 1, MaxInt);
      IndexNarInfoName := Name <> '';
      Exit;
    end;
  end;
end;

{ Рівно одне поле narinfo: без повтору й без порожнього значення. }
function UniqueNarInfoField(const Text, FieldName: string;
  var Value: string): Boolean;
var
  StartAt, LineEnd: SizeInt;
  Line, Prefix: string;
  Count: LongInt;
begin
  UniqueNarInfoField := False;
  Value := '';
  Count := 0;
  Prefix := FieldName + ': ';
  StartAt := 1;
  while StartAt <= Length(Text) do
  begin
    LineEnd := StartAt;
    while (LineEnd <= Length(Text)) and (Text[LineEnd] <> #10) do
      Inc(LineEnd);
    Line := Copy(Text, StartAt, LineEnd - StartAt);
    if (Line <> '') and (Line[Length(Line)] = #13) then
      Delete(Line, Length(Line), 1);
    StartAt := LineEnd + 1;
    if Copy(Line, 1, Length(FieldName) + 1) = FieldName + ':' then
    begin
      if Copy(Line, 1, Length(Prefix)) <> Prefix then
        Exit;
      Inc(Count);
      if Count > 1 then
        Exit;
      Value := Copy(Line, Length(Prefix) + 1, MaxInt);
    end;
  end;
  UniqueNarInfoField := (Count = 1) and (Value <> '');
end;

function ValidNixHash(const Value: string): Boolean;
var
  I: LongInt;
begin
  ValidNixHash := (Length(Value) = 59) and (Copy(Value, 1, 7) = 'sha256:');
  if not ValidNixHash then
    Exit;
  for I := 8 to Length(Value) do
    if Pos(Value[I], Nix32Alphabet) = 0 then
    begin
      ValidNixHash := False;
      Exit;
    end;
end;

{ Nix base32 назад у hex - той самий little-bit порядок, що NarInfoHashNixBase32. }
function Nix32ToHex(const Value: string; var Hex: string): Boolean;
var
  Bytes: array[0..31] of Byte;
  I, J, N, BitPos, BitIndex, Digit: LongInt;
begin
  Nix32ToHex := False;
  Hex := '';
  if not ValidNixHash(Value) then
    Exit;
  { У 256 бітів перша base32 цифра має лише один значущий біт. }
  if not (Value[8] in ['0', '1']) then
    Exit;

  FillChar(Bytes, SizeOf(Bytes), 0);
  for I := 0 to 51 do
  begin
    Digit := Pos(Value[I + 8], Nix32Alphabet) - 1;
    N := 51 - I;
    BitPos := N * 5;
    for J := 0 to 4 do
      if (Digit and (1 shl J)) <> 0 then
      begin
        BitIndex := BitPos + J;
        if BitIndex >= 256 then
          Exit;
        Bytes[BitIndex div 8] := Bytes[BitIndex div 8] or
          Byte(1 shl (BitIndex mod 8));
      end;
  end;

  for I := 0 to 31 do
    Hex := Hex + HexDigits[(Bytes[I] shr 4) + 1] +
      HexDigits[(Bytes[I] and $0F) + 1];
  Nix32ToHex := True;
end;

function ParseQWord(const S: string; var Value: QWord): Boolean;
var
  I, Digit: LongInt;
begin
  ParseQWord := False;
  Value := 0;
  if (S = '') or (Length(S) > 20) or
     ((Length(S) > 1) and (S[1] = '0')) then
    Exit;
  for I := 1 to Length(S) do
  begin
    if not (S[I] in ['0'..'9']) then
      Exit;
    Digit := Ord(S[I]) - Ord('0');
    if Value > (High(QWord) - QWord(Digit)) div 10 then
      Exit;
    Value := Value * 10 + QWord(Digit);
  end;
  ParseQWord := True;
end;

{ Один пакет: рядок index.txt -> narinfo -> NarHash (hex) і NarSize. }
function ReadPackage(const Dir, IndexText, Id: string;
  var Pkg: TPlanPackage; var ErrorText: string): Boolean;
var
  InfoName, InfoText, NarHash, NarSizeText, Hex: string;
  NarSize: QWord;
begin
  ReadPackage := False;
  ErrorText := '';
  Pkg.Id := '';
  Pkg.Sha256 := '';
  Pkg.Size := 0;

  if not IndexNarInfoName(IndexText, Id, InfoName) then
  begin
    ErrorText := 'у index.txt немає пакета ' + Id;
    Exit;
  end;
  if not ReadText(Dir + InfoName, InfoText, ErrorText) then
    Exit;
  if not UniqueNarInfoField(InfoText, 'NarHash', NarHash) or
     not UniqueNarInfoField(InfoText, 'NarSize', NarSizeText) then
  begin
    ErrorText := 'narinfo має відсутнє або повторне поле NarHash/NarSize: ' + InfoName;
    Exit;
  end;
  if Copy(InfoName, 1, 32) <> Copy(NarHash, 8, 32) then
  begin
    ErrorText := 'ім''я narinfo не відповідає NarHash для ' + Id;
    Exit;
  end;
  if not Nix32ToHex(NarHash, Hex) then
  begin
    ErrorText := 'NarHash не є канонічним SHA-256 Nix-base32 для ' + Id;
    Exit;
  end;
  if Copy(Id, Length(Id) - 6, 7) <> Copy(Hex, 1, 7) then
  begin
    ErrorText := 'короткий ID пакета не відповідає NarHash для ' + Id;
    Exit;
  end;
  if not ParseQWord(NarSizeText, NarSize) then
  begin
    ErrorText := 'NarSize має бути канонічним десятковим числом для ' + Id;
    Exit;
  end;
  if (NarSize < 1) or (NarSize > QWord(PlanPackageSizeMax)) then
  begin
    ErrorText := 'NarSize поза межами 1..' + IntToStr(PlanPackageSizeMax) + ' для ' + Id;
    Exit;
  end;

  Pkg.Id := Id;
  Pkg.Sha256 := Hex;
  Pkg.Size := Int64(NarSize);
  ReadPackage := True;
end;

{ Звірка цілі з фактами машини: рівень CPU не вищий за підтверджений клас
  (bazar_cpu_isa), пам'ять не менша за оголошену в декларації, а
  hw.cpu-level із маніфеста не розходиться з --cpu-level. }
function ImageHwFactsCheck(const Target: TSystemImageTarget;
  const Manifest: TSystemManifest; var ErrorText: string): Boolean;
var
  Confirmed: Byte;
  TotalMib: LongInt;
  Err: string;
begin
  ImageHwFactsCheck := False;
  ErrorText := '';
  if (Target.CpuLevel < 1) or (Target.CpuLevel > 4) then
  begin
    ErrorText := 'клас процесора невідомий: потрібно 1..4';
    Exit;
  end;
  if Target.CpuInfoText = '' then
  begin
    ErrorText := 'немає фактів машини: порожній /proc/cpuinfo (рівень CPU не підтверджено)';
    Exit;
  end;
  if not BazarSystemHwCheck(Target.CpuLevel, Target.CpuInfoText, Confirmed, Err)
  then
  begin
    ErrorText := 'факти машини: ' + Err;
    Exit;
  end;
  if Manifest.HasHw and (Manifest.Hw.CpuLevel <> 0) and
     (Manifest.Hw.CpuLevel <> Target.CpuLevel) then
  begin
    ErrorText := 'hw.cpu-level у маніфесті v' +
      IntToStr(LongInt(Manifest.Hw.CpuLevel)) + ' не збігається з ціллю v' +
      IntToStr(LongInt(Target.CpuLevel));
    Exit;
  end;
  if Manifest.HasHw and (Manifest.Hw.MemoryMib > 0) then
  begin
    if Target.MemInfoText = '' then
    begin
      ErrorText := 'немає фактів машини: порожній /proc/meminfo (пам''ять не підтверджено)';
      Exit;
    end;
    if not BazarSystemMemCheck(Manifest.Hw.MemoryMib, Target.MemInfoText,
      TotalMib, Err) then
    begin
      ErrorText := 'факти машини: ' + Err;
      Exit;
    end;
  end;
  ImageHwFactsCheck := True;
end;

function BazarSystemImagePlan(const CacheDir: string;
  const Target: TSystemImageTarget; var Plan: TInstallPlan;
  var ErrorText: string): Boolean;
var
  Dir, ManifestText, IndexText: string;
  Manifest: TSystemManifest;
  Input: TPlanInput;
  I: LongInt;
begin
  BazarSystemImagePlan := False;
  ErrorText := '';
  Plan.Text := '';
  Plan.Digest := '';
  Plan.TargetIdentity := '';
  Plan.TargetPath := '';
  Plan.PackageCount := 0;

  if (CacheDir = '') or not DirectoryExists(CacheDir) then
  begin
    ErrorText := 'немає теки кешу: ' + CacheDir;
    Exit;
  end;
  Dir := IncludeTrailingPathDelimiter(CacheDir);
  if not ReadText(Dir + SystemImageManifestName, ManifestText, ErrorText) then
    Exit;
  if not ReadText(Dir + SystemImageIndexName, IndexText, ErrorText) then
    Exit;
  if not BazarSystemManifestParse(ManifestText, IndexText, Manifest, ErrorText) then
    Exit;
  if Length(Manifest.PackageIds) > PlanPackageMax then
  begin
    ErrorText := 'у маніфесті ' + IntToStr(Length(Manifest.PackageIds)) +
      ' пакетів, а план вміщує щонайбільше ' + IntToStr(PlanPackageMax);
    Exit;
  end;

  Input.TargetPath := Target.Path;
  Input.TargetIdentity := Target.Identity;
  Input.TargetSizeBytes := Int64(Target.DiskMib) * SystemImageMib;
  Input.Firmware := Target.Firmware;
  Input.CpuLevel := Target.CpuLevel;
  { Факти машини проти оголошеного (ADR 0050, п.3): HwReportConfirmed - не
    обіцянка з командного рядка, а наслідок звірки. Немає фактів - відмова. }
  if not ImageHwFactsCheck(Target, Manifest, ErrorText) then
    Exit;
  Input.HwReportConfirmed := True;
  Input.ManifestGeneration := Int64(Manifest.Generation);
  Input.ManifestSha256 := Sha256String(ManifestText);
  Input.PackageCount := Length(Manifest.PackageIds);
  for I := 0 to Input.PackageCount - 1 do
    if not ReadPackage(Dir, IndexText, Manifest.PackageIds[I],
      Input.Packages[I], ErrorText) then
      Exit;

  BazarSystemImagePlan := InstallPlanBuild(Input, Plan, ErrorText);
end;

function BazarSystemImageConsent(const Plan: TInstallPlan;
  const Target: TSystemImageTarget): string;
begin
  BazarSystemImageConsent := InstallPlanConsent(Plan, Target.Identity);
end;

function BazarSystemImageApply(const CacheDir: string;
  const Target: TSystemImageTarget; const Consent, LoaderPath, KernelPath: string;
  Progress: TSystemImageProgress; var ErrorText: string): Boolean;
var
  Plan: TInstallPlan;
  Phase: TPlanPhase;
  Token, ShownDigest: string;
begin
  BazarSystemImageApply := False;
  ErrorText := '';

  if Consent = '' then
  begin
    ErrorText := 'потрібна згода: --consent ДАЙДЖЕСТ (або --plan-only)';
    Exit;
  end;
  { Той самий план із тієї самої теки: згода прив'язана до його digest. }
  if not BazarSystemImagePlan(CacheDir, Target, Plan, ErrorText) then
    Exit;

  { Згода - це або показаний digest плану, або 64-hex токен згоди. }
  if Copy(Consent, 1, 7) = 'sha256:' then
  begin
    ShownDigest := Consent;
    Token := InstallPlanConsent(Plan, Target.Identity);
  end
  else
  begin
    ShownDigest := Plan.Digest;
    Token := Consent;
  end;

  Phase := ppObserved;
  if not InstallPlanAdvance(Phase, ppPlanned, ErrorText) then
    Exit;
  if not InstallPlanAdvance(Phase, ppConsented, ErrorText) then
    Exit;
  if not InstallPlanMayApply(Plan, Phase, Target.Identity, Token, ShownDigest,
    ErrorText) then
    Exit;

  if (LoaderPath = '') or (KernelPath = '') then
  begin
    ErrorText := 'для запису образу потрібні завантажувач і ядро';
    Exit;
  end;

  if not InstallPlanAdvance(Phase, ppApplied, ErrorText) then
    Exit;
  if not InstallSystemImage(Plan.TargetPath, LoaderPath, KernelPath,
    Target.DiskMib, Progress, ErrorText) then
    Exit;
  if not InstallPlanAdvance(Phase, ppVerified, ErrorText) then
    Exit;
  BazarSystemImageApply := True;
end;

end.
