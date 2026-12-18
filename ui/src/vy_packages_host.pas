{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Host-only adapter for the Bazar Packages system window.
  All NAR, hash, dependency and trust operations stay in bazar_manager;
  the UI receives only bounded records and operation results.
}
unit vy_packages_host;

{$mode objfpc}{$H+}

interface

procedure PackagesHostBind;

implementation

uses
  SysUtils, vy_packages, bazar_manager, vy_card;

function HostList(const Root: string; out Items: TPackagesItems;
  out Truncated: Boolean; out ErrorText: string): Boolean;
var
  Source: TBazarInstalledPackages;
  I: LongInt;
begin
  Result := BazarManagerList(Root, Source, Truncated, ErrorText);
  SetLength(Items, 0);
  if not Result then
    Exit;
  SetLength(Items, Length(Source));
  for I := 0 to High(Source) do
  begin
    Items[I].Id := Source[I].Id;
    { Bazar's internal records carry CP21866; decode through FPC Unicode
      before crossing into the current UTF-8 UI contract. }
    Items[I].Title := BazarKoi8UToUtf8(Source[I].Title);
    Items[I].Summary := BazarKoi8UToUtf8(Source[I].Summary);
  end;
end;

function HostInstall(const Root, NarPath: string;
  out PackageId, SignerName, ErrorText: string): TPackagesResult;
var
  Dest, NarInfoPath, TrustedKeysDir, CpuText: string;
  CpuLevel: Byte;
  State: TBazarOperationState;
  RequireSignature: Boolean;
begin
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
    Exit(prsFailed);
  end;
  State := BazarManagerInstall(NarPath, Root, '', NarInfoPath, TrustedKeysDir,
    RequireSignature, CpuLevel, '', Dest, SignerName, ErrorText);
  if Dest <> '' then
    PackageId := ExtractFileName(ExcludeTrailingPathDelimiter(Dest));
  case State of
    bosChanged: Result := prsChanged;
    bosUnchanged: Result := prsUnchanged;
  else
    Result := prsFailed;
  end;
end;

function HostRemove(const Root, PackageId: string;
  out ErrorText: string): Boolean;
begin
  Result := BazarManagerRemove(PackageId, Root, ErrorText);
end;

function HostVerify(const Root, PackageId, ArchivePath: string;
  out Summary, SignerName, SignerFingerprint, ErrorText: string): Boolean;
var
  Dir: string;
begin
  Dir := IncludeTrailingPathDelimiter(Root) + PackageId;
  Result := BazarManagerVerify(Dir, Root, ArchivePath, Summary,
    SignerName, SignerFingerprint, ErrorText);
end;

function HostGcPreview(const Root: string; out Report,
  ErrorText: string): Boolean;
begin
  Result := BazarManagerGcPreview(Root, Report, ErrorText);
end;

procedure PackagesHostBind;
var
  Root: string;
begin
  Root := GetEnvironmentVariable('BAZAR_ROOT');
  if Root = '' then
    Root := '/bazar';
  PackagesSetRoot(Root);
  PackagesSetHandlers(@HostList, @HostInstall, @HostRemove,
    @HostVerify, @HostGcPreview);
end;

end.
