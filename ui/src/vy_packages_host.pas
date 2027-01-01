{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Host-only adapter for the Bazar Packages system window.
  All NAR, hash, dependency and trust operations stay in bazar_manager;
  the UI receives only bounded records and operation results.
}
unit vy_packages_host;

{$mode fpc}{$H+}{$CODEPAGE UTF8}

interface

procedure PackagesHostBind;

implementation

uses
  SysUtils, vy_packages, bazar_manager, vy_card,
  bazar_system_generation, bazar_system_manifest;

function HostList(const Root: string; var Items: TPackagesItems;
  var Truncated: Boolean; var ErrorText: string): Boolean;
var
  Source: TBazarInstalledPackages;
  I: LongInt;
begin
  HostList := BazarManagerList(Root, Source, Truncated, ErrorText);
  SetLength(Items, 0);
  if not HostList then
    Exit;
  SetLength(Items, Length(Source));
  for I := 0 to High(Source) do
  begin
    Items[I].Id := Source[I].Id;
    Items[I].Title := Source[I].Title;
    Items[I].Summary := Source[I].Summary;
  end;
end;

function HostInstall(const Root, NarPath: string;
  var PackageId, SignerName, ErrorText: string): TPackagesResult;
var
  Dest, NarInfoPath, TrustedKeysDir, CpuText: string;
  CpuLevel: Byte;
  State: TBazarOperationState;
  RequireSignature: Boolean;
begin
  HostInstall := prsFailed;
  PackageId := '';
  SignerName := '';
  ErrorText := '';
  NarInfoPath := ChangeFileExt(NarPath, '.narinfo');
  if not FileExists(NarInfoPath) then
    NarInfoPath := '';
  TrustedKeysDir := GetEnvironmentVariable('BAZAR_TRUSTED_KEYS');
  RequireSignature := TrustedKeysDir <> '';
  CpuLevel := 1;
  CpuText := GetEnvironmentVariable('BAZAR_CPU_LEVEL');
  if (CpuText <> '') and not CardHardwareLevelParse(CpuText, CpuLevel) then
  begin
    ErrorText := 'BAZAR_CPU_LEVEL має бути v1, v2, v3 або v4';
    HostInstall := prsFailed;
    Exit;
  end;
  State := BazarManagerInstall(NarPath, Root, '', NarInfoPath, TrustedKeysDir,
    RequireSignature, CpuLevel, '', Dest, SignerName, ErrorText);
  if Dest <> '' then
    PackageId := ExtractFileName(ExcludeTrailingPathDelimiter(Dest));
  case State of
    bosChanged: HostInstall := prsChanged;
    bosUnchanged: HostInstall := prsUnchanged;
  else
    HostInstall := prsFailed;
  end;
end;

function HostRemove(const Root, PackageId: string;
  var ErrorText: string): Boolean;
begin
  HostRemove := BazarManagerRemove(PackageId, Root, ErrorText);
end;

function HostVerify(const Root, PackageId, ArchivePath: string;
  var Summary, SignerName, SignerFingerprint, ErrorText: string): Boolean;
var
  Dir: string;
begin
  Dir := IncludeTrailingPathDelimiter(Root) + PackageId;
  HostVerify := BazarManagerVerify(Dir, Root, ArchivePath, Summary,
    SignerName, SignerFingerprint, ErrorText);
end;

function HostGcPreview(const Root: string; var Report,
  ErrorText: string): Boolean;
begin
  HostGcPreview := BazarManagerGcPreview(Root, Report, ErrorText);
end;

function HostSystemCurrent(const SystemDir: string;
  var Summary, ErrorText: string): Boolean;
var
  Generation: QWord;
  ManifestText: string;
  Manifest: TSystemManifest;
begin
  HostSystemCurrent := False;
  Summary := '';
  ErrorText := '';
  if not BazarSystemGenerationCurrent(SystemDir, Generation,
      ManifestText, ErrorText) then
    Exit;
  if not BazarSystemManifestRead(ManifestText, Manifest, ErrorText) then
    Exit;
  if Manifest.Generation <> Generation then
  begin
    ErrorText := AnsiString('номер active generation не збігається з маніфестом');
    Exit;
  end;

  Summary := AnsiString('Покоління: ') +
    AnsiString(IntToStr(Int64(Generation))) +
    AnsiString('; пакетів: ') +
    AnsiString(IntToStr(Length(Manifest.PackageIds)));
  if Manifest.HasHw then
  begin
    Summary := Summary + AnsiString('; CPU: v') +
      AnsiString(IntToStr(Manifest.Hw.CpuLevel));
    if Manifest.Hw.MemoryMib > 0 then
      Summary := Summary + AnsiString('; пам''ять: не менше ') +
        AnsiString(IntToStr(Manifest.Hw.MemoryMib)) + AnsiString(' MiB');
    if Manifest.Hw.Screen <> '' then
      Summary := Summary + AnsiString('; екран: ') + AnsiString(Manifest.Hw.Screen);
    Summary := Summary + AnsiString('; драйверів: ') +
      AnsiString(IntToStr(Length(Manifest.Hw.Drivers)));
  end
  else
    Summary := Summary + AnsiString('; апаратний профіль не оголошено');

  if Manifest.HasInterface then
    Summary := Summary + AnsiString('; оголошено дій інтерфейсу: ') +
      AnsiString(IntToStr(Length(Manifest.InterfaceEntries)))
  else
    Summary := Summary + AnsiString('; інтерфейсний блок відсутній');

  HostSystemCurrent := True;
end;

procedure PackagesHostBind;
var
  Root, SystemDir: string;
begin
  Root := GetEnvironmentVariable('BAZAR_ROOT');
  if Root = '' then
    Root := '/bazar';
  PackagesSetRoot(Root);
  PackagesSetHandlers(@HostList, @HostInstall, @HostRemove,
    @HostVerify, @HostGcPreview);

  SystemDir := GetEnvironmentVariable('BAZAR_SYSTEM_DIR');
  if SystemDir = '' then
    SystemDir := '/var/lib/bazar/system';
  PackagesSetSystemDir(SystemDir);
  PackagesSetSystemCurrentHandler(@HostSystemCurrent);
end;

end.
